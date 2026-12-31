"""Compile affected pack stages with an OpenGL compatibility context."""

import posixpath
import re
import sys
from argparse import ArgumentParser
from pathlib import Path
from zipfile import ZipFile

import moderngl

ctx = moderngl.create_standalone_context(require=210)
out = Path(__file__).resolve().parents[1] / "dist"

parser = ArgumentParser()
sys.path.insert(0, str(out.parent))
from scripts.build import VERSION

parser.add_argument("--version", default=VERSION)
args = parser.parse_args()
version = args.version
print(ctx.info["GL_VERSION"], version, flush=True)
packs = {tier: out / f"FOGBSL-{version}-{tier.upper()}.zip" for tier in ("High", "Medium", "Low")}
for tier, path in packs.items():
    with ZipFile(path) as archive:

        def expand(path):
            text = (
                archive.read("shaders/" + path)
                .decode()
                .replace("//#include", "// include")
            )

            def include(match):
                key = posixpath.join(posixpath.dirname(path), match[1])
                return expand(posixpath.normpath(key).lstrip("/"))

            return re.sub(r'^\s*#include "([^"]+)"', include, text, flags=re.MULTILINE)

        for world in ("world0", "world-1", "world1"):
            stages = sorted(
                posixpath.splitext(posixpath.basename(path))[0]
                for path in archive.namelist()
                if path.startswith(f"shaders/{world}/")
                and (path.endswith(".fsh") or path.endswith(("/begin.csh", "/shadowcomp.csh")))
            )
            if tier == "Low":
                assert f"shaders/{world}/composite.csh" in archive.namelist()
                stages.append("composite")
            required = {
                "composite",
                "composite1",
                "composite4",
                "composite5",
                "composite6",
                "composite7",
                "deferred1",
                "final",
                "gbuffers_terrain",
                "gbuffers_water",
                "shadow",
                "shadowcomp",
            }
            if world == "world0":
                required.add("gbuffers_skybasic")
            if required.difference(stages):
                raise ValueError(
                    f"{world}: missing {sorted(required.difference(stages))}"
                )
            for stage in stages:

                def shader(ext, world=world, stage=stage):
                    source = expand(f"{world}/{stage}.{ext}")
                    if stage.startswith("dh_") and ext == "vsh":
                        # The optional terrain renderer injects material IDs at runtime.

                        source = source.replace(
                            "#define VSH", "#define VSH\nin int dhMaterialId;", 1
                        )
                    # A blanket upgrade to 430 hid missing image/bit operations in test.4.
                    declared = int(re.search(r"#version (\d+)", source)[1])
                    level = max(330, declared) if tier == "Low" or (ext == "fsh" and stage.startswith("gbuffers_")) else 430
                    return re.sub(
                        r"#version \d+.*",
                        f"""#version {level} compatibility
// Stage values only need to be distinct for this compile-only check.
#define DH_BLOCK_LEAVES 1
#define DH_BLOCK_ILLUMINATED 2
#define DH_BLOCK_LAVA 3
#define DH_BLOCK_WATER 4
#define MC_RENDER_STAGE_STARS 5
#define MC_RENDER_STAGE_TERRAIN_SOLID 1
#define MC_RENDER_STAGE_TERRAIN_TRANSLUCENT 2
#define MC_RENDER_STAGE_TERRAIN_CUTOUT 3
#define MC_RENDER_STAGE_TERRAIN_CUTOUT_MIPPED 4
#define IS_IRIS
#define MC_VERSION 260200
#define MC_GL_VERSION 460
""",
                        source,
                    )

                try:
                    if tier == "Low" and stage == "composite":
                        compute = ctx.compute_shader(shader("csh"))
                        assert "lowHistory" in compute and "remoteLightImg" in compute
                        compute.release()
                        continue
                    if stage in ("shadowcomp", "begin"):
                        program = ctx.compute_shader(shader("csh"))
                    else:
                        program = ctx.program(
                            vertex_shader=shader("vsh"), fragment_shader=shader("fsh")
                        )
                    if stage == "gbuffers_water":
                        assert "gaux2" in program
                        frag = shader("fsh")
                        guard = "ifdef" if tier == "High" else "ifndef"
                        frag += f"\n#{guard} LIGHTWEIGHT_WATER_SSR\n#error Wrong water path\n#endif\n"
                        ctx.program(vertex_shader=shader("vsh"), fragment_shader=frag).release()
                        if tier == "Medium":
                            for mode in (0, 1, 2):
                                def variant(ext):
                                    src = shader(ext).replace("#define REFLECTION 1", f"#define REFLECTION {mode}")
                                    return src.replace("//#define REFLECTION_PREVIOUS", "#define REFLECTION_PREVIOUS")
                                guard = "ifdef" if mode == 1 else "ifndef"
                                frag = variant("fsh") + f"\n#{guard} REFLECTION_PREVIOUS\n#error Wrong frame\n#endif\n"
                                alt = ctx.program(vertex_shader=variant("vsh"), fragment_shader=frag)
                                assert ("gaux2" in alt) == (mode != 0)
                                alt.release()
                    if tier == "Low":
                        if stage in ("shadow", "shadowcomp"):
                            assert "remoteLightImg" not in program and "voxelimg" not in program
                            assert "lightimg0" not in program and "lightimg1" not in program
                        if stage in ("gbuffers_terrain","gbuffers_entities","gbuffers_water","gbuffers_block"):
                            assert "remoteLightTex" in program and "lighttex0" not in program
                            assert "heldBlockLightValue" in program and "shadowtex0" not in program
                        if stage == "gbuffers_entities":
                            assert "remoteLightImg" in program
                        if stage == "composite1":
                            assert "remoteLightTex" not in program
                        if stage == "final":
                            assert "darknessLightFactor" not in program
                            assert "colortex10" not in program
                            assert "colortex0" in program and "noisetex" in program
                            assert "colortex1" in program
                        if stage in ("composite4","final"):
                            for radius in (0,1,2,3):
                                frag = shader("fsh").replace("#define BLOOM_RADIUS 1",f"#define BLOOM_RADIUS {radius or 1}")
                                if not radius:
                                    frag=frag.replace("#define LOW_BLOOM","// bloom off")
                                alt=ctx.program(vertex_shader=shader("vsh"),fragment_shader=frag)
                                if stage=="final":
                                    assert ("colortex1" in alt)==bool(radius)
                                    assert ("darknessLightFactor" in alt)==(radius==0)
                                alt.release()
                    program.release()
                    if tier == "Medium" and stage in ("composite", "composite1"):
                        # Optional refraction must disable packed rays in both passes.
                        frag = shader("fsh")
                        for mode in (1, 2):
                            refracted, matches = re.subn(
                                r"(?m)^([ \t]*#define REFRACTION )0\b",
                                lambda match, mode=mode: match[1] + str(mode),
                                frag,
                            )
                            if not matches:
                                raise ValueError("Missing REFRACTION option")
                            refracted += "\n#ifdef PACKED_SHAFTS\n#error Packed refraction\n#endif\n"
                            ctx.program(
                                vertex_shader=shader("vsh"), fragment_shader=refracted
                            ).release()
                except Exception as exc:
                    print(tier, world, stage, str(exc)[:500])
                    raise
            print(tier, world, len(stages), "OK")

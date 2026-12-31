"""Build Iris packs without changing the checkout."""

import argparse
import json
import re
from pathlib import Path
from zipfile import ZIP_DEFLATED, ZipFile

ROOT = Path(__file__).resolve().parents[1]
VERSION = "1.4.1"
DIRS = ("lang", "lib", "program", "tex", "world-1", "world0", "world1")
FILES = (
    "block.properties",
    "dimension.properties",
    "entity.properties",
    "item.properties",
    "shaders.properties",
    "LICENSE",
)
SETTINGS = "lib/settings.glsl"


def sources():
    paths = [ROOT / f for f in FILES]
    for folder in DIRS:
        paths.extend(
            p
            for p in (ROOT / folder).rglob("*")
            if p.is_file()
            and not any(part.startswith(".") for part in p.relative_to(ROOT).parts)
        )
    return {p.relative_to(ROOT).as_posix(): p.read_bytes() for p in paths}


def configure(settings, props, changes, tier):
    (profile,) = re.findall(r"^profile\.DEFAULT=(.*)$", props, re.MULTILINE)
    keys = [t.lstrip("!").split("=")[0] for t in profile.split()]
    unknown = changes.keys() - set(keys)
    if unknown:
        raise ValueError(f"Unknown profile options: {unknown}")
    tokens = []
    for key in keys:
        pattern = (
            rf"^(?P<off>//)?[ \t]*(?P<prefix>#define {key}\b|const (?:int|float) {key} =)"
            r"(?: (?P<num>-?[\d.]+))?(?P<end>;?(?: //\[(?P<choices>[^]]+)\])?)$"
        )
        (match,) = re.finditer(pattern, settings, re.MULTILINE)
        old = match["num"]
        if old is None:
            value = changes.get(key, not match["off"])
            if type(value) is not bool:
                raise ValueError(key)
            line = ("  " if value else "//") + match["prefix"]
            tokens.append(("" if value else "!") + key)
        else:
            value = str(changes.get(key, old))
            if value not in match["choices"].split():
                raise ValueError(f"Invalid {key}={value}")
            line = f"  {match['prefix']} {value}{match['end']}"
            tokens.append(f"{key}={value}")
        settings = settings[: match.start()] + line + settings[match.end() :]
    return settings, props.replace(
        "profile.DEFAULT=" + profile, "profile." + tier.upper() + "=" + " ".join(tokens)
    )


def variant(base, changes, tier, version, test_shaft_cull=False):
    data = base.copy()

    def read(key):
        return base[key].decode().replace("\r\n", "\n")

    settings, props = configure(
        read(SETTINGS), read("shaders.properties"), changes, tier
    )
    if tier in ("Medium", "Low"):
        level = 1 if tier == "Medium" else 2
        settings += f"\n#if REFLECTION == {level}\n#define LIGHTWEIGHT_WATER_SSR\n#undef REFLECTION_PREVIOUS\n#endif\n"
    if test_shaft_cull:
        settings = "#define TEST_SHAFT_CULL\n" + settings
    data[SETTINGS] = settings.encode()
    data["shaders.properties"] = props.encode()
    labels = {
        "High": ("高", "体积云、彩色阴影和完整反射。", "Volumetric clouds, colored shadows and full reflections."),
        "Medium": ("中", "天空盒云、柔和阴影和近景水面倒影。", "Skybox clouds, filtered shadows and near-field water reflections."),
        "Low": ("低", "原生分辨率、多人手灯、水面倒影与轻量泛光。", "Native resolution, player lights, water reflections and light bloom."),
    }
    title, zh_comment, en_comment = labels[tier]
    for code, label, comment in [("zh_CN", title, zh_comment), ("en_US", tier, en_comment)]:
        key = f"lang/{code}.lang"
        lang = re.sub(
            r"(?m)^(option\.ABOUT\.comment=FOGBSL |value\.ABOUT\.0=)[^\n]+$",
            lambda match: match[1] + version,
            read(key),
        )
        lang = re.sub(
            r"^profile.DEFAULT=.*", f"profile.{tier.upper()}=" + label, lang, flags=re.MULTILINE
        )
        lang = re.sub(
            r"^profile.comment=.*",
            "profile.comment=" + comment,
            lang,
            flags=re.MULTILINE,
        )
        if tier == "Medium":
            note = "仅完整反射档可用。" if code == "zh_CN" else "Full reflections only. "
            lang = lang.replace("option.REFLECTION_PREVIOUS.comment=", "option.REFLECTION_PREVIOUS.comment=" + note)
            water = "天空与近景水面倒影" if code == "zh_CN" else "Sky and nearby water reflections"
            lang = re.sub(r"(?m)^value\.REFLECTION\.1=.*$", "value.REFLECTION.1=" + water, lang)
        data[key] = lang.encode()
    return data


def pack(path, data, *, compute_only=False):
    path.parent.mkdir(parents=True, exist_ok=True)
    with ZipFile(path, "w", ZIP_DEFLATED) as archive:
        for key in sorted(data):
            archive.writestr(key if key == "LICENSE" else "shaders/" + key, data[key])
    with ZipFile(path) as archive:
        required = ["LICENSE", "shaders/shaders.properties", "shaders/" + SETTINGS]
        for i in (-1,0,1):
            required.append(f"shaders/world{i}/final.fsh")
            required.append(f"shaders/world{i}/composite." + ("csh" if compute_only else "fsh"))
        if archive.testzip() or not set(required).issubset(archive.namelist()):
            raise ValueError(f"Invalid shader archive {path}")
    print(path)


def load_tier_settings():
    medium = json.loads((ROOT / "config/medium.json").read_text(encoding="utf8"))
    return medium, medium | json.loads((ROOT / "config/low.json").read_text(encoding="utf8"))


def build(out, version=VERSION, benchmark=False):
    if not re.fullmatch(r"\d+\.\d+\.\d+", version):
        raise ValueError("Expected X.Y.Z")
    if __package__:
        from .low import install
    else:
        from low import install
    base = sources()
    medium, low = load_tier_settings()
    medium_data = variant(base, medium, "Medium", version)
    if not benchmark:
        packs = {
            "HIGH": variant(base, {}, "High", version),
            "MEDIUM": medium_data,
            "LOW": install(variant(base, low, "Low", version)),
        }
        for tier, data in packs.items():
            pack(out / f"FOGBSL-{version}-{tier}.zip", data, compute_only=tier=="LOW")
        return

    # Isolated fixtures for shaft_benchmark.py and resolve_benchmark.py.
    out = out / "benchmark"
    compact = medium | {"SHAFT_SAMPLES": 2, "MCBL_DISTANCE": 64, "SHADOW_FILTER": False}
    pack(out / "Low-Compact.zip", variant(base, compact, "Medium", version))
    pack(out / "Low-Round3.zip", medium_data)
    round_two = medium | {
        "FXAA": True,
        "SHARPEN": -1,
        "SKY_CLOUD_STEPS": 0,
        "BLOOM_KERNEL": 6,
        "BLOOM_RADIUS": 3,
    }
    pack(
        out / "Low-Half4.zip",
        variant(base, round_two | {"SHAFT_SAMPLES": 4}, "Medium", version),
    )
    pack(
        out / "Low-Full3.zip",
        variant(base, round_two | {"HALF_RES_SHAFTS": False}, "Medium", version),
    )
    round_one = round_two | {
        "HALF_RES_SHAFTS": False,
        "MCBL_FOG": True,
        "MCBL_HALF_HEIGHT": False,
        "SHADOW_TAPS": 9,
        "SHAFT_SAMPLES": 4,
    }
    for name, options in [
        ("Baseline", {"SHAFT_SAMPLES": 7}),
        ("A", {"LIGHT_SHAFT": False}),
        ("B", {"SHAFT_SAMPLES": 4}),
        ("C", {"SHAFT_SAMPLES": 4}),
    ]:
        pack(
            out / f"Low-{name}.zip",
            variant(
                base, round_one | options, "Medium", version, test_shaft_cull=name == "C"
            ),
        )


if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    parser.add_argument("--benchmark", action="store_true")
    parser.add_argument("--version", default=VERSION)
    args = parser.parse_args()
    build(ROOT / "dist", args.version, args.benchmark)

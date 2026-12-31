#if defined ENTITY_LIGHT_CAPTURE || (defined SHADOW && defined SHADOW_ENTITY && defined MULTICOLORED_BLOCKLIGHT && DYNAMIC_HANDLIGHT == 2)
#define ACTIVE_PLAYER_LIGHTS
#include "/lib/lighting/heldEmitters.glsl"
const int remoteLightCapacity = REMOTE_LIGHT_LIMIT;
// Row 0 uses columns 0..65 for up to 32 lights. Columns 80..111 hold
// conservative 4-block Z slab masks, cleared with the candidate table.
const ivec2 candidateCountCoord = ivec2(remoteLightCapacity, 0);
const int remoteMaskBase = 80;
const int remoteXYBase = remoteLightCapacity + 1;
const int remoteSlabCount = 32;
const int remoteSlabWidth = 256; // 4 blocks at 1/64-block precision
const int remoteRadius = 480; // 7.5 blocks
const int remoteUnitsPerBlock = 64;
const int remoteGridOrigin = 4096;
const uint remoteCoordMask = 65535u;

vec3 RemoteLightGridPosition(uint entry) {
    return vec3(entry & 511u, (entry >> 18u) & 511u, (entry >> 9u) & 511u);
}

#if defined VSH || defined CSH
// Row 0: Z/kind, count, XY, overflow. Rows 1/3: hashed keys and offsets.
// Rows 2/4: parallel dense lists of slot indices and keys, cleared by Iris.
layout(r32ui) coherent uniform uimage2D remoteLightImg;
const int candidateCapacity = 1024;

const ivec2 overflowCoord = ivec2(remoteLightCapacity * 2 + 1, 0);

float RemoteDistanceSq(uint entry) {
    vec3 offset = RemoteLightGridPosition(entry) - 256.0;
    return dot(offset, offset);
}
#endif

#ifdef VSH
uniform int entityId;
uniform int currentRenderedItemId;

void RecordRemoteLight(vec3 pos) {
    if (entityId != 10105) return;
    uint kind = HeldEmitter(currentRenderedItemId);
    if (kind == 0u || any(greaterThan(abs(pos), vec3(63.75)))) return;

    uvec3 q = uvec3(floor(pos * 4.0 + 256.5));
    uint entry = q.x | (q.z << 9u) | (q.y << 18u) | (kind << 27u);
    // Rounded 1/64-block offsets span [-8, 8], requiring five bits per axis.
    uvec3 sub = uvec3(floor(pos * float(remoteUnitsPerBlock) - (vec3(q) - 256.0) * 16.0 + 8.5));
    uint detail = sub.x | (sub.z << 5u) | (sub.y << 10u);
    uint hash = (entry * 2654435769u) >> 22u;
    for (int i = 0; i < candidateCapacity; ++i) {
        int slot = (int(hash) + i) % candidateCapacity;
        uint prev = imageAtomicCompSwap(remoteLightImg, ivec2(slot, 1), 0u, entry);
        if (prev == 0u || prev == entry) {
            imageAtomicMax(remoteLightImg, ivec2(slot, 3), detail);
            if (prev == entry) return;
            int index = int(imageAtomicAdd(remoteLightImg, candidateCountCoord, 1u));
            imageStore(remoteLightImg, ivec2(index, 2), uvec4(slot));
            imageStore(remoteLightImg, ivec2(index, 4), uvec4(entry));
            return;
        }
    }

    imageAtomicOr(remoteLightImg, overflowCoord, 1u);
    // Full table only: keep the nearest keys. Each failed swap means a
    // competing writer strictly improved a slot. No locks or spin waits.
    for (;;) {
        uint farthest = entry;
        float farthestSq = RemoteDistanceSq(entry);
        ivec2 target = ivec2(0);
        for (int i = 0; i < candidateCapacity; ++i) {
            ivec2 slot = ivec2(i, 1);
            uint prev = imageAtomicCompSwap(remoteLightImg, slot, 0u, entry);
            if (prev == entry) return;
            float d2 = RemoteDistanceSq(prev);
            if (d2 > farthestSq || (d2 == farthestSq && prev > farthest)) {
                farthestSq = d2;
                farthest = prev;
                target = slot;
            }
        }
        if (farthest == entry) return;
        if (imageAtomicCompSwap(remoteLightImg, target, farthest, entry) == farthest) return;
    }
}
#elif defined CSH
uvec3 RemoteEmissionPosition(uint entry, int slot, bool overflow) {
    uvec3 coarse = uvec3(RemoteLightGridPosition(entry)) * 16u;
    // Which slots get replaced depends on draw order, so ignore all offsets on overflow.
    if (overflow) return coarse;
    uint sub = imageLoad(remoteLightImg, ivec2(slot, 3)).r;
    return coarse + uvec3(sub & 31u, (sub >> 10u) & 31u, (sub >> 5u) & 31u) - 8u;
}

// One invocation after the shadow draw owns the dense list. Choose the
// nearest unclaimed vertex, breaking distance ties by packed key. Its
// position fixes both group membership and rank for the whole iteration.
void ResolveRemoteLights() {
    int count = int(imageLoad(remoteLightImg, candidateCountCoord).r);
    bool overflow = imageLoad(remoteLightImg, overflowCoord).r != 0u;
    // Overflow replacements update only the hash table, which is now dense.
    int keyRow = overflow ? 1 : 4;
    for (int slot = 0; slot < remoteLightCapacity && count > 0; ++slot) {
        uint anchor = 0u;
        float nearestSq = 1e9;
        for (int i = 0; i < count; ++i) {
            uint entry = imageLoad(remoteLightImg, ivec2(i, keyRow)).r;
            float d2 = RemoteDistanceSq(entry);
            if (d2 < nearestSq || (d2 == nearestSq && entry < anchor)) {
                nearestSq = d2;
                anchor = entry;
            }
        }

        uint kind = anchor >> 27u;
        bool cube = kind == EMITTER_SEA_LANTERN_OR_BEACON || kind == EMITTER_MAGMA_BLOCK ||
                    kind == EMITTER_WARM_LIGHT_15 || kind == EMITTER_SHROOMLIGHT ||
                    kind == EMITTER_CRYING_OBSIDIAN || kind == EMITTER_OCHRE_FROGLIGHT ||
                    kind == EMITTER_VERDANT_FROGLIGHT || kind == EMITTER_PEARLESCENT_FROGLIGHT;
        vec3 center = RemoteLightGridPosition(anchor);
        vec3 span = vec3(cube ? 3.0 : 2.0);
        uvec3 fine = uvec3(0u);
        int remaining = 0;
        for (int i = 0; i < count; ++i) {
            uint entry = imageLoad(remoteLightImg, ivec2(i, keyRow)).r;
            uint index = imageLoad(remoteLightImg, ivec2(i, 2)).r;
            vec3 delta = abs(RemoteLightGridPosition(entry) - center);
            if ((entry >> 27u) == kind && all(lessThanEqual(delta, span))) {
                uvec3 point = RemoteEmissionPosition(entry, int(index), overflow);
                if (point.y > fine.y || (point.y == fine.y &&
                    (point.z > fine.z || (point.z == fine.z && point.x > fine.x)))) {
                    fine = point;
                }
            } else {
                if (remaining != i) {
                    imageStore(remoteLightImg, ivec2(remaining, keyRow), uvec4(entry));
                    imageStore(remoteLightImg, ivec2(remaining, 2), uvec4(index));
                }
                ++remaining;
            }
        }
        imageStore(remoteLightImg, ivec2(slot, 0), uvec4((kind << 27u) | fine.z));
        imageStore(remoteLightImg, ivec2(slot + remoteXYBase, 0),
                   uvec4(fine.x | (fine.y << 16u)));
        // fine.z is in 1/64 blocks. Keep every slab within the 7.5-block radius.
        int firstCell = max(0, (int(fine.z) - remoteRadius) / remoteSlabWidth);
        int lastCell = min(remoteSlabCount - 1, (int(fine.z) + remoteRadius) / remoteSlabWidth);
        for (int cell = firstCell; cell <= lastCell; ++cell) {
            imageAtomicOr(remoteLightImg, ivec2(remoteMaskBase + cell, 0), 1u << uint(slot));
        }
        memoryBarrierImage();
        count = remaining;
    }
}
#else
uniform usampler2D remoteLightTex;
vec3 remoteLightColor = vec3(0.0);

float RemoteHandlight(vec3 pos) {
    float intensity = 0.0;
    vec3 gridPos = pos * float(remoteUnitsPerBlock) + float(remoteGridOrigin);
    // Clamping keeps surfaces just outside the capture volume lit.
    int cell = int(clamp(floor(gridPos.z / float(remoteSlabWidth)), 0.0, float(remoteSlabCount - 1)));
    uint mask = texelFetch(remoteLightTex, ivec2(remoteMaskBase + cell, 0), 0).r;
    while (mask != 0u) {
        #if __VERSION__ >= 400
        int i = findLSB(mask);
        #else
        // Iris can compile text and block entity fragments as GLSL 330.
        // Isolate one power of two, exactly representable even for bit 31.
        int i = int(log2(float(mask & (0u - mask))) + 0.5);
        #endif
        mask &= mask - 1u;
        uint entry = texelFetch(remoteLightTex, ivec2(i, 0), 0).r;
        if (entry == 0u) break;
        // Reject on Z before fetching packed XY. Same 7.5-block sphere as below.
        float z = float(entry & remoteCoordMask);
        if (abs(gridPos.z - z) >= float(remoteRadius)) continue;
        uint xy = texelFetch(remoteLightTex, ivec2(i + remoteXYBase, 0), 0).r;
        vec3 q = vec3(xy & remoteCoordMask, xy >> 16u, z);
        vec3 delta = gridPos - q;
        float distanceSquared = dot(delta, delta);
        // Even level 15 fades completely at 7.5 blocks (480 grid steps).
        if (distanceSquared >= float(remoteRadius * remoteRadius)) continue;

        EmitterData emitter = GetEmitterData(entry >> 27u);
        float d = sqrt(distanceSquared) / float(remoteUnitsPerBlock);
        float light = float(emitter.level) - 2.0 * d;
        intensity = max(intensity, light);
        // Smoothstep also zeros the tint outside this emitter's radius.
        float fade = smoothstep(0.0, 1.0, light);
        float weight = 0.5 * pow(0.3, d) * fade * fade;
        remoteLightColor += lightColorsRGB[emitter.colorIndex] * weight;
    }
    return min(intensity / 15.0, 0.9333);
}
#endif
#endif

#ifdef FSH
#if DYNAMIC_HANDLIGHT > 0
float BlendHandlight(float base, float light) {
    return log2(exp2(base * 32.0) + exp2(light * 32.0)) / 32.0;
}

vec2 ApplyDynamicHandlight(vec2 lightmap, vec3 worldPos) {
    float heldLightValue = max(float(heldBlockLightValue), float(heldBlockLightValue2));

    #if defined ACTIVE_PLAYER_LIGHTS
    float remote = RemoteHandlight(worldPos);
    if (remote > 0.0) {
        // Fade only the added brightness over the final half block.
        float added = max(BlendHandlight(lightmap.x, remote) - lightmap.x, 0.0);
        lightmap.x += added * smoothstep(0.0, 1.0, remote * 15.0);
    }
    #endif

    #ifdef ENTITY_LIGHT_CAPTURE
    // Blend tint by the contribution of the held lights, not by the ambient light.
    vec3 tint = remoteLightColor;
    if (heldLightValue > 0.0) {
        float d = length(worldPos + relativeEyePosition + vec3(0.0, 0.5, 0.0));
        if (2.0 * d < heldLightValue) {
            uint kind = HeldEmitter(heldBlockLightValue >= heldBlockLightValue2 ? heldItemId : heldItemId2);
            if (kind != 0u) tint += lightColorsRGB[EmitterColorIndex(kind)] * (0.5 * pow(0.3, d));
        }
    }
    float energy = dot(tint, tint);
    if (energy > 1e-10) {
        vec3 hue = tint * tint / energy;
        blocklightCol = mix(blocklightCol, hue * (2.0 * BLOCKLIGHT_I * BLOCKLIGHT_I),
                            smoothstep(0.0, 0.04, sqrt(energy)));
    }
    #endif
    if (heldLightValue == 0.0) return lightmap;
    
    vec3 heldLightPos = worldPos + relativeEyePosition + vec3(0.0, 0.5, 0.0);

    float handlight = min((heldLightValue - 2.0 * length(heldLightPos)) / 15.0,  0.9333);    
    lightmap.x = BlendHandlight(lightmap.x, handlight);

    return lightmap;
}

vec2 ApplyDynamicHandlightHand(vec2 lightmap) {
    float heldLightValue = max(float(heldBlockLightValue), float(heldBlockLightValue2));

    float handlight = min(heldLightValue / 15.0,  0.9333);    
    lightmap.x = max(lightmap.x, handlight);

    return lightmap;
}
#endif
#endif

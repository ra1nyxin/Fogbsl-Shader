#if defined SHADOW && defined SHADOW_ENTITY && defined MULTICOLORED_BLOCKLIGHT && DYNAMIC_HANDLIGHT == 2
#define ACTIVE_PLAYER_LIGHTS
#include "/lib/lighting/heldEmitters.glsl"
const int remoteLightCapacity = 8;

vec3 RemoteLightGridPosition(uint entry) {
    return vec3(entry & 511u, (entry >> 18u) & 511u, (entry >> 9u) & 511u);
}

#if defined VSH || defined CSH
// Row 0 holds the eight final lights and the candidate count. Rows 1 and
// 2 are a deduplication table and its dense list, cleared by Iris each frame.
layout(r32ui) coherent uniform uimage2D remoteLightImg;
const ivec2 candidateCountCoord = ivec2(remoteLightCapacity, 0);
const int candidateCapacity = 1024;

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
    // Claim one slot per distinct vertex. Only the first writer appends it.
    uint hash = (entry * 2654435769u) >> 22u;
    for (int i = 0; i < candidateCapacity; ++i) {
        int slot = (int(hash) + i) % candidateCapacity;
        uint prev = imageAtomicCompSwap(remoteLightImg, ivec2(slot, 1), 0u, entry);
        if (prev == entry) return;
        if (prev == 0u) {
            int index = int(imageAtomicAdd(remoteLightImg, candidateCountCoord, 1u));
            imageStore(remoteLightImg, ivec2(index, 2), uvec4(entry));
            return;
        }
    }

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
// One invocation after the shadow draw owns the dense list. Choose the
// nearest unclaimed vertex, breaking distance ties by packed key. Its
// position fixes both group membership and rank for the whole iteration.
void ResolveRemoteLights() {
    int count = int(imageLoad(remoteLightImg, candidateCountCoord).r);
    // Overflow replacements update only the full hash table, which is
    // already dense. Below capacity, use the compact append list.
    int row = count == candidateCapacity ? 1 : 2;
    for (int slot = 0; slot < remoteLightCapacity && count > 0; ++slot) {
        uint anchor = 0u;
        float nearestSq = 1e9;
        for (int i = 0; i < count; ++i) {
            uint entry = imageLoad(remoteLightImg, ivec2(i, row)).r;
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
        uint emission = anchor;
        int remaining = 0;
        for (int i = 0; i < count; ++i) {
            uint entry = imageLoad(remoteLightImg, ivec2(i, row)).r;
            vec3 delta = abs(RemoteLightGridPosition(entry) - center);
            if ((entry >> 27u) == kind && all(lessThanEqual(delta, span))) {
                // Y, then Z, then X. The emission point never moves the anchor.
                emission = max(emission, entry);
            } else {
                if (remaining != i) imageStore(remoteLightImg, ivec2(remaining, row), uvec4(entry));
                ++remaining;
            }
        }
        imageStore(remoteLightImg, ivec2(slot, 0), uvec4(emission));
        memoryBarrierImage();
        count = remaining;
    }
}
#else
uniform usampler2D remoteLightTex;
vec3 remoteLightColor = vec3(0.0);

float RemoteHandlight(vec3 pos) {
    float intensity = 0.0;
    vec3 gridPos = pos * 4.0 + 256.0;
    for (int i = 0; i < remoteLightCapacity; ++i) {
        uint entry = texelFetch(remoteLightTex, ivec2(i, 0), 0).r;
        if (entry == 0u) break;
        vec3 q = RemoteLightGridPosition(entry);
        vec3 delta = gridPos - q;
        float distanceSquared = dot(delta, delta);
        // Even level 15 fades completely at 7.5 blocks (30 grid steps).
        if (distanceSquared >= 30.0 * 30.0) continue;

        EmitterData emitter = GetEmitterData(entry >> 27u);
        float d = 0.25 * sqrt(distanceSquared);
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

const uint EMITTER_NONE = 0u;
const uint EMITTER_TORCH = 1u;
const uint EMITTER_SOUL_TORCH = 2u;
const uint EMITTER_REDSTONE_TORCH = 3u;
const uint EMITTER_COPPER_TORCH = 4u;
const uint EMITTER_COPPER_LANTERN = 5u;
const uint EMITTER_GLOW_LICHEN = 6u;
const uint EMITTER_SEA_LANTERN_OR_BEACON = 7u;
const uint EMITTER_SOUL_LANTERN_OR_CAMPFIRE = 8u;
const uint EMITTER_WARM_LIGHT_15 = 9u;
const uint EMITTER_SHROOMLIGHT = 10u;
const uint EMITTER_MAGMA_BLOCK = 11u;
const uint EMITTER_SMALL_AMETHYST_BUD = 12u;
const uint EMITTER_MEDIUM_AMETHYST_BUD = 13u;
const uint EMITTER_LARGE_AMETHYST_BUD = 14u;
const uint EMITTER_AMETHYST_CLUSTER = 15u;
const uint EMITTER_END_ROD = 16u;
const uint EMITTER_CRYING_OBSIDIAN = 17u;
const uint EMITTER_OCHRE_FROGLIGHT = 18u;
const uint EMITTER_VERDANT_FROGLIGHT = 19u;
const uint EMITTER_PEARLESCENT_FROGLIGHT = 20u;
const uint EMITTER_SEA_PICKLE = 21u;
const uint EMITTER_FIREFLY_BUSH = 22u;
const uint EMITTER_LAVA_BUCKET = 23u;

// Iris reports the default block state for block items and the item ID otherwise.
uint HeldEmitter(int id) {
    if (id == 15039 || id == 139) return EMITTER_TORCH;
    if (id == 15044 || id == 144) return EMITTER_SOUL_TORCH;
    if (id == 15026 || id == 126) return EMITTER_REDSTONE_TORCH;
    if (id == 15043 || id == 143) return EMITTER_COPPER_TORCH;
    if (id == 15118 || id == 15618 || id == 543) return EMITTER_COPPER_LANTERN;
    if (id == 16343 || id == 800) return EMITTER_GLOW_LICHEN;
    if (id == 16419 || id == 619 || id == 15519 || id == 225) return EMITTER_SEA_LANTERN_OR_BEACON;
    if (id == 15119 || id == 15619 || id == 219 || id == 15019 || id == 119) return EMITTER_SOUL_LANTERN_OR_CAMPFIRE;
    if (id == 15014 || id == 114 || id == 15114 || id == 15614 || id == 214) return EMITTER_WARM_LIGHT_15;
    if (id == 15102 || id == 202) return EMITTER_SHROOMLIGHT;
    if (id == 700) return EMITTER_LAVA_BUCKET;
    if (id == 16402 || id == 300) return EMITTER_MAGMA_BLOCK;
    if (id == 15047 || id == 900) return EMITTER_SMALL_AMETHYST_BUD;
    if (id == 16347 || id == 1000) return EMITTER_MEDIUM_AMETHYST_BUD;
    if (id == 15022 || id == 1100) return EMITTER_LARGE_AMETHYST_BUD;
    if (id == 16322 || id == 1200) return EMITTER_AMETHYST_CLUSTER;
    if (id == 15025 || id == 125) return EMITTER_END_ROD;
    if (id == 15035 || id == 135) return EMITTER_CRYING_OBSIDIAN;
    if (id == 15015 || id == 115) return EMITTER_OCHRE_FROGLIGHT;
    if (id == 15017 || id == 117) return EMITTER_VERDANT_FROGLIGHT;
    if (id == 15023 || id == 123) return EMITTER_PEARLESCENT_FROGLIGHT;
    if (id == 15018 || id == 118) return EMITTER_SEA_PICKLE;
    if (id == 10039) return EMITTER_FIREFLY_BUSH;
    return EMITTER_NONE;
}

struct EmitterData {
    uint level;
    int colorIndex;
};

EmitterData GetEmitterData(uint kind) {
    switch (kind) {
        case EMITTER_TORCH: return EmitterData(14u, 38);
        case EMITTER_SOUL_TORCH: return EmitterData(10u, 43);
        case EMITTER_REDSTONE_TORCH: return EmitterData(7u, 25);
        case EMITTER_COPPER_TORCH: return EmitterData(14u, 42);
        case EMITTER_COPPER_LANTERN: return EmitterData(15u, 17);
        case EMITTER_GLOW_LICHEN: return EmitterData(7u, 42);
        case EMITTER_SEA_LANTERN_OR_BEACON: return EmitterData(15u, 18);
        case EMITTER_SOUL_LANTERN_OR_CAMPFIRE: return EmitterData(10u, 18);
        case EMITTER_WARM_LIGHT_15: return EmitterData(15u, 13);
        case EMITTER_SHROOMLIGHT:
        case EMITTER_LAVA_BUCKET: return EmitterData(15u, 1);
        case EMITTER_MAGMA_BLOCK: return EmitterData(3u, 1);
        case EMITTER_SMALL_AMETHYST_BUD: return EmitterData(1u, 46);
        case EMITTER_MEDIUM_AMETHYST_BUD: return EmitterData(2u, 46);
        case EMITTER_LARGE_AMETHYST_BUD: return EmitterData(4u, 21);
        case EMITTER_AMETHYST_CLUSTER: return EmitterData(5u, 21);
        case EMITTER_END_ROD: return EmitterData(14u, 24);
        case EMITTER_CRYING_OBSIDIAN: return EmitterData(10u, 34);
        case EMITTER_OCHRE_FROGLIGHT: return EmitterData(15u, 14);
        case EMITTER_VERDANT_FROGLIGHT: return EmitterData(15u, 16);
        case EMITTER_PEARLESCENT_FROGLIGHT: return EmitterData(15u, 22);
        case EMITTER_SEA_PICKLE: return EmitterData(6u, 17);
        case EMITTER_FIREFLY_BUSH: return EmitterData(2u, 38);
        default: return EmitterData(0u, 0);
    }
}

uint EmitterLevel(uint kind) {
    return GetEmitterData(kind).level;
}

int EmitterColorIndex(uint kind) {
    return GetEmitterData(kind).colorIndex;
}

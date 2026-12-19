-- Exact source paths. Optional C1 crop: x, y, width, height in source pixels.
local sources = {
    ["__reskins-angels__/graphics/entity/smelting/pellet-press/pellet-press-base-baked.png"] = {
        width = 200, height = 199, frames = 60, columns = 10,
        crop = {14, 28, 173, 157},
        static = "__reskins-angels__/graphics/entity/smelting/pellet-press/pellet-press-base-baked-gfx-static.png",
        animation = "__reskins-angels__/graphics/entity/smelting/pellet-press/pellet-press-base-baked-gfx-animation.png",
        reference = "__reskins-angels__/graphics/entity/smelting/pellet-press/pellet-press-base-baked-gfx-reference.png",
    },
    ["__reskins-bobs__/graphics/entity/assembly/centrifuge/centrifuge-B-baked.png"] = {
        width = 156, height = 234, frames = 64, columns = 8, crop = {38, 1, 82, 169},
        static = "__reskins-bobs__/graphics/entity/assembly/centrifuge/centrifuge-B-baked-gfx-static.png",
        animation = "__reskins-bobs__/graphics/entity/assembly/centrifuge/centrifuge-B-baked-gfx-animation.png",
        reference = "__reskins-bobs__/graphics/entity/assembly/centrifuge/centrifuge-B-baked-gfx-reference.png",
    },
    ["__reskins-bobs__/graphics/entity/assembly/centrifuge/centrifuge-A-baked.png"] = {
        width = 139, height = 246, frames = 64, columns = 8,
        static = "__reskins-bobs__/graphics/entity/assembly/centrifuge/centrifuge-A-baked-gfx-static.png",
        animation = "__reskins-bobs__/graphics/entity/assembly/centrifuge/centrifuge-A-baked-gfx-animation.png",
        reference = "__reskins-bobs__/graphics/entity/assembly/centrifuge/centrifuge-A-baked-gfx-reference.png",
    },
    ["__angelsrefininggraphics__/graphics/entity/clarifier/clarifier-base.png"] = {
        width = 374, height = 365, frames = 64, columns = 8, crop = {4, 45, 323, 269},
        static = "__angelsrefininggraphics__/graphics/entity/clarifier/clarifier-base-gfx-static.png",
        animation = "__angelsrefininggraphics__/graphics/entity/clarifier/clarifier-base-gfx-animation.png",
        reference = "__angelsrefininggraphics__/graphics/entity/clarifier/clarifier-base-gfx-reference.png",
    },
    ["__angelsrefininggraphics__/graphics/entity/ore-sorting-facility/ore-sorting-facility-base.png"] = {
        width = 449, height = 458, frames = 40, columns = 10, crop = {62, 0, 340, 381},
        static = "__angelsrefininggraphics__/graphics/entity/ore-sorting-facility/ore-sorting-facility-base-gfx-static.png",
        animation = "__angelsrefininggraphics__/graphics/entity/ore-sorting-facility/ore-sorting-facility-base-gfx-animation.png",
        reference = "__angelsrefininggraphics__/graphics/entity/ore-sorting-facility/ore-sorting-facility-base-gfx-reference.png",
    },
    ["__angelsbioprocessinggraphics__/graphics/entity/bio-refugium/bio-refugium-fish.png"] = {
        width = 288, height = 288, frames = 49, columns = 7, crop = {37, 50, 166, 191},
        static = "__angelsbioprocessinggraphics__/graphics/entity/bio-refugium/bio-refugium-fish-gfx-static.png",
        animation = "__angelsbioprocessinggraphics__/graphics/entity/bio-refugium/bio-refugium-fish-gfx-animation.png",
        reference = "__angelsbioprocessinggraphics__/graphics/entity/bio-refugium/bio-refugium-fish-gfx-reference.png",
    },
    ["__reskins-bobs__/graphics/entity/assembly/centrifuge/base-2.0/centrifuge-C.png"] = {
        width = 237, height = 214, frames = 64, columns = 8, crop = {49, 0, 109, 140},
        static = "__reskins-bobs__/graphics/entity/assembly/centrifuge/base-2.0/centrifuge-C-gfx-static.png",
        animation = "__reskins-bobs__/graphics/entity/assembly/centrifuge/base-2.0/centrifuge-C-gfx-animation.png",
        reference = "__reskins-bobs__/graphics/entity/assembly/centrifuge/base-2.0/centrifuge-C-gfx-reference.png",
    },
    ["__angelssmeltinggraphics__/graphics/entity/pellet-press/pellet-press-base.png"] = {
        width = 200, height = 199, frames = 60, columns = 10,
        crop = {14, 28, 173, 157},
        static = "__angelssmeltinggraphics__/graphics/entity/pellet-press/pellet-press-base-gfx-static.png",
        animation = "__angelssmeltinggraphics__/graphics/entity/pellet-press/pellet-press-base-gfx-animation.png",
        reference = "__angelssmeltinggraphics__/graphics/entity/pellet-press/pellet-press-base-gfx-reference.png",
    },
    ["__angelsindustriesgraphics__/graphics/entity/main-lab/main-lab.png"] = {
        width = 288, height = 352, frames = 42, columns = 7,
        static = "__angelsindustriesgraphics__/graphics/entity/main-lab/main-lab-gfx-static.png",
        animation = "__angelsindustriesgraphics__/graphics/entity/main-lab/main-lab-gfx-animation.png",
        reference = "__angelsindustriesgraphics__/graphics/entity/main-lab/main-lab-gfx-reference.png",
    },
    ["__reskins-bobs__/graphics/entity/power/steam-engine/steam-engine-H-baked.png"] = {
        width = 352, height = 257, frames = 32, columns = 8, crop = {68, 0, 221, 236},
        static = "__reskins-bobs__/graphics/entity/power/steam-engine/steam-engine-H-baked-gfx-static.png",
        animation = "__reskins-bobs__/graphics/entity/power/steam-engine/steam-engine-H-baked-gfx-animation.png",
        reference = "__reskins-bobs__/graphics/entity/power/steam-engine/steam-engine-H-baked-gfx-reference.png",
    },
    ["__reskins-bobs__/graphics/entity/assembly/centrifuge/base-2.0/centrifuge-B.png"] = {
        width = 156, height = 234, frames = 64, columns = 8,
        static = "__reskins-bobs__/graphics/entity/assembly/centrifuge/base-2.0/centrifuge-B-gfx-static.png",
        animation = "__reskins-bobs__/graphics/entity/assembly/centrifuge/base-2.0/centrifuge-B-gfx-animation.png",
        reference = "__reskins-bobs__/graphics/entity/assembly/centrifuge/base-2.0/centrifuge-B-gfx-reference.png",
    },
    ["__angelssmeltinggraphics__/graphics/entity/induction-furnace/induction-furnace-idle-animation-flipped.png"] = {
        width = 288, height = 310, frames = 36, columns = 6,
        crop = {15, 3, 273, 226},
        static = "__angelssmeltinggraphics__/graphics/entity/induction-furnace/induction-furnace-idle-animation-flipped-gfx-static.png",
        animation = "__angelssmeltinggraphics__/graphics/entity/induction-furnace/induction-furnace-idle-animation-flipped-gfx-animation.png",
        reference = "__angelssmeltinggraphics__/graphics/entity/induction-furnace/induction-furnace-idle-animation-flipped-gfx-reference.png",
    },
    ["__angelssmeltinggraphics__/graphics/entity/induction-furnace/induction-furnace-idle-animation.png"] = {
        width = 288, height = 312, frames = 36, columns = 6,
        static = "__angelssmeltinggraphics__/graphics/entity/induction-furnace/induction-furnace-idle-animation-gfx-static.png",
        animation = "__angelssmeltinggraphics__/graphics/entity/induction-furnace/induction-furnace-idle-animation-gfx-animation.png",
        reference = "__angelssmeltinggraphics__/graphics/entity/induction-furnace/induction-furnace-idle-animation-gfx-reference.png",
    },
    ["__angelsbioprocessinggraphics__/graphics/entity/bio-refugium/bio-refugium-puffer.png"] = {
        width = 224, height = 256, frames = 36, columns = 6, crop = {53, 28, 122, 158},
        static = "__angelsbioprocessinggraphics__/graphics/entity/bio-refugium/bio-refugium-puffer-gfx-static.png",
        animation = "__angelsbioprocessinggraphics__/graphics/entity/bio-refugium/bio-refugium-puffer-gfx-animation.png",
        reference = "__angelsbioprocessinggraphics__/graphics/entity/bio-refugium/bio-refugium-puffer-gfx-reference.png",
    },
    ["__angelssmeltinggraphics__/graphics/entity/induction-furnace/induction-furnace-animation-flipped.png"] = {
        width = 288, height = 310, frames = 36, columns = 6,
        static = "__angelssmeltinggraphics__/graphics/entity/induction-furnace/induction-furnace-animation-flipped-gfx-static.png",
        animation = "__angelssmeltinggraphics__/graphics/entity/induction-furnace/induction-furnace-animation-flipped-gfx-animation.png",
        reference = "__angelssmeltinggraphics__/graphics/entity/induction-furnace/induction-furnace-animation-flipped-gfx-reference.png",
    },
    ["__angelssmeltinggraphics__/graphics/entity/induction-furnace/induction-furnace-animation.png"] = {
        width = 288, height = 312, frames = 36, columns = 6,
        static = "__angelssmeltinggraphics__/graphics/entity/induction-furnace/induction-furnace-animation-gfx-static.png",
        animation = "__angelssmeltinggraphics__/graphics/entity/induction-furnace/induction-furnace-animation-gfx-animation.png",
        reference = "__angelssmeltinggraphics__/graphics/entity/induction-furnace/induction-furnace-animation-gfx-reference.png",
    },
    ["__reskins-bobs__/graphics/entity/assembly/centrifuge/base-2.0/centrifuge-A.png"] = {
        width = 139, height = 246, frames = 64, columns = 8,
        static = "__reskins-bobs__/graphics/entity/assembly/centrifuge/base-2.0/centrifuge-A-gfx-static.png",
        animation = "__reskins-bobs__/graphics/entity/assembly/centrifuge/base-2.0/centrifuge-A-gfx-animation.png",
        reference = "__reskins-bobs__/graphics/entity/assembly/centrifuge/base-2.0/centrifuge-A-gfx-reference.png",
    },
    ["__ic-more-qualities__/graphics/entity/refine-workshop/refine-workshop.png"] = {
        width = 214, height = 226, frames = 32, columns = 8, crop = {39, 0, 118, 99},
        static = "__ic-more-qualities__/graphics/entity/refine-workshop/refine-workshop-gfx-static.png",
        animation = "__ic-more-qualities__/graphics/entity/refine-workshop/refine-workshop-gfx-animation.png",
        reference = "__ic-more-qualities__/graphics/entity/refine-workshop/refine-workshop-gfx-reference.png",
    },
    ["__bobmining__/graphics/entity/water-miner/water-miner-horsehead.png"] = {
        width = 206, height = 202, frames = 40, columns = 8, crop = {11, 0, 195, 165},
        static = "__bobmining__/graphics/entity/water-miner/water-miner-horsehead-gfx-static.png",
        animation = "__bobmining__/graphics/entity/water-miner/water-miner-horsehead-gfx-animation.png",
        reference = "__bobmining__/graphics/entity/water-miner/water-miner-horsehead-gfx-reference.png",
    },
    ["__angelsrefininggraphics__/graphics/entity/salination-plant/salination-plant-base.png"] = {
        width = 484, height = 540, frames = 36, columns = 6, crop = {77, 22, 375, 408},
        static = "__angelsrefininggraphics__/graphics/entity/salination-plant/salination-plant-base-gfx-static.png",
        animation = "__angelsrefininggraphics__/graphics/entity/salination-plant/salination-plant-base-gfx-animation.png",
        reference = "__angelsrefininggraphics__/graphics/entity/salination-plant/salination-plant-base-gfx-reference.png",
    },
}

local machines = require("__zzzparanoidal__/tweaks/custom/graphics-c1-machines")
for filename, spec in pairs(machines) do
    local stem = filename:sub(1, -5) .. "-gfx-"
    sources[filename] = {
        width = spec[1], height = spec[2], frames = spec[3], columns = spec[4],
        crop = {spec[5], spec[6], spec[7], spec[8]},
        static = stem .. "static.png", animation = stem .. "animation.png", reference = stem .. "reference.png",
    }
end
-- Reskins only changes the static surface; keep the Angel motion and IC reference.
for _, kind in ipairs({"butchery", "refugium-fish", "refugium-biter", "refugium-puffer"}) do
    local folder = kind == "butchery" and "bio-butchery" or "bio-refugium"
    local original = "__angelsbioprocessinggraphics__/graphics/entity/" .. folder .. "/bio-" .. kind
    local stem = "__reskins-compatibility__/graphics/entity/extendedangels/" .. kind .. "/bio-" .. kind
    local variant = table.deepcopy(sources[original .. ".png"])
    variant.static = stem .. "-gfx-static.png"
    sources[stem .. ".png"] = variant
end
return sources

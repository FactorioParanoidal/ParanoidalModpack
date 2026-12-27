-- Frame width, height, count, columns; optional crop x, y, width, height.
-- The Angel profiles are also used by the mods' standalone sheet converters.
local sheets = require("__angelsrefininggraphics__/machine-sheets")
local extra = {
    ["__reskins-angels__/graphics/entity/smelting/pellet-press/pellet-press-base-baked.png"] = {200, 199, 60, 10, 14, 28, 173, 157},
    ["__reskins-bobs__/graphics/entity/assembly/centrifuge/centrifuge-B-baked.png"] = {156, 234, 64, 8, 38, 1, 82, 169},
    ["__reskins-bobs__/graphics/entity/assembly/centrifuge/centrifuge-A-baked.png"] = {139, 246, 64, 8},
    ["__reskins-bobs__/graphics/entity/assembly/centrifuge/base-2.0/centrifuge-C.png"] = {237, 214, 64, 8, 49, 0, 109, 140},
    ["__reskins-bobs__/graphics/entity/power/steam-engine/steam-engine-H-baked.png"] = {352, 257, 32, 8, 68, 0, 221, 236},
    ["__reskins-bobs__/graphics/entity/assembly/centrifuge/base-2.0/centrifuge-B.png"] = {156, 234, 64, 8},
    ["__reskins-bobs__/graphics/entity/assembly/centrifuge/base-2.0/centrifuge-A.png"] = {139, 246, 64, 8},
    ["__ic-more-qualities__/graphics/entity/refine-workshop/refine-workshop.png"] = {214, 226, 32, 8, 39, 0, 118, 99},
    ["__bobmining__/graphics/entity/water-miner/water-miner-horsehead.png"] = {206, 202, 40, 8, 11, 0, 195, 165},
}
local machines = require("__zzzparanoidal__/tweaks/custom/graphics-c1-machines")
local sources = {}
for _, group in ipairs({extra, sheets.refining, sheets.refugium, sheets.smelting, machines}) do
    for filename, spec in pairs(group) do sources[filename] = sheets.describe(filename, spec) end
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

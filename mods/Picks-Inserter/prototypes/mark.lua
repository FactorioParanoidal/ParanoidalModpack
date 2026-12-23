--[[ Copyright (c) 2019 - 2026 Picklock
 * Part of Picklocks Inserter
 * mark.lua
 * Version 2.1.4.62
 *
 * See LICENSE.MD in the project directory for license information.
--]]

-- Retain the prototype for old saved marks and its entity icon for rendering.
local myModName = "__Picks-Inserter__"
local myMark = {
    type = "simple-entity-with-force",
    name = "PI_mark",
    -- Paranoidal: a marker drawn over changed inserters, not selectable; hidden from the entity lists (turret priority targets)
    hidden = true,
    hidden_in_factoriopedia = true,
    is_military_target = false,
    flags = {"not-blueprintable", "not-deconstructable", "not-on-map", "placeable-off-grid", "not-repairable"},
    icon = myModName.."/graphics/mark/PI_mark_32.png",
    icon_size = 32,
    max_health = 100,
    selectable_in_game = false,
    mined_sound = nil,
    minable = nil,
    collision_box = nil,
    selection_box = nil,
    collision_mask = {layers ={}}, -- ab V2.0
    render_layer = "explosion",
    vehicle_impact_sound = nil,
    pictures =
    {
        {
            --1 marked
            filename = myModName.."/graphics/mark/PI_mark_32.png",
            priority = "extra-high",
            x = 0,
            y = 0,
            width = 32,
            height = 32,
            scale = 0.3,
            shift = {0, -0.3}
        },
    },
}

data:extend({myMark})
	
	
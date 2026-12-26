local hit_effects = require("__base__/prototypes/entity/hit-effects")
local util = require("util")
local magnification = 5

-- The dome spans 15 tiles instead of 3. Scale both the artwork and its anchor
-- around the entity origin, keeping active and idle geometry identical.
local function animation(active)
    local factor = magnification
    local layers = {}
    local function add(sheet, width, height, x, y, animated)
        local layer = {
            filename = "__base__/graphics/entity/lab/lab" .. sheet .. ".png",
            width = width, height = height, scale = 0.5 * factor,
            shift = util.by_pixel(x * factor, y * factor),
        }
        if active then
            layer.animation_speed = 1 / 3
            if animated then
                layer.frame_count, layer.line_length = 33, 11
            else
                layer.repeat_count, layer.line_length = 33, 1
            end
        end
        layers[#layers + 1] = layer
        return layer
    end
    add("", 194, 174, 0, 1.5, true)
    add("-integration", 242, 162, 0, 15.5)
    if active then
        local light = add("-light", 216, 194, 0, 0, true)
        light.blend_mode, light.draw_as_light = "additive", true
    end
    add("-shadow", 242, 136, 13, 11).draw_as_shadow = true
    return {layers = layers}
end

data:extend{{
    type = "item",
    name = "big-lab",
    icon = "__BigLabFork__/biglab.png",
    icon_size = 32,
    subgroup = "production-machine",
    order = "z[lab]-b",
    place_result = "big-lab",
    stack_size = 1,
}, {
    type = "recipe",
    name = "big-lab",
    enabled = false,
    energy_required = 2,
    ingredients = {
        {type = "item", name = "electronic-circuit", amount = 25},
        {type = "item", name = "lab", amount = 25},
    },
    results = {{type = "item", name = "big-lab", amount = 1}},
}, {
    type = "lab",
    name = "big-lab",
    circuit_connector = circuit_connector_definitions.create_single(universal_connector_template,
        {variation = 18, main_offset = util.by_pixel(143, 126), shadow_offset = util.by_pixel(147, 132), show_shadow = true}),
    circuit_wire_max_distance = 12,
    icon = "__BigLabFork__/biglab.png",
    icon_size = 32,
    flags = {"placeable-player", "player-creation"},
    minable = {mining_time = 1, result = "big-lab"},
    max_health = 1500,
    corpse = "big-remnants",
    dying_explosion = "medium-explosion",
    collision_box = {{-7.2, -7.2}, {7.2, 7.2}},
    selection_box = {{-7.5, -7.5}, {7.5, 7.5}},
    damaged_trigger_effect = hit_effects.entity(),
    light = {intensity = 0.75, size = 8, color = {r = 1.0, g = 1.0, b = 1.0}},
    on_animation = animation(true),
    off_animation = animation(false),
    working_sound = {
        sound = {
            filename = "__base__/sound/lab.ogg", volume = 0.7,
            audible_distance_modifier = 0.7,
            modifiers = {volume_multiplier("main-menu", 2.2), volume_multiplier("tips-and-tricks", 0.8)} ---@diagnostic disable-line: undefined-global
        },
        fade_in_ticks = 4,
        fade_out_ticks = 20
    },
    impact_category = "glass",
    open_sound = {filename = "__base__/sound/open-close/lab-open.ogg", volume = 0.6},
    close_sound = {filename = "__base__/sound/open-close/lab-close.ogg", volume = 0.6},
    energy_source = {
        type = "electric",
        usage_priority = "secondary-input",
    },
    energy_usage = "1500kW",
    researching_speed = 25,
    -- Give data-updates consumers the same starting set as the regular lab.
    inputs = table.deepcopy(data.raw.lab.lab and data.raw.lab.lab.inputs or {}),
    module_slots = 6,
    icons_positioning = {
        {inventory_index = defines.inventory.lab_modules, shift = {0, 0.6}}, ---@diagnostic disable-line: assign-type-mismatch
        {inventory_index = defines.inventory.lab_input, shift = {0, 0}, separation_multiplier = 1/1.1}, ---@diagnostic disable-line: assign-type-mismatch
    },
}}

---@diagnostic disable: undefined-global
if DiscoScience and DiscoScience.prepareLab then
    DiscoScience.prepareLab(data.raw["lab"]["big-lab"])
end
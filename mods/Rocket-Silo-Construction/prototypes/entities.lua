local sounds = require('__base__/prototypes/entity/sounds.lua')
local sites = require('sites')
local catalog = require('prototypes.catalog')
local directory = '__Rocket-Silo-Construction__/graphics/entity/'
local power = math.ceil(150 * settings.startup['rsc-st-power-mp'].value) .. 'MW'
local function square(r) return {{-r, -r}, {r, r}} end

local function remnant(stage)
    return {
        type = 'corpse', name = sites.main.machines[stage] .. '_remnant',
        icon = '__base__/graphics/icons/remnants.png', icon_size = 64,
        flags = {'placeable-neutral', 'building-direction-8-way', 'not-on-map'},
        subgroup = 'remnants', order = 'z-z-z', selection_box = square(4.5), tile_width = 9, tile_height = 9,
        selectable_in_game = false, time_before_removed = 60 * 60 * 15, final_render_layer = 'remnants',
        remove_on_tile_placement = false,
        animation = {
            filename = directory .. 'hr-rs-stage' .. stage .. '_remnant.png', width = 608, height = 596,
            line_length = 1, frame_count = 1, direction_count = 1, scale = 0.5,
        },
    }
end

local function animation(stage, cargo)
    if cargo and stage == 2 then
        return {filename = directory .. 'hr-rs-stage2-serlp.png', width = 640, height = 640, scale = 0.5}
    end
    local function layer(suffix)
        return {
            filename = directory .. 'hr-rs-stage' .. stage .. suffix .. '.png',
            width = 608, height = 596, scale = 0.5, draw_as_shadow = suffix ~= '',
        }
    end
    local layers = {layer('')}
    if stage >= 5 then layers[2] = layer('_shadow') end
    return {layers = layers}
end

local function fluid_boxes(cargo)
    local connections, direction = {}, defines.direction
    local function connect(x, y, facing)
        connections[#connections + 1] = {flow_direction = 'input', position = {x, y}, direction = facing}
    end
    if cargo then
        for _, offset in ipairs({-0.5, 0.5}) do
            connect(-4.5, offset, direction.west)
            connect(4.5, offset, direction.east)
            connect(offset, -4.5, direction.north)
            connect(offset, 4.5, direction.south)
        end
    else
        connect(0, -4, direction.north)
        connect(-4, 0, direction.west)
        connect(4, 0, direction.east)
        connect(0, 4, direction.south)
    end
    return {{volume = 1000, production_type = 'input', pipe_covers = pipecoverspictures(), pipe_connections = connections}}
end

local function machine(variant, stage)
    local cargo, main = variant == sites.cargo, variant == sites.main
    local collision = main and square(4.4) or table.deepcopy(data.raw[variant.class][variant.final].collision_box)
    local corpse = stage == 1 and 3 or stage
    local result = {
        type = 'assembling-machine', name = variant.machines[stage], icons = catalog.icons(variant),
        flags = {'placeable-neutral', 'placeable-player', 'player-creation'},
        hidden = stage > 1, order = (stage >= 2 and stage <= 4) and 'r-s' or nil,
        minable = {mining_time = 60, result = variant.kit}, max_health = 3000,
        corpse = corpse <= 4 and sites.main.machines[corpse] .. '_remnant' or 'rocket-silo-remnants',
        dying_explosion = 'massive-explosion',
        resistances = {{type = 'fire', percent = 70}, {type = 'impact', percent = 60}},
        collision_box = collision, selection_box = main and square(4.5) or table.deepcopy(collision),
        graphics_set = {animation = animation(stage, cargo)}, vehicle_impact_sound = sounds.generic_impact,
        working_sound = {
            sound = {filename = '__base__/sound/electric-mining-drill.ogg', volume = 1}, apparent_volume = 2,
        },
        crafting_categories = {'rsc-stage' .. stage}, fixed_recipe = variant.recipes[stage], crafting_speed = 1,
        energy_source = {type = 'electric', usage_priority = 'secondary-input', emissions_per_minute = {pollution = 200}},
        energy_usage = power, module_slots = 0, allowed_effects = {'speed'}, return_ingredients_on_change = true,
        open_sound = sounds.machine_open, close_sound = sounds.machine_close,
    }
    if stage == 2 then
        result.crafting_categories[2] = 'crafting-with-fluid'
        result.fluid_boxes = fluid_boxes(cargo)
    end
    if not main then
        result.localised_name = {'RSC.variant-stage', {'entity-name.' .. variant.final}, stage}
    end
    return result
end

local entities = {remnant(2), remnant(3), remnant(4)}
for _, variant in ipairs(catalog) do
    for stage = 1, 6 do entities[#entities + 1] = machine(variant, stage) end
end
data:extend(entities)

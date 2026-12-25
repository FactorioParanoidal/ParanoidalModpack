--[[ Copyright (c) 2017 David-John Miller AKA Anoyomouse
 * Rewritten by Optera 2019, extended by dgw 2021, ported to 2.0 by anoyomouse 2024.
 * Part of the Warehousing mod. See License.txt for license information.
--]]
local catalogue = require('prototypes.catalogue')
local sounds = require('__base__/prototypes/entity/sounds')
local hit_effects = require('__base__.prototypes.entity.hit-effects')
local icons = '__Warehousing__/graphics/icons/'
local graphics = '__Warehousing__/graphics/entity/'
local large_icons = settings.startup['Warehousing-icon-scaling'].value

-- All sprite and wire offsets are relative to the center of the original building.
-- Connector coordinates use original 32 px tile units even for the 0.5-scale sprites.
local geometry = {
    warehouse = {
        half = 3, collision = 2.7, health = 450, width = 520, height = 480,
        shadow_x = 1, door_size = 44, door_x = 1, door_y = -44/32, landing = {1, -1},
        badge = large_icons and {scale = 3.5, scale_for_many = 4, shift = {0, -0.9}}
            or {scale = 1, scale_for_many = 2, shift = {0, -1.1}},
        connector = {58, 6}, connector_shadow = {135, 79},
        points = {shadow = {red = {144/32, 79/32}, green = {126/32, 79/32}},
            wire = {red = {67/32, 6/32}, green = {49/32, 6/32}}}
    },
    storehouse = {
        half = 1.5, collision = 1.2, health = 250, width = 256, height = 256,
        shadow_x = 0, door_size = 74, door_x = 0, door_y = 3/32, landing = {0, 3/32},
        badge = large_icons and {scale = 1.75, scale_for_many = 2, shift = {0, -0.4}}
            or {scale = 0.8, scale_for_many = 1.6, shift = {0, -0.5}},
        connector = {23, -22}, connector_shadow = {73, 22},
        points = {shadow = {red = {82/32, 22/32}, green = {64/32, 22/32}},
            wire = {red = {32/32, -22/32}, green = {14/32, -22/32}}}
    }
}

local function connector(g)
    local function off() return {filename = '__core__/graphics/empty.png', size = 1} end
    local function shift(p) return {p[1] / 32, p[2] / 32} end
    return {
        points = table.deepcopy(g.points),
        sprites = {
            connector_main = {filename = graphics .. 'connector.png', width = 84, height = 136,
                scale = 0.5, shift = shift(g.connector)},
            connector_shadow = {filename = graphics .. 'connector-shadow.png', width = 68, height = 33,
                scale = 0.5, draw_as_shadow = true, shift = shift(g.connector_shadow)},
            led_blue = off(), led_green = off(), led_red = off(),
            led_light = {type = 'basic', intensity = 0, size = 0}
        }
    }
end

local function art(family, g, mode, logistic)
    local folder = graphics .. family .. '/' .. family .. '-'
    local body = {filename = folder .. mode .. '.png', width = g.width, height = g.height, scale = 0.5}
    local shadow = {filename = folder .. (logistic and 'shadow.png' or 'basic-shadow.png'),
        width = g.width, height = g.height, scale = 0.5, draw_as_shadow = true}
    if g.shadow_x ~= 0 or logistic then shadow.shift = {g.shadow_x, 0} end
    if not logistic then return {layers = {body, shadow}} end
    -- Door animation includes its own complete body and shadow. Do not copy the
    -- basic warehouse picture under it as a second building or a second shadow.
    body.repeat_count, shadow.repeat_count = 7, 7
    local door = {filename = folder .. 'chest-anim.png', width = g.door_size, height = g.door_size,
        frame_count = 7, shift = {g.door_x, g.door_y}, scale = 0.5}
    return {layers = {body, door, shadow}}
end

local function box(half) return {{-half, -half}, {half, half}} end
local function building(family, variant)
    local g, mode = geometry[family.name], variant.name
    local linked, logistic = mode == 'linked', variant.entity_order ~= nil
    local sprite = family.name .. '-' .. mode
    local name = linked and ('linked-' .. family.name) or sprite
    local entity = {
        type = linked and 'linked-container' or (logistic and 'logistic-container' or 'container'),
        name = name, icon = icons .. sprite .. '.png', icon_size = 64,
        flags = {'placeable-neutral', 'placeable-player', 'player-creation'},
        minable = {mining_time = 2, result = name}, max_health = g.health,
        corpse = 'big-remnants', dying_explosion = 'medium-explosion', impact_category = 'metal',
        open_sound = {filename = '__base__/sound/machine-open.ogg', volume = 0.85},
        close_sound = {filename = '__base__/sound/machine-close.ogg', volume = 0.75},
        resistances = {{type = 'fire', percent = 90}},
        collision_box = box(g.collision), selection_box = box(g.half),
        fast_replaceable_group = 'container',
        circuit_wire_max_distance = default_circuit_wire_max_distance,
        inventory_size = variant.storage and family.storage or family.slots,
        icon_draw_specification = table.deepcopy(g.badge)
    }
    if family.name == 'warehouse' then
        entity.resistances[2] = {type = 'impact', percent = 60}
        entity.damaged_trigger_effect = hit_effects.entity()
    end
    if linked then
        entity.gui_mode = 'admins'
        entity.circuit_connector = connector(g) -- LinkedContainerPrototype uses a single definition.
    else
        entity.circuit_connector = {connector(g)} -- one entry for the single direction in 2.1
    end
    if logistic then
        entity.logistic_mode = mode
        entity.robot_door = {
            animation = art(family.name, g, mode, true), animation_sound = sounds.logistics_chest_open,
            location_offset = table.deepcopy(g.landing), opened_duration = 7
        }
        entity.max_logistic_slots = variant.request_slots
        entity.trash_inventory_size = variant.trash
    else
        entity.picture = art(family.name, g, mode, false)
    end
    return entity
end

local entities = {}
for _, family in ipairs(catalogue.families) do entities[#entities + 1] = building(family, catalogue.modes[1]) end
-- Retain the original registration order independently of recipe and item order.
for i = #catalogue.families, 1, -1 do
    for _, mode in ipairs(catalogue.logistic_entities) do
        entities[#entities + 1] = building(catalogue.families[i], mode)
    end
end
local linked = {name = 'linked'}
for _, family in ipairs(catalogue.families) do entities[#entities + 1] = building(family, linked) end
data:extend(entities)

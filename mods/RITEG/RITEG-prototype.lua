local model = require('RITEG-model')
local function icon(name) return {icon = '__RITEG__/graphics/icons/' .. name .. '.png', icon_size = 32} end
local function item(name, count) return {type = 'item', name = name, amount = count} end
local function generator_item(name, place_result)
    return {type = 'item', name = name, icons = {icon(name)}, stack_size = 50,
        place_result = place_result, subgroup = 'energy', order = 'e[electric-energy-interface]-b[electric-energy-interface]'}
end

local function entity(name, spec)
    return {
        type = 'electric-energy-interface', name = name, gui_mode = 'none', allow_copy_paste = false,
        icon = icon(name).icon, icon_size = 32, corpse = 'medium-remnants', impact_category = 'metal-large',
        flags = {'placeable-neutral', 'player-creation', 'not-repairable'}, max_health = spec.health,
        minable = {mining_time = 5, results = {item(model.casing, spec.shells), item(spec.spent, spec.cells)}},
        -- No high-output start-up pulse until the script has serviced a new interface.
        energy_production = spec.health .. 'kW', energy_usage = '0kW',
        energy_source = {type = 'electric', buffer_capacity = spec.buffer .. 'kJ', input_flow_limit = '0kW',
            output_flow_limit = spec.output .. 'kW', usage_priority = 'primary-output', render_no_power_icon = false},
        collision_box = {{-1.27, -1.27}, {1.27, 1.27}}, selection_box = {{-1.5, -1.5}, {1.5, 1.5}},
        -- Original RITEG art by Sigma1.
        picture = {filename = '__RITEG__/graphics/entities/hr-' .. name .. '.png', width = 333, height = 307,
            priority = 'extra-high', shift = {1, -10/32}, scale = 0.5}
    }
end

local function unlock(tech, recipe)
    local effects = {}
    for i, effect in ipairs(tech.effects or {}) do
        if effect.type == 'unlock-recipe' and effect.recipe == recipe then return end
        effects[i] = effect
    end
    effects[#effects + 1] = {type = 'unlock-recipe', recipe = recipe}
    tech.effects = effects
end

local function register(name)
    local spec = model.units[name]
    local tech = data.raw.technology[spec.technology]
    -- Optional fuel mods have used several incompatible item/technology sets. Do not
    -- emit half a recipe pair or modify anyone else's ingredients on a partial match.
    if name ~= 'RITEG-1' and not (tech and data.raw.item[spec.fuel] and data.raw.item[spec.spent]) then
        log('RITEG: skipping incompatible optional fuel set for ' .. name)
        return
    end
    local ingredients
    if name == 'RITEG-1' then
        ingredients = {item('iron-plate', 20), item('electronic-circuit', 10)}
    else
        ingredients = {item('steel-plate', 25), item('advanced-circuit', 15), item('RITEG-1', 10)}
    end
    ingredients[#ingredients + 1] = item(spec.fuel, spec.cells)
    local badge = icon('recycling')
    badge.shift, badge.scale = {-8, 8}, 0.5
    local prototypes = {generator_item(name, name)}
    if name == 'RITEG-1' then prototypes[#prototypes + 1] = generator_item(model.casing) end
    prototypes[#prototypes + 1] = entity(name, spec)
    prototypes[#prototypes + 1] = {
        type = 'recipe', name = name, icons = {icon(name)}, enabled = false, energy_required = 5,
        ingredients = ingredients, results = {item(name, 1)}
    }
    prototypes[#prototypes + 1] = {
        type = 'recipe', name = model.recharge(name), icons = {icon(name), badge}, enabled = false, energy_required = 30,
        localised_name = {'recipe-name.RITEG-recycling-recipe', {'entity-name.' .. name}},
        ingredients = {item(model.casing, spec.shells), item(spec.fuel, spec.cells)}, results = {item(name, 1)}
    }
    data:extend(prototypes)
    if tech then
        unlock(tech, name)
        unlock(tech, model.recharge(name))
    else
        log('RITEG: missing technology ' .. spec.technology .. '; leaving recipes disabled')
    end
end

register('RITEG-1')
return {register = register}

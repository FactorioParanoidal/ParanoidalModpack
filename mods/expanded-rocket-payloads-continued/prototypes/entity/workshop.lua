-- Each station owns its mutable prototype tables. In particular do not share
-- allowed effects, fluid connections or energy sources with the refit machine.
local graphic = '__expanded-rocket-payloads-continued__/graphic/'
return function(spec)
    local name, radius = spec.name, spec.radius
    local function box() return {{-3.4, -radius}, {3.4, radius}} end
    return {
        type = 'assembling-machine', name = name, icon = graphic .. spec.icon .. '.png', icon_size = 32,
        flags = {'player-creation', 'placeable-neutral', 'not-rotatable'},
        minable = {mining_time = spec.mine, result = name}, placeable_by = {item = name, count = 1},
        max_health = 500, corpse = 'big-remnants', dying_explosion = 'medium-explosion',
        collision_box = box(), selection_box = box(), drawing_box = box(),
        graphics_set = {animation = {layers = {{
            filename = graphic .. spec.image .. '.png', priority = 'extra-high',
            width = spec.width, height = spec.height, shift = {0, spec.shift}, frame_count = 1,
        }}}},
        open_sound = {filename = '__base__/sound/machine-open.ogg', volume = 0.85},
        close_sound = {filename = '__base__/sound/machine-close.ogg', volume = 0.75},
        working_sound = {
            sound = {{filename = '__base__/sound/assembling-machine-t2-1.ogg', volume = 0.8},
                     {filename = '__base__/sound/assembling-machine-t2-2.ogg', volume = 0.8}},
            idle_sound = {filename = '__base__/sound/idle1.ogg', volume = 0.6}, apparent_volume = 1.5,
        },
        module_slots = spec.slots, crafting_categories = spec.categories, allowed_effects = spec.effects,
        ingredient_count = spec.ingredients, crafting_speed = spec.speed, order = 'd-a-a', energy_usage = spec.power,
        energy_source = {type = 'electric', usage_priority = 'secondary-input', drain = spec.drain},
    }
end

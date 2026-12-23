-- Each call owns its recipe, energy source and visuals. The active defence
-- shell is passive; scripts consume the energy in discrete charges.
return function(suffix, order, radius, energy)
    local name = 'equipment-bot-chip-' .. suffix
    local icon = '__nanobots-refined-reforged__/graphics/icons/' .. name .. '.png'
    data:extend{
        {
            type='recipe', name=name, enabled=false, energy_required=10,
            ingredients={{type='item', name='processing-unit', amount=1}, {type='item', name='battery', amount=1}},
            results={{type='item', name=name, amount=1}},
        },
        {
            type='item', name=name, icon=icon, icon_size=64, place_as_equipment_result=name,
            subgroup='equipment', order='e[robotics]-'..order..'[personal-roboport-equipment]', stack_size=20,
        },
        {
            type='active-defense-equipment', name=name, take_result=name, automatic=false, categories={'armor'},
            sprite={filename=icon, width=64, height=64, priority='medium', scale=0.5},
            shape={width=1, height=1, type='full'},
            energy_source={type='electric', usage_priority=energy and energy.priority or 'secondary-input',
                buffer_capacity=energy and energy.buffer or '1kJ', input_flow_limit=energy and energy.input or '750W',
                drain=energy and energy.drain or '50W'},
            attack_parameters={type='projectile', ammo_category='nano-ammo', damage_modifier=0,
                cooldown=1, projectile_center={0,0}, projectile_creation_distance=0.6, range=0,
                ammo_type={energy_consumption='500W', action={{type='area', radius=radius, force='enemy'}}}},
        },
    }
    local research = data.raw.technology['personal-roboport-equipment']
    research.effects = research.effects or {}
    research.effects[#research.effects+1] = {type='unlock-recipe', recipe=name}
end

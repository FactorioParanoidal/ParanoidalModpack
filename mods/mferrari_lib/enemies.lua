-- Both lone units and groups expose LuaCommandable. LuaEntity.commandable
-- is optional, including for valid entities passed by another mod.
local command, distraction = defines.command, defines.distraction
local function commandable(unit)
    if not (unit and unit.valid) then return end
    if unit.object_name == 'LuaEntity' then return unit.commandable end
    return unit
end

local function nearest_enemy(unit, radius)
    return unit.surface.find_nearest_enemy{position = unit.position, max_distance = radius, force = unit.force}
end

function unit_flee_from_enemy(unit, radius)
    local actor = commandable(unit)
    if not actor then return end
    local enemy = nearest_enemy(unit, radius or 10)
    if enemy then actor.set_command{type = command.flee, distraction = distraction.none, from = enemy} end
end

function unit_attack_target(unit, target, mode)
    local actor = commandable(unit)
    if actor and target and target.valid and target.surface == unit.surface then
        actor.set_command{type = command.attack, distraction = mode or distraction.by_enemy, target = target}
    end
end

local function sequence(commands)
    return {type = command.compound, structure_type = defines.compound_command.return_last, commands = commands}
end
function command_add_stay(first)
    return sequence{first, {type = command.stop, distraction = distraction.none}}
end

local function go_to(unit, destination, mode, stay, follow)
    local actor = commandable(unit)
    if not actor or not destination then return end
    local order = {type = command.go_to_location, distraction = mode,
        pathfind_flags = {cache = not follow, low_priority = follow, allow_destroy_friendly_entities = false}}
    if type(destination) == 'table' and not destination.object_name then
        order.destination = destination
    elseif destination.valid and destination.surface == unit.surface then
        order.destination_entity = destination
    else return end
    if follow then order.radius = 2 end
    actor.set_command(stay and command_add_stay(order) or order)
end
function unit_go_to_loc(unit, destination, mode, stay)
    go_to(unit, destination, mode or distraction.by_enemy, stay, false)
end
function unit_go_to_entity(unit, destination, stay)
    go_to(unit, destination, distraction.none, stay, true)
end
function unit_follows_player(unit, stay, radius)
    if not (unit and unit.valid) then return end
    local player = unit.surface.find_entities_filtered{type = 'character', force = unit.force,
        position = unit.position, radius = radius or 30, limit = 1}[1]
    if player then unit_go_to_entity(unit, player, stay) end
end
function unit_follows_nearest_character(unit, stay)
    if not (unit and unit.valid) then return end
    local surface = unit.surface
    local list = surface.find_entities_filtered{type = 'character', force = unit.force}
    if #list > 0 then unit_go_to_entity(unit, surface.get_closest(unit.position, list), stay) end
end

local function attack_area(position, radius, mode)
    return {type = command.attack_area, destination = position, radius = radius or 20, distraction = mode or distraction.by_enemy}
end
function unit_attack_area(unit, position, radius, mode)
    local actor = commandable(unit)
    if actor then actor.set_command(attack_area(position, radius, mode)) end
end
function unit_atack_nearest_then_target(unit, target, radius)
    local actor = commandable(unit)
    if not (actor and target and target.valid and target.surface == unit.surface) then return end
    local enemy = nearest_enemy(unit, radius or 300)
    local final = {type = command.attack, target = target, distraction = distraction.by_enemy}
    actor.set_command(enemy and sequence{attack_area(enemy.position, 20), final} or final)
end
function get_nearby_enemies(unit, radius)
    if not (unit and unit.valid) then return {} end
    local enemy = nearest_enemy(unit, radius)
    if not enemy then return {} end
    return unit.surface.find_entities_filtered{position = unit.position, radius = radius, type = 'unit', force = enemy.force}
end
function group_set_command(group, first, second, third)
    if not (group and group.valid and first) then return end
    second = second or first
    group.set_command(sequence{
        attack_area(first, 50, distraction.by_anything), attack_area(second, 30), attack_area(third or second, 30),
        {type = command.wander, distraction = distraction.by_enemy, radius = 30},
    })
end
function unit_wander(unit)
    local actor = commandable(unit)
    if actor then actor.set_command{type = command.wander} end
end

function get_evo_here(surface, force)
    force = force or game.forces.enemy
    if surface and surface.valid then return force.get_evolution_factor(surface) end
    return force.get_evolution_factor()
end
function raise_evo_here(surface, force, raise)
    force = force or game.forces.enemy
    local evo = math.max(0, math.min(1, get_evo_here(surface, force) + raise))
    if surface and surface.valid then force.set_evolution_factor(evo, surface) else force.set_evolution_factor(evo) end
end
function get_evolut_1_to_10(evolution)
    return math.min(10, math.max(math.floor((evolution + 0.02) * 10), 1))
end
local function level(evo) return math.min(10, math.max(math.ceil(evo * 10), 1)) end
function get_evo_progress_10(force) return level(get_evo_here(nil, force)) end

-- Only immutable prototype data is cached. Reloading control rebuilds both
-- indexes; temperature, aux and force evolution are always read at the call.
local worm_levels, worm_list
local function worm_evolutions()
    if not worm_levels then
        -- 2.1 removed build_base_evolution_requirement; the data-stage shim
        -- records the old values. An unspecified requirement was zero.
        local registry = prototypes.mod_data['mferrari-worm-evolution']
        worm_levels = registry and registry.data or {}
    end
    return worm_levels
end
local function eligible_strong(required, evo, extra)
    return extra and required >= evo and required <= evo + extra
end
function What_worms_are_for_evolution(evolution, extra_evo, names)
    local levels, normal, strong = worm_evolutions(), {}, {}
    for _, name in pairs(names) do
        local proto = prototypes.entity[name]
        if proto and proto.type == 'turret' then
            local required = levels[name] or 0
            if required <= evolution then normal[#normal + 1] = name end
            if eligible_strong(required, evolution, extra_evo) then strong[#strong + 1] = name end
        end
    end
    return normal, strong
end
local function worm_catalogue()
    if worm_list then return worm_list end
    local levels = worm_evolutions()
    worm_list = {}
    for name in pairs(prototypes.get_entity_filtered{{filter = 'type', type = 'turret'}}) do
        if name:find('worm', 1, true) and not (name:find('kr-', 1, true) or name:find('RTPrimer', 1, true)
            or name:find('creative', 1, true) or name:find('boss', 1, true)) then
            worm_list[#worm_list + 1] = {name = name, required = levels[name] or 0, mother = name:find('mother', 1, true),
                cold = name:find('cold', 1, true), explosive = name:find('explosive', 1, true), toxic = name:find('toxic', 1, true)}
        end
    end
    return worm_list
end
function get_worms_for_evolution(evolution, extra_evo, surface, position)
    local temp, aux
    if surface and position then
        local props = surface.calculate_tile_properties({'temperature', 'aux'}, {position})
        temp, aux = props.temperature and props.temperature[1], props.aux and props.aux[1]
    end
    local evo = evolution or get_evo_here(surface)
    local normal, strong = {}, {}
    for _, worm in ipairs(worm_catalogue()) do
        if (not worm.cold or temp and temp <= 10) and (not worm.explosive or temp and temp >= 40)
            and (not worm.toxic or aux and aux >= 0.6) then
            if not worm.mother and worm.required <= evo then normal[#normal + 1] = worm.name end
            if eligible_strong(worm.required, evo, extra_evo) then strong[#strong + 1] = worm.name end
        end
    end
    return normal, strong
end

local function underground(surface, origin, number, near, far, force, forbidden, choices)
    far = far or near + 5
    if far < near then return end
    origin = to_table(origin)
    local filter = forbidden and {radius = 3, name = forbidden, limit = 1}
    for _ = 1, number do
        local name = choices and choices[math.random(#choices)] or 'wdm-hole-spawner'
        for attempt = 1, 10 do
            local x = origin.x + math.random(near, far) * RandomNegPos()
            local y = origin.y + math.random(near, far) * RandomNegPos()
            local pos = surface.find_non_colliding_position(name, {x, y}, 6, 2)
            if pos then
                if filter then filter.position = pos end
                if not filter or surface.count_tiles_filtered(filter) == 0 then
                    create_remnants_particles(surface, math.random(20, 40), pos)
                    if surface.create_entity{name = name, force = force, position = pos} then break end
                end
            end
        end
    end
end
function CallWormAttack(surface, position, count, near, far, force, forbidden)
    local choices = get_worms_for_evolution(get_evo_here(surface, force), nil, surface, position)
    if #choices > 0 then underground(surface, position, count, near, far, force, forbidden, choices) end
end
function Call_Underground_Attack(surface, position, count, near, far, force, forbidden)
    if prototypes.entity['wdm-hole-spawner'] then underground(surface, position, count, near, far, force, forbidden) end
end
function create_tatoo_for_unit(unit, color)
    if unit and unit.valid then
        return rendering.draw_circle{color = color or colors.red, radius = 0.18, filled = true, target = unit, surface = unit.surface}
    end
end

local all_spawners, spawn_lists = nil, {}
local function spawner_names(input)
    if type(input) == 'string' then return {input} end
    if input then return input end
    if not all_spawners then
        all_spawners = {}
        for name in pairs(prototypes.get_entity_filtered{{filter = 'type', type = 'unit-spawner'}}) do
            all_spawners[#all_spawners + 1] = name
        end
    end
    return all_spawners
end
local function spawn_list(name)
    if spawn_lists[name] then return spawn_lists[name] end
    local proto = prototypes.entity[name]
    if not proto or proto.type ~= 'unit-spawner' then return {} end
    local entries = {}
    for _, result in ipairs(proto.result_units or {}) do
        local unit = prototypes.entity[result.unit]
        local points = result.spawn_points
        if unit and unit.type == 'unit' and points and #points > 0 then
            local last = points[#points]
            entries[#entries + 1] = {name = result.unit, first = points[1].evolution_factor,
                last = last.weight > 0 and 2 or last.evolution_factor}
        end
    end
    spawn_lists[name] = entries
    return entries
end
local function add_unique(list, seen, name)
    if not seen[name] then list[#list + 1], seen[name] = name, true end
end
local function excluded(name, patterns)
    for _, part in ipairs(patterns) do if name:find(part, 1, true) then return true end end
    return false
end
function get_units_for_evolution(evolution, extra_evo, spawners, exclude_part_names)
    local patterns = {'mother', 'boss', 'protomolecule', 'human'}
    if type(exclude_part_names) == 'string' then patterns[#patterns + 1] = exclude_part_names
    elseif type(exclude_part_names) == 'table' then concat_lists(patterns, exclude_part_names) end
    local evo = evolution or game.forces.enemy.get_evolution_factor()
    local higher = extra_evo and evo + extra_evo
    local normal, strong, seen, seen_strong = {}, {}, {}, {}
    for _, nest in pairs(spawner_names(spawners)) do
        if not excluded(nest, patterns) then
            for _, entry in ipairs(spawn_list(nest)) do
                if not excluded(entry.name, patterns) then
                    if evo >= entry.first and evo < entry.last then add_unique(normal, seen, entry.name) end
                    if higher and higher >= entry.first and higher < entry.last then add_unique(strong, seen_strong, entry.name) end
                end
            end
        end
    end
    return normal, strong
end
function get_units_names_for_spawners(spawners)
    local names, seen = {}, {}
    for _, nest in pairs(spawner_names(spawners)) do
        for _, entry in ipairs(spawn_list(nest)) do add_unique(names, seen, entry.name) end
    end
    return names
end

-- Paranoidal: a managed Rampant strike replaces individual commands, even
-- when the AI sends zero units (peaceful, nocturnal, or no nest in reach).
local FRENZY_MIN, FRENZY_MAX, FRENZY_DISTANCE = 10, 300, 1500
local function frenzy_unit_count(surface, force, limit, multiplier)
    local count = math.max(FRENZY_MIN, math.floor(FRENZY_MAX * get_evo_here(surface, force)))
    if limit then count = math.min(count, limit) end
    return math.floor(count * (multiplier or 1))
end
function CallFrenzyAttack(surface, target, limit, multiplier)
    if not (surface and surface.valid and target) then return end
    local entity, position
    if type(target) == 'table' and not target.object_name then position = to_table(target)
    elseif target.valid and target.surface == surface then entity, position = target, target.position
    else return end
    local query = {type = 'unit-spawner', limit = 1, position = position, radius = FRENZY_DISTANCE}
    local spawn = surface.find_entities_filtered(query)[1]
    if not spawn then return end
    local force, count = spawn.force
    local rampant = remote.interfaces.rampantFixed
    if rampant and rampant.strikePosition_ExtCtrl then
        -- Another force's spawner must not mask a nearby enemy nest. Preserve
        -- the original selection if Rampant declines control with nil.
        local enemy = game.forces.enemy
        query.force = enemy
        if force == enemy or surface.count_entities_filtered(query) > 0 then
            local requested = frenzy_unit_count(surface, enemy, limit, multiplier)
            if requested <= 0 then return end
            local sent = remote.call('rampantFixed', 'strikePosition_ExtCtrl', {
                surfaceIndex = surface.index, position = position, units = requested, searchRadius = FRENZY_DISTANCE})
            if sent ~= nil then return end
            if force == enemy then count = requested end
        end
    end
    count = count or frenzy_unit_count(surface, force, limit, multiplier)
    if count <= 0 then return end
    local order = entity and {type = command.attack, target = entity, distraction = distraction.by_anything}
        or {type = command.attack_area, destination = position, radius = 80}
    surface.set_multi_command{command = order, unit_count = count, force = force, unit_search_distance = FRENZY_DISTANCE}
end

local function choose(list)
    if #list > 0 then return list[math.random(#list)] end
end
local function candidate(list, name)
    if prototypes.entity[name] then list[#list + 1] = name end
end
function get_random_big_nest(surface, position)
    local nests = {}
    candidate(nests, 'maf-big-spawner')
    candidate(nests, 'maf_infected_ship')
    if surface and prototypes.entity.tb_infected_ship and (GetLocalAux(surface, position or {0, 0}) or 0) > 0.65 then
        nests[#nests + 1] = 'tb_infected_ship'
    end
    return choose(nests)
end
function get_random_boss_nest(surface, position)
    local nests = {}
    candidate(nests, 'maf-big-boss-spawner')
    candidate(nests, 'maf_infected_ship')
    if script.active_mods.ZombieHordeFaction then candidate(nests, 'boss-zombie-spawner') end
    candidate(nests, 'tb_infected_ship_boss')
    return choose(nests)
end

local factions = {
    {'Cold_biters', 'cb-cold-spawner', 'frost', true},
    {'Explosive_biters', 'explosive-biter-spawner', 'explosive', true},
    {'Toxic_biters', 'toxic-biter-spawner', 'toxic', true},
    {'Arachnids_enemy', 'arachnid-spawner-unitspawner', 'arachnid', false},
}
function get_random_lesser_boss(evolution, surface, no_spitter)
    local n, list, mods = level(evolution or get_evo_here(surface)), {}, script.active_mods
    candidate(list, 'maf-boss-biter-' .. n)
    if not no_spitter then candidate(list, 'maf-boss-acid-spitter-' .. n) end
    if mods.ArmouredBiters then candidate(list, 'maf-boss-armoured-biter-' .. n) end
    for _, faction in ipairs(factions) do
        local group, nest, suffix, has_spitter = table.unpack(faction)
        if mods[group] and (not surface or prototypes.entity[nest] and surface.count_entities_filtered{name = nest, limit = 1} > 0) then
            candidate(list, 'maf-boss-' .. suffix .. '-biter-' .. n)
            if has_spitter and not no_spitter then candidate(list, 'maf-boss-' .. suffix .. '-spitter-' .. n) end
        end
    end
    if not no_spitter then
        candidate(list, 'cyborg_strafer-boss-' .. n)
        if mods.Electric_flying_enemies then candidate(list, 'walking-electric-unit-boss-' .. n) end
    end
    return choose(list)
end
local function spawn_boss(surface, position, force, name)
    local proto = name and prototypes.entity[name]
    if not proto or proto.type ~= 'unit' then return end
    local pos = surface.find_non_colliding_position(name, position, 20, 2)
    if not pos then return end
    local boss = surface.create_entity{name = name, position = pos, force = force}
    if boss and boss.valid then
        boss.ai_settings.allow_destroy_when_commands_fail = false
        return boss
    end
end
function Spawn_One_Boss_here(surface, position, force, choices, evolution)
    local name = choices
    if type(choices) ~= 'string' then
        local prefix = choose(choices)
        if not prefix then return end
        name = prefix .. '-' .. level(evolution or get_evo_here(surface, force))
    end
    return spawn_boss(surface, position, force, name)
end
function BOSS_spawn_here(surface, position, evolution, force, ignore_surface_check, no_spitter)
    local check = surface
    if ignore_surface_check then check = nil end
    local name = get_random_lesser_boss(evolution or get_evo_here(surface, force), check, no_spitter)
    return spawn_boss(surface, position, force, name)
end

-- These names are public: callers may replace the soldier selectors.
function get_human_soldier_list(base_name, evolution, add_explosive)
    local evo = evolution or game.forces.enemy.get_evolution_factor()
    local list = {'machine_gunner', 'laser', 'electric'}
    if evo > 0.2 then list[#list + 1] = 'sniper' else concat_lists(list, {'melee', 'pistol_gunner'}) end
    if evo > 0.35 then concat_lists(list, {'grenade', 'flamethrower'}) end
    if evo > 0.60 then list[#list + 1] = 'rocket' end
    if add_explosive and evo > 0.75 then concat_lists(list, {'erocket', 'cluster_grenade'}) end
    local n = level(evo)
    for i, name in ipairs(list) do list[i] = base_name .. '_' .. name .. '_' .. n end
    return list
end
function get_random_human_soldier(base_name, evolution, add_explosive)
    return choose(get_human_soldier_list(base_name, evolution, add_explosive))
end
function create_soldiers_group(base_name, evolution, surface, spawn, pcount, attack1, attack2, attack3)
    local evo = evolution or get_evo_here(surface)
    local roll = math.random(math.max(1, math.ceil(pcount / 2)))
    local count = math.min(10, math.max(2, math.ceil(evo * 10 + roll)))
    local group, last
    for _ = 1, count do
        local name = get_random_human_soldier(base_name, evo)
        local pos = name and prototypes.entity[name] and surface.find_non_colliding_position(name, spawn, 100, 1)
        if pos then
            local entity = surface.create_entity{name = name, position = pos, force = game.forces.enemy}
            if entity and entity.valid then
                group = group or surface.create_unit_group{position = pos, force = game.forces.enemy}
                group.add_member(entity)
                storage.other_enemies = storage.other_enemies or {}
                table.insert(storage.other_enemies, entity)
                last = entity
            end
        end
    end
    if group then group_set_command(group, attack1, attack2, attack3) end
    return group, last
end
function get_random_boss_human_soldier(evolution, add_explosive)
    local evo = evolution or game.forces.enemy.get_evolution_factor()
    local list = {'machine_gunner', 'laser', 'electric'}
    if evo > 0.94 then concat_lists(list, {'sniper', 'flamethrower'}) end
    if evo > 0.96 then concat_lists(list, {'rocket', 'grenade'}) end
    if add_explosive and evo > 0.98 then concat_lists(list, {'erocket', 'cluster_grenade', 'cannon_explosive'}) end
    return 'wdm_pirate_boss_' .. choose(list) .. '_' .. get_evolut_1_to_10(evo)
end
function RemoveAliensInArea(surface, area)
    for _, entity in pairs(surface.find_entities_filtered{area = area, type = {'unit-spawner', 'unit', 'turret'}}) do
        if entity.valid and entity.force.name:sub(1, 5) == 'enemy' then entity.destroy() end
    end
end

local turret_names = {'_gun-turret', '_laser-turret', '_tesla-turret', '_rocket-turret'}
function mf_create_special_defense_things_on_area(prefix, surface, area, quantity, force, extras, only_this, extra_evo)
    force = force or game.forces.enemy
    local evo = get_evo_here(surface, force) + (extra_evo or 0)
    local things, entities = {}, {}
    if not only_this then
        candidate(things, 'land-mine')
        for i, suffix in ipairs(turret_names) do
            if i / (#turret_names + 1) <= evo then candidate(things, prefix .. suffix) end
        end
    end
    local additional = only_this or extras
    if additional then for _, name in pairs(additional) do candidate(things, name) end end
    if #things == 0 then return entities end
    local bullet
    if evo > 0.3 then bullet = prototypes.item['armor-piercing-rifle-magazine'] and 'armor-piercing-rifle-magazine' or 'piercing-rounds-magazine'
    else bullet = prototypes.item['rifle-magazine'] and 'rifle-magazine' or 'firearm-magazine' end
    for _ = 1, quantity do
        local name, pos = choose(things)
        for attempt = 1, 10 do
            pos = surface.find_non_colliding_position(name, get_randon_pos_in_area(area), 3, 3)
            if pos then break end
        end
        if pos then
            local entity = surface.create_entity{name = name, position = pos, force = force, spawn_decorations = true}
            if entity and entity.valid then
                entities[#entities + 1] = entity
                if name:find('gun-turret', 1, true) and prototypes.item[bullet] then entity.insert{name = bullet} end
            end
        end
    end
    return entities
end

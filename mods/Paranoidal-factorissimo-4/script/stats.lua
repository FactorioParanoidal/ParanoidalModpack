-- Paranoidal: state of every factory, sampled once per second from the pollution loop (script/pollution.lua).
--   power_ratio      power satisfaction of the network the factory is wired to, from its power sensor
--                    (factory-power-input-*: charges at 1 kW, the buffer is read and emptied here);
--   active           a machine inside works or a generator produces (checked once a minute, see scan_factory);
--   power_use/power_gen/power_use_max  estimated consumption, production and full-load demand, J per tick (same scan);
--   pollution_rate   pollution released outside during the last second;
--   uptime_since     start of the current streak of work without power shortage;
--   clean_since      start of the current streak of work without releasing pollution;
--   launched         the factory has worked with power and at least one connection.
-- Longest streaks per force are kept for MxlChievements (remote get_force_records). The first factory that
-- works inside another factory and the first factory clean for an hour research hidden "scripted"
-- technologies, which Milestones shows. PM RPG System gives experience for launching more factories of a
-- tier than the force ever had at the same time (rebuilding the same factories gives nothing).
-- Factories in Blueprint Sandboxes take no part in records, milestones and experience.

local SENSOR_ENERGY_PER_TICK = 1000 / 60 -- J, the input flow limit of the power sensor (1 kW)
local SENSOR_BUFFER = 10000 -- J, buffer_capacity of factory-power-input-* (prototypes/component.lua)
local ACTIVITY_INTERVAL = 3600
local HOUR = 216000
local CLEAN_MILESTONE_TICKS = HOUR
local POWER_OK = 0.99
local CLEAN_EPSILON = 0.01 -- released pollution per second treated as none
local LAUNCH_POWER = 0.5
local LAUNCH_XP_SHARE = {0.10, 0.20, 0.35, 0.50} -- share of the current level bar of PM RPG System, by tier

local MILESTONE_NESTED = "factory-milestone-nested"
local MILESTONE_CLEAN = "factory-milestone-clean"

local WORKING = {
    [defines.entity_status.working] = true,
    [defines.entity_status.low_power] = true,
}
-- Only non-working MACHINE_TYPES enter these groups. Unknown/modded statuses stay explicit;
-- low_power still counts as working, exactly as in the gameplay statistics above.
local WAITING = {}
for group, statuses in pairs {
    inputs = {"no_ingredients", "item_ingredient_shortage", "fluid_ingredient_shortage", "missing_science_packs", "missing_required_fluid"},
    output = {"full_output", "full_burnt_result_output", "waiting_for_space_in_destination"},
    energy = {"no_power", "no_fuel", "no_input_fluid"},
    disabled = {"disabled", "disabled_by_control_behavior", "disabled_by_script", "marked_for_deconstruction"},
    task = {"no_recipe", "no_research_in_progress", "recipe_is_parameter", "recipe_not_researched"},
    resources = {"no_minable_resources"},
    temperature = {"low_temperature", "input_fluid_too_cold", "input_fluid_too_hot", "frozen"},
} do
    for _, status in ipairs(statuses) do WAITING[defines.entity_status[status]] = group end
end
local MIN_CONSUMPTION = 0.2 -- modules cannot lower the consumption below 20 %

local function interior_area(factory)
    local D = factory.layout.inside_size / 2 + 1
    return {{factory.inside_x - D, factory.inside_y - D}, {factory.inside_x + D, factory.inside_y + D}}
end
factorissimo.factory_interior_area = interior_area

-- INTERIOR SCAN: activity, machines, nested factories, electric power --
-- The engine has no power statistics per entity (only per network, and the interior shares the network of the
-- outside), so the power is estimated: working consumers at their full usage (modules and beacons included)
-- plus drain, idle ones at their drain; steam engines and turbines exactly (last tick), burner generators at full
-- power while working, solar panels by the solar power of the floor, electric energy interfaces by their settings.
-- Factory floors have the surface property "solar-power" = 0: solar panels there (also the hidden panels of
-- Bio Industries buildings) give nothing and are not counted as generators at all.
-- Factories built inside add their last values. One pass once a minute per factory (sample_factory).
-- The dispatcher reads this snapshot; preview_factory remains a separate, explicitly requested snapshot.

local MACHINE_TYPES = {["assembling-machine"] = true, furnace = true, ["mining-drill"] = true, lab = true}
local BONUS_TYPES = {["assembling-machine"] = true, furnace = true, ["mining-drill"] = true, lab = true, ["rocket-silo"] = true}
local SCAN_TYPES = {
    "assembling-machine", "furnace", "mining-drill", "lab", "rocket-silo", "inserter", "beacon", "lamp", "radar",
    "roboport", "pump", "offshore-pump", "electric-turret", "boiler", "loader", "loader-1x1", "arithmetic-combinator",
    "decider-combinator", "selector-combinator", "programmable-speaker", "generator", "burner-generator", "solar-panel",
    "electric-energy-interface", BUILDING_TYPE,
}

--- Share of the full output of solar panels on the surface, or false when the surface gives no solar power
--- (factory floors: surface property "solar-power" = 0).
local function solar_share(surface)
    local power = surface.get_property("solar-power") / 100 * surface.solar_power_multiplier
    if power <= 0 then return false end
    return power * math.max(0, 1 - surface.darkness / 0.85)
end

local kinds = {} -- entity name and quality name -> cached prototype estimates
local function kind_of(name, quality)
    local by_quality = kinds[name]
    if not by_quality then by_quality = {}; kinds[name] = by_quality end
    local info = by_quality[quality.name]
    if info ~= nil then return info end
    info = false
    local prototype = prototypes.entity[name]
    if has_layout(name) then
        info = {kind = "factory"}
    elseif prototype and not name:find("^factory%-power%-input%-") then
        local t = prototype.type
        local source = prototype.electric_energy_source_prototype
        if t == "generator" then
            info = {kind = "generator"}
        elseif t == "burner-generator" then
            info = {kind = "burner", output = prototype.get_max_power_output(quality) or 0}
        elseif t == "solar-panel" then
            info = {kind = "solar", output = prototype.get_max_energy_production(quality) or 0}
        elseif t == "electric-energy-interface" then
            info = {kind = "interface"}
        elseif source then
            -- roboports: idle usage only, the charging of robots is not estimated
            local usage = t == "roboport" and (prototype.energy_usage or 0) or prototype.get_max_energy_usage(quality)
            info = {kind = "consumer", usage = usage, drain = source.drain or 0, bonus = BONUS_TYPES[t], machine = MACHINE_TYPES[t]}
        elseif MACHINE_TYPES[t] then
            info = {kind = "machine", machine = true}
        end
    end
    by_quality[quality.name] = info
    return info
end

-- Add each descendant's own last measurement once. Never sum already aggregated totals:
-- packed factories can form cycles, and a cached total would count the same machines repeatedly.
local function nested_power(factory, child_ids, batch)
    if not child_ids[1] then return 0, 0, 0 end
    local use, gen, max_use = 0, 0, 0
    local factories, seen = storage.factories, {[factory.id] = true}
    local parent, pending, i = factory, nil, 1
    local floor, index
    local parents = batch and batch.parents
    while parent do
        local surface = parent.inside_surface
        -- This traversal only reads the world; siblings and deeper rooms often share a floor.
        if surface ~= floor then
            floor, index = surface, surface and surface.valid and surface.index
        end
        if index then
            for _, id in ipairs(i == 1 and child_ids or parent.child_factory_ids) do
                local child = factories[id]
                local hull = child and child.building
                if child and not seen[id] and child.built and child.layout and hull and hull.valid
                    and child.outside_surface == surface
                    and ((parents and parents[child] == parent)
                        or remote_api.find_surrounding_factory_by_surface_index(index, hull.position) == parent) then
                    -- Cache only the verified geometric edge. Earlier roots may have
                    -- changed the measurement and child list since the last visit.
                    if parents then parents[child] = parent end
                    seen[id] = true
                    use = use + (child.own_power_use or 0)
                    gen = gen + (child.own_power_gen or 0)
                    -- Old or not-yet-sampled children do not have a known peak demand.
                    max_use = max_use and child.own_power_use_max and max_use + child.own_power_use_max
                    local ids = child.child_factory_ids
                    if ids and ids[1] then
                        -- Allocate a queue only for deeper trees. Keep breadth-first addition order.
                        pending = pending or {}
                        if batch and not parents then parents = {}; batch.parents = parents end
                        pending[#pending + 1] = child
                    end
                end
            end
        end
        parent = pending and pending[i]
        i = i + 1
    end
    return use, gen, max_use
end

-- A scan returns values, without changing the gameplay sampling clock or records.
local function scan_factory(factory, tick, batch)
    local result = {active_tick = tick, active = false}
    local surface = factory.inside_surface
    if not (surface and surface.valid and factory.layout) then return result end
    local use, gen, max_use, generators, generators_working = 0, 0, 0, 0, 0
    local machines, machines_working, children = 0, 0, 0
    local child_ids, waiting, witness = {}, {}, nil
    local solar -- nil: not read yet; false: the floor gives no solar power; else the share of full output
    local by_entity = storage.factories_by_entity
    for _, entity in pairs(surface.find_entities_filtered {area = interior_area(factory), type = SCAN_TYPES}) do
        local info = kind_of(entity.name, entity.quality)
        if info then
            local kind = info.kind
            if kind == "consumer" or kind == "machine" then
                local status = entity.status
                local working = WORKING[status]
                if info.machine then
                    machines = machines + 1
                    if working then
                        machines_working = machines_working + 1
                        witness = witness or entity
                    else
                        local reason = WAITING[status] or "other"
                        waiting[reason] = (waiting[reason] or 0) + 1
                    end
                end
                if kind == "consumer" then
                    local multiplier = info.bonus and math.max(MIN_CONSUMPTION, 1 + entity.consumption_bonus) or 1
                    local rated = info.usage * multiplier
                    if working then
                        use = use + rated + info.drain
                    else
                        use = use + info.drain
                    end
                    max_use = max_use + rated + info.drain
                end
            elseif kind == "generator" then
                generators = generators + 1
                -- Stopped engines can retain their last positive reading.
                local produced = entity.active and entity.energy_generated_last_tick or 0
                if produced > 0 and WORKING[entity.status] then
                    gen = gen + produced
                    generators_working = generators_working + 1
                    witness = witness or entity
                end
            elseif kind == "burner" then
                generators = generators + 1
                if entity.active and entity.status == defines.entity_status.working then
                    gen = gen + info.output
                    generators_working = generators_working + 1
                    if info.output > 0 then witness = witness or entity end
                end
            elseif kind == "solar" then
                if solar == nil then solar = solar_share(surface) end
                if solar then generators = generators + 1 end
                if solar and solar > 0 then
                    gen = gen + info.output * solar
                    generators_working = generators_working + 1
                end
            elseif kind == "interface" then
                local station = factory.power_station
                local produced = station and station.helper == entity and (station.last_output or 0) or entity.power_production
                local demand = entity.power_usage
                use = use + demand
                max_use = max_use + demand
                if produced > 0 then
                    generators = generators + 1
                    generators_working = generators_working + 1
                    gen = gen + produced
                end
            else -- a factory building inside
                local child = by_entity[entity.unit_number]
                if child and child ~= factory then
                    children = children + 1
                    child_ids[#child_ids + 1] = child.id
                end
            end
        end
    end
    result.own_power_use, result.own_power_gen, result.own_power_use_max, result.child_factory_ids = use, gen, max_use, child_ids
    local nested_use, nested_gen, nested_max_use = nested_power(factory, child_ids, batch)
    result.machines, result.machines_working, result.children = machines, machines_working, children
    result.machine_waiting, result.machine_waiting_tick = waiting, tick
    result.power_use, result.power_gen = use + nested_use, gen + nested_gen
    result.power_use_max = nested_max_use and max_use + nested_max_use
    result.generators, result.generators_working = generators, generators_working
    result.active = machines_working > 0 or result.power_gen > 0
    return result, witness
end

function factorissimo.scan_factory(factory, tick, batch)
    local result, witness = scan_factory(factory, tick, batch)
    factory.activity_witness = witness
    factory.power_use, factory.power_gen = result.power_use, result.power_gen
    factory.power_use_max, factory.own_power_use_max = result.power_use_max, result.own_power_use_max
    for key, value in pairs(result) do factory[key] = value end
end

-- GUI-only snapshot. Looking at a factory must not change its record/achievement sampling.
function factorissimo.preview_factory(factory, tick, interval)
    local sample = factory.preview_stats
    if not sample or tick - sample.active_tick >= interval then
        sample = scan_factory(factory, tick)
        factory.preview_stats = sample
    end
    local view = {}
    for key, value in pairs(factory) do view[key] = value end
    for key, value in pairs(sample) do view[key] = value end
    return view
end

--- Whether the factory has a copper wire to a power network.
function factorissimo.is_factory_wired(factory)
    local pole = factory._inside_power_pole
    if not (pole and pole.valid) then return false end
    -- The connector is allocated lazily: without wires it may not exist (nil), which means "not wired".
    local connector = pole.get_wire_connector(defines.wire_connector_id.pole_copper, false)
    if not connector then return false end
    local distributor = factory._distribution_power_pole
    for _, connection in pairs(connector.connections) do
        if connection.target.owner ~= distributor then return true end
    end
    return false
end

-- The buffer size and flow limits of an electric energy interface are saved per entity: sensors of buildings
-- placed before 9.12.0 keep the empty buffer of the old prototype and never charge. Such a sensor is replaced
-- once by a new one from the current prototype (the power of the factory does not go through it).
local function renew_sensor(factory, sensor)
    factory.sensor_checked = true
    if (sensor.electric_buffer_size or 0) >= SENSOR_BUFFER then return sensor end
    local surface, name, position, force = sensor.surface, sensor.name, sensor.position, sensor.force
    sensor.destroy()
    local new = surface.create_entity {name = name, position = position, force = force}
    factory.outside_energy_receiver = new
    factory.power_ratio, factory.power_tick = nil, nil
    if not new then factorissimo.retry_infrastructure(factory); return nil end
    new.destructible = false
    new.operable = false
    new.rotatable = false
    return new
end

local function sample_power(factory, tick)
    local sensor = factory.outside_energy_receiver
    if not factory.sensor_checked and sensor and sensor.valid then sensor = renew_sensor(factory, sensor) end
    if not (sensor and sensor.valid) then
        factory.power_ratio, factory.power_tick = nil, nil
        return
    end
    local last = factory.power_tick
    local energy = sensor.energy
    sensor.energy = 0
    factory.power_tick = tick
    if not last or tick <= last then return end -- the first sample only starts the measurement
    local ratio = energy / (SENSOR_ENERGY_PER_TICK * (tick - last))
    factory.power_ratio = ratio > 1 and 1 or ratio
end

--- Forgets the measurements of a factory whose building was placed or removed.
function factorissimo.reset_factory_stats(factory)
    factory.power_ratio, factory.power_tick = nil, nil
    factory.active, factory.active_tick, factory.activity_witness = nil, nil, nil
    factory.power_use, factory.power_gen, factory.generators, factory.generators_working = nil, nil, nil, nil
    factory.machines, factory.machines_working, factory.children = nil, nil, nil
    factory.machine_waiting, factory.machine_waiting_tick = nil, nil
    factory.sensor_checked = nil
    factory.uptime_since, factory.clean_since = nil, nil
    factory.pollution_rate = nil
    factory.in_sandbox = nil
    factory.preview_stats = nil
    factory.own_power_use, factory.own_power_gen, factory.child_factory_ids = nil, nil, nil
    factory.power_use_max, factory.own_power_use_max = nil, nil
end

-- RECORDS, MILESTONES, EXPERIENCE --

local function force_records(force_index)
    local records = storage.factory_records
    local record = records[force_index]
    if not record then
        record = {clean = 0, uptime = 0}
        records[force_index] = record
    end
    return record
end

local function trigger_milestone(force, name, batch)
    local done = storage.factory_milestones[force.index]
    if done and done[name] then return end
    local technology = force.technologies[name]
    if technology and not technology.researched then
        if batch then batch.placements, batch.parents = nil, nil end
        force.script_trigger_research(name)
    end
    done = done or {}
    done[name] = true
    storage.factory_milestones[force.index] = done
end

local function same_force(a, b)
    return a and b and a.valid and b.valid and a.index == b.index
end

-- A child can move into or out of a lab with its parent without being rebuilt itself.
local function in_sandbox(factory, batch)
    local building = factory.building
    local live = building and building.valid
    local surface = live and building.surface or factory.outside_surface
    if not (surface and surface.valid) then return false end
    local position = storage.surface_factories[surface.index] and (live and building.position or {x = factory.outside_x, y = factory.outside_y})
    return factorissimo.is_inside_sandbox(surface, position, true, batch)
end

-- A silently destroyed hull can still be marked built until on_object_destroyed.
-- A second key pointing at the same legacy room must not advance the record either.
local function standing(factory, force)
    local hull = factory.building
    return factory.built and factory.layout and storage.factories[factory.id] == factory
        and same_force(factory.force, force) and hull and hull.valid and hull.force == force
end

local function launched_count(force, tier)
    local count, batch = 0, {}
    for id, other in pairs(storage.factories) do
        if id == other.id and other.launched and other.layout and (other.layout.tier or 0) == tier
            and standing(other, force) and not in_sandbox(other, batch) then
            count = count + 1
        end
    end
    return count
end

local function reward_launch(factory, batch)
    local force = factory.force
    local tier = factory.layout.tier or 0
    -- Launches in the same sampling pass see earlier awards, never future launches.
    -- RPG can raise a level-up event synchronously. A listener may have packed,
    -- restored or transferred rooms since the previous launch in this pass.
    local revision = factorissimo.factory_placement_revision()
    if batch.revision ~= revision then
        batch.revision, batch.counts = revision, {}
    end
    local counts = batch.counts[force.index] or {}
    batch.counts[force.index] = counts
    local count = counts[tier] and counts[tier] + 1 or launched_count(force, tier)
    counts[tier] = count
    local records = storage.launch_records[force.index] or {}
    storage.launch_records[force.index] = records
    if count <= (records[tier] or 0) then return end
    records[tier] = count

    local rpg = remote.interfaces["RPG"]
    if not (rpg and rpg.PlayerXPPercCurrentBar) then return end
    local building = factory.building
    local player = building and building.valid and building.last_user
    if not (player and player.valid) then return end
    local share = LAUNCH_XP_SHARE[tier] or LAUNCH_XP_SHARE[#LAUNCH_XP_SHARE]
    pcall(remote.call, "RPG", "PlayerXPPercCurrentBar", player.name, share)
    -- A listener can also destroy this hull silently, before the removal event.
    if not standing(factory, force) or in_sandbox(factory) then batch.revision = nil end
end

local function is_nested(factory)
    local surface = factory.outside_surface
    return surface and surface.valid and storage.surface_factories[surface.index] ~= nil
end

-- SAMPLING --

-- Between full samples a still-working machine can confirm activity cheaply.
-- Losing one witness does not imply that every OTHER machine stopped.
local function witnessed(factory, tick)
    if factory.active_tick == tick then return true end
    local entity = factory.activity_witness
    if not (entity and entity.valid and entity.surface == factory.inside_surface) then return false end
    local status = entity.status
    if not WORKING[status] or remote_api.find_surrounding_factory(factory.inside_surface, entity.position) ~= factory then return false end
    local kind = entity.type
    if kind == "generator" then return entity.active and entity.energy_generated_last_tick > 0 end
    if kind == "burner-generator" then return entity.active and status == defines.entity_status.working end
    return MACHINE_TYPES[kind] == true
end

--- Called once per second for every factory. `released` is the pollution released outside in that second.
-- Placement answers live only within this quarter pass, never across external callbacks.
function factorissimo.sample_factory(factory, released, tick, launches, batch)
    if not (factory.built and factory.layout) then
        if factory.power_tick or factory.uptime_since or factory.clean_since then factorissimo.reset_factory_stats(factory) end
        return
    end

    factorissimo.check_name_labels(factory)
    local lab = in_sandbox(factory, batch)
    -- Track the last sampled context, not a cached eligibility decision. A lab interval
    -- cannot establish power or a streak on the first ordinary sample after a move.
    if factory.in_sandbox ~= nil and factory.in_sandbox ~= lab then
        factory.clean_since, factory.uptime_since, factory.power_tick, factory.power_ratio = nil, nil, nil, nil
    end
    factory.in_sandbox = lab
    sample_power(factory, tick)
    local active_tick = factory.active_tick
    if not active_tick or active_tick + ACTIVITY_INTERVAL <= tick then factorissimo.scan_factory(factory, tick, batch) end
    released = released or 0
    factory.pollution_rate = released

    local working = not factory.inactive and factory.active
    local observed = working and not lab and witnessed(factory, tick)
    if working and not lab and not observed and factory.activity_witness
        and factory.machines + factory.generators == 1 and factory.children == 0 then
        -- The only sampled source stopped. Do not join two runs across that gap.
        working = false
    end
    local ratio = factory.power_ratio
    if working and ratio and ratio >= POWER_OK then
        factory.uptime_since = factory.uptime_since or tick
    else
        -- An absent sensor or the first reading after replacement proves no powered interval.
        factory.uptime_since = nil
    end
    if working and released <= CLEAN_EPSILON then
        factory.clean_since = factory.clean_since or tick
    else
        factory.clean_since = nil
    end

    if storage.dispatch and next(storage.dispatch.open) then factorissimo.dispatch_sampled(factory, tick) end

    local force = factory.force
    if not (force and force.valid) or lab then return end

    -- Keep second-by-second resets, but never extend a record beyond an observed
    -- positive activity sample. This does not claim continuous per-tick monitoring.
    local record = force_records(force.index)
    if observed and factory.uptime_since then
        local streak = tick - factory.uptime_since
        if streak > record.uptime then record.uptime = streak end
    end
    if observed and factory.clean_since then
        local streak = tick - factory.clean_since
        if streak > record.clean then record.clean = streak end
        if streak >= CLEAN_MILESTONE_TICKS then trigger_milestone(force, MILESTONE_CLEAN, batch) end
    end
    if observed and is_nested(factory) then trigger_milestone(force, MILESTONE_NESTED, batch) end

    if not factory.launched and not factory.inactive and ratio and ratio >= LAUNCH_POWER and next(factory.connections or {})
        and standing(factory, force) and not in_sandbox(factory, batch) then
        factory.launched = true
        launches = launches or {}
        if batch then batch.placements, batch.parents = nil, nil end -- RPG may move a parent synchronously.
        reward_launch(factory, launches)
        return launches
    end
end

--- Longest streaks of the force in ticks: {clean = ..., uptime = ...}.
function factorissimo.get_force_records(force_index)
    local record = storage.factory_records[force_index]
    return {clean = record and record.clean or 0, uptime = record and record.uptime or 0}
end

factorissimo.on_event(factorissimo.events.on_init(), function()
    storage.factory_records = storage.factory_records or {}
    storage.factory_milestones = storage.factory_milestones or {}
    if not storage.launch_records then
        -- A port alone proves no powered interval. Keep recorded launches, but let
        -- factories with unknown history qualify through the normal live sampler.
        storage.launch_records = {}
        local batch = {}
        for id, factory in pairs(storage.factories) do
            local force = factory.force
            if id == factory.id and factory.launched and standing(factory, force) and not in_sandbox(factory, batch) then
                local records = storage.launch_records[force.index] or {}
                storage.launch_records[force.index] = records
                local tier = factory.layout.tier or 0
                records[tier] = (records[tier] or 0) + 1
            end
        end
    end
end)

-- Researching a hidden milestone technology again (for example after a reset of the force) is allowed.
factorissimo.on_event(defines.events.on_research_reversed, function(event)
    local research = event.research
    if research.name == MILESTONE_NESTED or research.name == MILESTONE_CLEAN then
        local done = storage.factory_milestones and storage.factory_milestones[research.force.index]
        if done then done[research.name] = nil end
    end
end)

factorissimo.on_event({defines.events.on_force_reset, defines.events.on_technology_effects_reset}, function(event)
    if storage.factory_milestones then storage.factory_milestones[event.force.index] = nil end
end)

factorissimo.on_event(defines.events.on_forces_merged, function(event)
    if storage.factory_milestones then storage.factory_milestones[event.source_index] = nil end
    if storage.factory_records then storage.factory_records[event.source_index] = nil end
    if storage.launch_records then storage.launch_records[event.source_index] = nil end
end)

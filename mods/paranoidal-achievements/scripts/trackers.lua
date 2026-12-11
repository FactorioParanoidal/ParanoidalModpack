-- Trackers of scripted achievements. A tracker serves the entries of prototypes/scripted.lua with
-- the same `tracker` name and may define:
--   prepare(runtime)          at load: caches from prototypes; false deactivates the entry
--   events[name](event, entries, core), filters[name](entries) -> event filter list
--   poll = {every = ticks (multiple of 60), run(entries, core)}
--   statistics = {needs(entries, core, force, tick) -> {[key] = {[name] = true}} or nil,
--                 receive(entries, core, force, totals)}: production statistics read by the
--                 milestones cycle (keys item_in, item_out, fluid_in, fluid_out, kill_in; all
--                 surfaces except Blueprint Sandboxes labs, all qualities summed)
--   setup(entries, core)      on_init and on_configuration_changed (game is available)
--   custom() -> {[event id] = fn(event, entries, core)} for events of other mods (on_init, on_load)
--   inputs[name](event, entries, core) for custom inputs of other mods
-- Runtime entry: {id, params, amounts, names[tier]}. Core API: see scripts/achievements.lua.
-- Trackers only read the game and other mods; they never change entities or other mods' data.

local trackers = {}

local MINUTE = 3600

local BELT_TYPES = {["transport-belt"] = true, ["underground-belt"] = true, ["splitter"] = true,
  ["lane-splitter"] = true, ["loader"] = true, ["loader-1x1"] = true, ["linked-belt"] = true}
local ROLLING_STOCK = {["locomotive"] = true, ["cargo-wagon"] = true, ["fluid-wagon"] = true,
  ["artillery-wagon"] = true}

local function set_of(list)
  local result = {}
  for _, value in ipairs(list or {}) do result[value] = true end
  return result
end

local function each(entries, fn)
  for _, entry in ipairs(entries) do fn(entry) end
end

-- Entity prototype names by pattern, as in the data stage (prototypes/util.lua).
local function entity_names(spec)
  local types = spec.types and set_of(spec.types)
  local found = {}
  local function accept(name, prototype)
    -- HeroTurretRedux ranks with built-in ammo are hidden only for the research tooltips
    if prototype and (not prototype.hidden or name:find("^hero%-turret%-%d+%-for%-")) and (not types or types[prototype.type])
      and not (spec.exclude and name:find(spec.exclude)) then
      found[name] = true
    end
  end
  for _, name in ipairs(spec.names or {}) do accept(name, prototypes.entity[name]) end
  if spec.patterns then
    for name, prototype in pairs(prototypes.entity) do
      for _, pattern in ipairs(spec.patterns) do
        if name:find(pattern) then accept(name, prototype) break end
      end
    end
  end
  local result = {}
  for name in pairs(found) do table.insert(result, name) end
  table.sort(result)
  return result
end

local function name_filters(names)
  local result = {}
  for _, name in ipairs(names) do table.insert(result, {filter = "name", name = name}) end
  return result
end

local function has_remote(interface, method)
  local functions = remote.interfaces[interface]
  return functions ~= nil and functions[method] == true
end

local function player_of(event)
  local player = event.player_index and game.get_player(event.player_index)
  if player and player.valid then return player end
end

local function add(data, key, amount)
  data[key] = (data[key] or 0) + (amount or 1)
  return data[key]
end

---------------------------------------------------------------------------------------------------
-- Hostile combat

-- Electric kills: native kill filters cannot express current force hostility.
local ELECTRIC_TARGETS = {unit = true, ["unit-spawner"] = true, turret = true}
trackers["electric-kills"] = {
  events = {
    on_entity_died = function(event, entries, core)
      local entity, damage = event.entity, event.damage_type
      if not (entity and entity.valid and ELECTRIC_TARGETS[entity.type] and damage and damage.name == "electric") then return end
      local cause = event.cause
      local force = event.force or (cause and cause.valid and cause.force)
      if not (force and force.valid and #force.players > 0 and force.is_enemy(entity.force)) then return end
      local total = add(core.force_data(force.index), "electric_kills")
      each(entries, function(entry) core.progress(force, entry, total) end)
    end,
  },
  filters = {on_entity_died = function()
    return {{filter = "type", type = "unit"}, {filter = "type", type = "unit-spawner"}, {filter = "type", type = "turret"}}
  end},
}

---------------------------------------------------------------------------------------------------
-- Start and crafting

local wreck_set
local function wreck_names()
  local names = entity_names({patterns = {"^crash%-site%-spaceship", "ship%-wreck"}})
  wreck_set = set_of(names)
  return names
end

trackers["wreck"] = {
  prepare = function() wreck_names() end,
  events = {
    on_player_mined_entity = function(event, entries, core)
      if not (event.entity.valid and wreck_set[event.entity.name]) then return end
      local player = player_of(event)
      each(entries, function(entry) core.unlock(player, entry) end)
    end,
  },
  filters = {on_player_mined_entity = function() return name_filters(wreck_names()) end},
}

trackers["handcraft"] = {
  events = {
    on_player_crafted_item = function(event, entries, core)
      local stack = event.item_stack
      if not (stack and stack.valid_for_read) then return end
      local total = add(core.player_data(event.player_index), "crafted", stack.count)
      local player = player_of(event)
      each(entries, function(entry) core.progress(player, entry, total) end)
    end,
  },
}

trackers["handcraft-variety"] = {
  events = {
    on_player_crafted_item = function(event, entries, core)
      local stack = event.item_stack
      if not (stack and stack.valid_for_read) then return end
      local data = core.player_data(event.player_index)
      data.crafted_kinds = data.crafted_kinds or {}
      if data.crafted_kinds[stack.name] then return end
      data.crafted_kinds[stack.name] = true
      local total = add(data, "crafted_kind_count")
      local player = player_of(event)
      each(entries, function(entry) core.progress(player, entry, total) end)
    end,
  },
}

---------------------------------------------------------------------------------------------------
-- Owner-completed facts. No inference from placement, aggregate counters or attempted work.
local FACT_EVENTS = {
  survey = {"RSO", "get_survey_discovered_event"},
  district = {"ppd", "get_managed_interval_event"},
  mo = {"droid-m-o", "get_service_cycle_event"},
  memory = {"nan-e", "get_memory_stage_event"},
  order = {"ic-more-qualities", "get_order_completed_event"},
}
local function positive(value) return type(value) == "number" and value > 0 and value < math.huge end
local function valid_fact(source, event)
  if source == "survey" then
    local prototype = type(event.resource) == "string" and prototypes.entity[event.resource]
    return prototype and prototype.type == "resource" and type(event.field_x) == "number" and type(event.field_y) == "number"
  elseif source == "district" then
    return event.district_status == "zone" and positive(event.controller_measured_ticks)
      and event.controller_measured_ticks >= 3600 and positive(event.saved_energy_j)
      and positive(event.non_transit_output_energy_j)
  elseif source == "mo" then
    return event.success == true and positive(event.cleaned_count) and event.unloaded == true and event.charged == true
  elseif source == "memory" then
    return event.success == true and event.stage == "epilogue" and type(event.epilogue_tick) == "number" and event.epilogue_tick >= 0
  elseif source == "order" then
    local quality = type(event.order_quality) == "string" and prototypes.quality[event.order_quality]
    return event.completion_kind == "control-post-output" and type(event.order_item) == "string"
      and prototypes.item[event.order_item] ~= nil and quality and quality.level > 0
      and positive(event.required_count) and positive(event.accepted_count)
      and event.accepted_count >= event.required_count and event.remaining == 0 and positive(event.delivered_count)
  end
  return false
end
trackers["owner-facts"] = {
  custom = function()
    local map = {}
    for source, spec in pairs(FACT_EVENTS) do
      if has_remote(spec[1], spec[2]) then
        local own_source = source
        map[remote.call(spec[1], spec[2])] = function(event, entries, core)
          local force = event.force_index and game.forces[event.force_index]
          if not (force and force.valid and valid_fact(own_source, event)) then return end
          local data = core.force_data(force.index)
          data.owner_facts = data.owner_facts or {}
          data.owner_facts[own_source] = true
          each(entries, function(entry)
            if entry.params.source == own_source then core.progress(force, entry, 1) end
          end)
        end
      end
    end
    return map
  end,
}

---------------------------------------------------------------------------------------------------
-- Defect workshop: only the owner's committed successful repairs, never generic furnace output.

local function repair_grade(quality)
  if quality == "normal" then return 0 end
  local grade = type(quality) == "string" and quality:match("^ic%-defect%-([1-5])$")
  return grade and -tonumber(grade) or nil
end

trackers["workshop"] = {
  custom = function()
    if not has_remote("ic-more-qualities", "get_refinement_completed_event") then return nil end
    return {[remote.call("ic-more-qualities", "get_refinement_completed_event")] = function(event, entries, core)
      local force = event.force_index and game.forces[event.force_index]
      local from, target = repair_grade(event.from_quality), repair_grade(event.to_quality)
      local amount = event.amount
      if not (force and force.valid and from and from < 0 and target and target > from
        and type(amount) == "number" and amount >= 1 and amount < math.huge and amount == math.floor(amount)) then return end
      local data = core.force_data(force.index)
      local total = add(data, "repaired", amount)
      if target == 0 then add(data, "normalized_repairs", amount) end
      each(entries, function(entry)
        local value = total
        if entry.params.normalized then value = data.normalized_repairs end
        core.progress(force, entry, value)
      end)
    end}
  end,
}

---------------------------------------------------------------------------------------------------
-- Entity counts of a force (LuaForce.get_entity_count is O(1)).

trackers["count"] = {
  prepare = function(runtime)
    local names = entity_names(runtime.params)
    local min_area = runtime.params.min_area
    if min_area then
      local large = {}
      for _, name in ipairs(names) do
        local w, h = name:match("(%d+)x(%d+)$")
        if w and tonumber(w) * tonumber(h) >= min_area then table.insert(large, name) end
      end
      names = large
    end
    if #names == 0 then return false end
    runtime.entity_names = names
    local first_unlock = math.huge
    for _, amount in ipairs(runtime.amounts) do first_unlock = math.min(first_unlock, amount) end
    runtime.count_first_unlock = first_unlock
  end,
  poll = {every = MINUTE, run = function(entries, core)
    for _, force in ipairs(core.player_forces()) do
      local sample
      for _, entry in ipairs(entries) do
        if not core.is_done(force, entry, #entry.amounts) then
          sample = sample or {counts = {}}
          local total = core.count_entities(force, entry.entity_names, sample)
          -- A possible achievement unlock can call into the engine. Do not reuse reads across it.
          if total >= entry.count_first_unlock then sample = nil end
          core.progress(force, entry, total)
        end
      end
    end
  end},
}

---------------------------------------------------------------------------------------------------
-- Wind of Wind-Turbines-Reforged: share of full power = power_production / electric_buffer_size of a turbine.

local function turbine_count(force, names, core)
  local present = {}
  for _, name in ipairs(names) do if prototypes.entity[name] then present[#present + 1] = name end end
  return core.count_entities(force, present)
end

local function wind_share(core, names)
  local world = core.world()
  local turbine = world.turbine
  if not (turbine and turbine.valid) or core.is_sandbox_surface(turbine.surface) or core.is_sandbox_force(turbine.force) then
    turbine = nil
    if (world.turbine_search or -MINUTE) + MINUTE <= game.tick then
      world.turbine_search = game.tick
      local present = {}
      for _, name in ipairs(names) do
        if prototypes.entity[name] then table.insert(present, name) end
      end
      for _, surface in pairs(game.surfaces) do
        if not core.is_sandbox_surface(surface) then
          for _, force in ipairs(core.player_forces()) do
            turbine = surface.find_entities_filtered({name=present, force=force, limit=1})[1]
            if turbine then break end
          end
          if turbine then break end
        end
      end
    end
    world.turbine = turbine
  end
  if not turbine then return nil end
  -- The wind itself, before the seasonal multiplier (the turbine buffer also holds the strongest season).
  if has_remote("Wind-Turbines-Reforged", "get_wind") then
    local ok, wind = pcall(remote.call, "Wind-Turbines-Reforged", "get_wind")
    if ok and type(wind) == "table" and type(wind.share) == "number" then return wind.share, wind.full_since end
  end
  local buffer = turbine.electric_buffer_size
  if not buffer or buffer <= 0 then return nil end
  return turbine.power_production / buffer
end

local function any_turbines(core, names)
  for _, force in ipairs(core.player_forces()) do
    if turbine_count(force, names, core) > 0 then return true end
  end
  return false
end

trackers["wind-calm"] = {
  poll = {every = 600, run = function(entries, core)
    for _, entry in ipairs(entries) do
      local names = entry.params.names
      if any_turbines(core, names) then
        local share = wind_share(core, names)
        if share and share <= 0.001 then
          for _, force in ipairs(core.player_forces()) do
            if turbine_count(force, names, core) >= entry.amounts[1] then core.unlock(force, entry) end
          end
        end
      end
    end
  end},
}

trackers["wind-storm"] = {
  poll = {every = 600, run = function(entries, core)
    local world = core.world()
    for _, entry in ipairs(entries) do
      local names = entry.params.names
      local share, owner_since
      if any_turbines(core, names) then share, owner_since = wind_share(core, names) end
      local now = game.tick
      if share and share >= 0.999 and type(owner_since) == "number" then
        -- One observation is not an interval. A missed poll or a dip starts a new window.
        local first = world.storm_last == now - 600 and world.storm_first or now
        world.storm_first, world.storm_last = math.max(first or now, owner_since), now
      else
        world.storm_first, world.storm_last = nil, nil
      end
      if world.storm_first and now - world.storm_first >= entry.amounts[1] * 60 then
        for _, force in ipairs(core.player_forces()) do
          if turbine_count(force, names, core) > 0 then core.unlock(force, entry) end
        end
      end
    end
  end},
}

---------------------------------------------------------------------------------------------------
-- Trains

trackers["mu-train"] = {
  events = {
    on_train_created = function(event, entries, core)
      local train = event.train
      if not (train and train.valid) then return end
      for _, list in pairs(train.locomotives) do
        for _, locomotive in ipairs(list) do
          if locomotive.name:sub(-3) == "-mu" then
            each(entries, function(entry) core.unlock(locomotive.force, entry) end)
            return
          end
        end
      end
    end,
  },
}

trackers["overload"] = {
  events = {
    on_train_changed_state = function(event, entries, core)
      local train = event.train
      if not (train and train.valid) or train.state ~= defines.train_state.on_the_path then return end
      for _, entry in ipairs(entries) do
        local need = entry.amounts[1]
        if #train.carriages >= need then
          local wagons = train.cargo_wagons
          if #wagons >= need and not core.is_done(wagons[1].force, entry) then
            local loaded = 0
            for _, wagon in ipairs(wagons) do
              local inventory = wagon.get_inventory(defines.inventory.cargo_wagon)
              if inventory and not inventory.is_empty() then loaded = loaded + 1 end
            end
            if loaded >= need then core.unlock(wagons[1].force, entry) end
          end
        end
      end
    end,
  },
}

---------------------------------------------------------------------------------------------------
-- Factorissimo

local function is_factory_surface(surface)
  if surface.name:find("%-factory%-floor$") then return true end
  if has_remote("factorissimo", "is_factorissimo_surface") then
    local ok, result = pcall(remote.call, "factorissimo", "is_factorissimo_surface", surface.index)
    return ok and result == true
  end
  return false
end

trackers["factory-floor"] = {
  events = {
    on_player_changed_surface = function(event, entries, core)
      local player = player_of(event)
      if player and is_factory_surface(player.surface) then
        each(entries, function(entry) core.unlock(player, entry) end)
      end
    end,
  },
}

local factory_set
local function factory_names()
  local names = entity_names({patterns = {"^factory%-%d$", "^space%-factory%-%d$"}})
  factory_set = set_of(names)
  return names
end

local function on_factory_built(event, entries, core)
  local entity = event.entity
  if entity.valid and factory_set[entity.name] and is_factory_surface(entity.surface) then
    each(entries, function(entry) core.unlock(entity.force, entry) end)
  end
end

trackers["factory-nest"] = {
  prepare = function() factory_names() end,
  events = {on_built_entity = on_factory_built, on_robot_built_entity = on_factory_built},
  filters = {
    on_built_entity = function() return name_filters(factory_names()) end,
    on_robot_built_entity = function() return name_filters(factory_names()) end,
  },
}

-- Longest streaks of factories of the force, measured by Factorissimo itself (once per second for every
-- factory): "clean" without releasing pollution, "uptime" without power shortage, both while machines work.
local HOUR = 216000

local function factory_records_poll(key)
  return {every = MINUTE, run = function(entries, core)
    if not has_remote("factorissimo", "get_force_records") then return end
    for _, force in ipairs(core.player_forces()) do
      local ok, records = pcall(remote.call, "factorissimo", "get_force_records", force.index)
      if ok and type(records) == "table" and type(records[key]) == "number" then
        local hours = records[key] / HOUR
        each(entries, function(entry) core.progress(force, entry, hours) end)
      end
    end
  end}
end

trackers["factory-clean"] = {poll = factory_records_poll("clean")}
trackers["factory-uptime"] = {poll = factory_records_poll("uptime")}

---------------------------------------------------------------------------------------------------
-- Movement: the step since the last position is computed once per event for all movement trackers.

local step_event, step_player, step_distance

local function step(event, core)
  if step_event == event then return step_player, step_distance end
  step_event, step_player, step_distance = event, nil, nil
  local player = player_of(event)
  if not player then return end
  local data = core.player_data(player.index)
  local position, surface = player.physical_position, player.physical_surface_index
  local last = data.last_position
  if last and last.surface == surface then
    local dx, dy = position.x - last.x, position.y - last.y
    step_player, step_distance = player, math.sqrt(dx * dx + dy * dy)
  end
  if last then
    last.x, last.y, last.surface = position.x, position.y, surface
  else
    data.last_position = {x = position.x, y = position.y, surface = surface}
  end
  return step_player, step_distance
end

trackers["walk"] = {
  events = {
    on_player_changed_position = function(event, entries, core)
      local player, distance = step(event, core)
      if not player or distance > 3 or player.physical_vehicle or not player.character then return end
      local total = add(core.player_data(player.index), "walked", distance)
      each(entries, function(entry) core.progress(player, entry, total) end)
    end,
  },
}

trackers["fly"] = {
  prepare = function(runtime) runtime.planes = set_of(runtime.params.names) end,
  events = {
    on_player_changed_position = function(event, entries, core)
      local player, distance = step(event, core)
      if not player or distance > 8 then return end
      local vehicle = player.physical_vehicle
      if not (vehicle and vehicle.valid) then return end
      for _, entry in ipairs(entries) do
        if entry.planes[vehicle.name] then
          local total = add(core.player_data(player.index), "flown", distance)
          core.progress(player, entry, total)
        end
      end
    end,
  },
}

trackers["teleport"] = {
  custom = function()
    local interface, method = "paranoidal-teleporter-facts", "get_jump_completed_event"
    if not has_remote(interface, method) then return nil end
    local id = remote.call(interface, method)
    if type(id) ~= "number" then return nil end
    return {[id] = function(event, entries, core)
      if type(event.player_index) ~= "number" or type(event.force_index) ~= "number"
        or type(event.source_surface_index) ~= "number" or type(event.destination_surface_index) ~= "number" then return end
      local player = player_of(event)
      if not player or player.force.index ~= event.force_index then return end
      local source = game.get_surface(event.source_surface_index)
      local destination = game.get_surface(event.destination_surface_index)
      if not (source and destination) or core.is_sandbox_surface(source) or core.is_sandbox_surface(destination) then return end
      local total = add(core.player_data(player.index), "teleports")
      each(entries, function(entry) core.progress(player, entry, total) end)
    end}
  end,
}

trackers["speed"] = {
  poll = {every = 60, run = function(entries, core)
    for _, player in pairs(game.connected_players) do
      local vehicle = player.physical_vehicle
      if not core.player_in_sandbox(player) and vehicle and vehicle.valid and vehicle.type == "car" then
        local kmh = math.abs(vehicle.speed) * 216
        each(entries, function(entry) core.progress(player, entry, kmh) end)
      end
    end
  end},
}

---------------------------------------------------------------------------------------------------
-- Robots and production statistics

trackers["robot-crash"] = {
  events = {
    on_entity_died = function(event, entries, core)
      local entity = event.entity
      if event.cause or not entity.valid or entity.force.name ~= "neutral" then return end
      if entity.type ~= "logistic-robot" and entity.type ~= "construction-robot" then return end
      local total = add(core.world(), "robot_crashes")
      each(entries, function(entry) core.progress("world", entry, total) end)
    end,
  },
  filters = {on_entity_died = function()
    return {{filter = "type", type = "logistic-robot"}, {filter = "type", type = "construction-robot"}}
  end},
}

-- A qualifying interval has the same live network at both samples and no recorded force crash.
local QUIET_SAMPLE = 600
trackers["quiet-sky"] = {
  poll = {every = QUIET_SAMPLE, run = function(entries, core)
    if not has_remote("paranoidal-robot-attrition", "get_crash_count") then return end
    for _, force in ipairs(core.player_forces()) do
      local data = core.force_data(force.index)
      local crashes = remote.call("paranoidal-robot-attrition", "get_crash_count", force.index)
      if type(crashes) == "number" then
        local previous = data.quiet_sky
        local tick = game.tick
        if previous and (previous.crashes ~= crashes or tick - previous.tick ~= QUIET_SAMPLE) then previous = nil end
        local current = {tick = tick, crashes = crashes, entries = {}}
        for _, entry in ipairs(entries) do
          local runs = {}
          local old = previous and previous.entries[entry.id]
          local longest = 0
          for surface_name, networks in pairs(force.logistic_networks) do
            if not core.is_sandbox_surface(game.get_surface(surface_name)) then
              for _, network in pairs(networks) do
                if network.valid and network.all_logistic_robots - network.available_logistic_robots >= entry.params.busy then
                  local id = network.network_id
                  local run = old and old[id]
                  local ticks = run and run.network.valid and run.network == network and run.ticks + QUIET_SAMPLE or 0
                  runs[id] = {network = network, ticks = ticks}
                  longest = math.max(longest, ticks)
                end
              end
            end
          end
          current.entries[entry.id] = runs
          if longest >= entry.amounts[1] * MINUTE then core.unlock(force, entry) end
        end
        -- Legacy scalar had no network identity and cannot prove a partial streak. Earned IDs are untouched.
        data.quiet_sky = current
        data.quiet_ticks, data.quiet_crashes = nil, nil
      end
    end
  end},
}

local gas_list
local function gases()
  if gas_list then return gas_list end
  local names, pending, result = {}, {}, {}
  for name, fluid in pairs(prototypes.fluid) do
    if name:find("^angels%-gas%-") and not fluid.hidden then
      names[#names + 1], pending[name] = name, true
    end
  end
  if #names > 0 then
    -- Keep hidden and disabled recipes eligible, as before; only narrow by fluid product.
    local recipes = prototypes.get_recipe_filtered{{filter = "has-product-fluid",
      elem_filters = {{filter = "name", name = names}}}}
    for _, recipe in pairs(recipes) do
      for _, product in pairs(recipe.products) do
        if product.type == "fluid" and pending[product.name] then
          result[#result + 1], pending[product.name] = product.name, nil
        end
      end
      if #result == #names then break end
    end
  end
  table.sort(result)
  gas_list = result
  return result
end

-- Every gas produced at least once. The gases not seen yet are asked from the shared statistics read
-- at most once per GASES_EVERY (before: an own read of every surface every 10 minutes).
local GASES_EVERY = 10 * MINUTE

local function gases_unlock(entries, core, force, data)
  local list = gases()
  for _, gas in ipairs(list) do
    if not data.gases[gas] then return end
  end
  each(entries, function(entry) core.unlock(force, entry) end)
end

trackers["gases"] = {
  statistics = {
    needs = function(entries, core, force, tick)
      local list = gases()
      if #list == 0 then return nil end
      local open = false
      for _, entry in ipairs(entries) do open = open or not core.is_done(force, entry) end
      if not open then return nil end
      local data = core.force_data(force.index)
      if data.gases_tick and tick - data.gases_tick < GASES_EVERY then return nil end
      data.gases_tick = tick
      data.gases = data.gases or {}
      local names = {}
      for _, gas in ipairs(list) do
        if not data.gases[gas] then names[gas] = true end
      end
      if next(names) == nil then
        gases_unlock(entries, core, force, data)
        return nil
      end
      return {fluid_in = names}
    end,
    receive = function(entries, core, force, totals)
      local data = core.force_data(force.index)
      data.gases = data.gases or {}
      local produced = totals.fluid_in or {}
      for _, gas in ipairs(gases()) do
        if (produced[gas] or 0) > 0 then data.gases[gas] = true end
      end
      gases_unlock(entries, core, force, data)
    end,
  },
}

---------------------------------------------------------------------------------------------------
-- Time of day, seasons of NightBrightness, evolution

local SEASONS = {"spring", "summer", "fall", "winter"}

trackers["season"] = {
  poll = {every = MINUTE, run = function(entries, core)
    if not has_remote("NightBrightness", "get_state") then return end
    local ok, state = pcall(remote.call, "NightBrightness", "get_state")
    if not ok or type(state) ~= "table" or state.disabled or type(state.season) ~= "string" then return end
    local world = core.world()
    world.seasons = world.seasons or {}
    world.seasons[state.season] = true
    for _, entry in ipairs(entries) do
      if entry.params.season == state.season then core.unlock("world", entry) end
      if entry.params.all then
        local all = true
        for _, season in ipairs(SEASONS) do all = all and world.seasons[season] == true end
        if all then core.unlock("world", entry) end
      end
    end
  end},
}

-- Years since the landing, from the NightBrightness calendar (counted also while seasons are off).
trackers["years"] = {
  poll = {every = MINUTE, run = function(entries, core)
    if not has_remote("NightBrightness", "get_state") then return end
    local ok, state = pcall(remote.call, "NightBrightness", "get_state")
    if not ok or type(state) ~= "table" or type(state.years_passed) ~= "number" then return end
    each(entries, function(entry) core.progress("world", entry, state.years_passed) end)
  end},
}

local function main_surface()
  return game.get_surface("nauvis") or game.get_surface(1)
end

-- Midnight (daytime 0.5) passed on the main surface since the last look.
trackers["nights"] = {
  poll = {every = 600, run = function(entries, core)
    local surface = main_surface()
    if not surface or surface.always_day then return end
    local world = core.world()
    local now, last = surface.daytime, world.last_daytime
    world.last_daytime = now
    if not last then return end
    local passed = (last < 0.5 and now >= 0.5) or (now < last and (last < 0.5 or now >= 0.5))
    if passed then
      local total = add(world, "nights")
      each(entries, function(entry) core.progress("world", entry, total) end)
    end
  end},
}

trackers["evolution"] = {
  poll = {every = MINUTE, run = function(entries, core)
    local enemy, surface = game.forces.enemy, main_surface()
    if not (enemy and surface) then return end
    local percent = enemy.get_evolution_factor(surface) * 100
    each(entries, function(entry) core.progress("world", entry, percent) end)
  end},
}

trackers["night-build"] = {
  events = {
    on_built_entity = function(event, entries, core)
      local entity = event.entity
      if not entity.valid or entity.type == "entity-ghost" or entity.type == "tile-ghost" then return end
      local surface = entity.surface
      if surface.always_day then return end
      local time = surface.daytime
      if time <= surface.evening or time >= surface.morning then return end
      local player = player_of(event)
      if not player then return end
      local total = add(core.player_data(player.index), "night_builds")
      each(entries, function(entry) core.progress(player, entry, total) end)
    end,
  },
}

---------------------------------------------------------------------------------------------------
-- Ruins of AbandonedRuins-paranoidal: number of different ruins found by the force.

trackers["ruins"] = {
  poll = {every = MINUTE, run = function(entries, core)
    if not has_remote("AbandonedRuins-paranoidal", "get_stats") then return end
    local ok, stats = pcall(remote.call, "AbandonedRuins-paranoidal", "get_stats")
    if not ok or type(stats) ~= "table" or type(stats.found) ~= "table" then return end
    local total = 0
    for _, count in pairs(stats.types or {}) do total = total + (tonumber(count) or 0) end
    for _, force in ipairs(core.player_forces()) do
      local found = tonumber(stats.found[force.index]) or 0
      for _, entry in ipairs(entries) do
        if entry.params.all then
          if total > 0 and found >= total then core.unlock(force, entry) end
        else
          core.progress(force, entry, found)
        end
      end
    end
  end},
}

---------------------------------------------------------------------------------------------------
-- RSO Reforged: rich veins found (charted) and guard nests cleared by the force (remote force_stats).

trackers["rso"] = {
  poll = {every = MINUTE, run = function(entries, core)
    if not has_remote("RSO", "force_stats") then return end
    local ok, stats = pcall(remote.call, "RSO", "force_stats")
    if not ok or type(stats) ~= "table" then return end
    for _, force in ipairs(core.player_forces()) do
      local own = stats[force.index]
      if type(own) == "table" then
        for _, entry in ipairs(entries) do
          core.progress(force, entry, tonumber(own[entry.params.stat]) or 0)
        end
      end
    end
  end},
}

---------------------------------------------------------------------------------------------------
-- Rockets

local function silo_force(event)
  local silo, rocket = event.rocket_silo, event.rocket
  -- MIRV is a ballistic weapon, not a space launch; the silo may already be gone.
  if silo and silo.valid and silo.name == "ballistic-missile-silo" then return end
  if rocket and rocket.valid and rocket.name == "ballistic-missile-silo-rocket" then return end
  if silo and silo.valid then return silo.force end
  if rocket and rocket.valid then return rocket.force end
end

-- The cargo is read from the cargo pod when the launch is ordered (world.cargo_pods[pod unit number]) and
-- counted when that pod has left the surface. A rocket destroyed before it flies (a launch failure of
-- RocketExplosions2, a destroyed silo) never ascends: its cargo does not count. Records of pods that never
-- left are dropped after CARGO_TTL.
local CARGO_TTL = 60 * 60 * 60

trackers["cargo"] = {
  events = {
    on_rocket_launch_ordered = function(event, entries, core)
      local rocket = event.rocket
      local pod = rocket and rocket.valid and rocket.attached_cargo_pod
      if not (pod and pod.valid and pod.unit_number) then return end
      local inventory = pod.get_inventory(defines.inventory.cargo_unit)
      local force = silo_force(event)
      if not (inventory and force) then return end
      local world = core.world()
      local pending = world.cargo_pods or {}
      world.cargo_pods = pending
      for unit, record in pairs(pending) do
        if record.tick < event.tick - CARGO_TTL then pending[unit] = nil end
      end
      local ids = {}
      for _, entry in ipairs(entries) do
        for _, item in ipairs(entry.params.items) do
          if prototypes.item[item] and inventory.get_item_count(item) > 0 then
            ids[entry.id] = true
            break
          end
        end
      end
      if next(ids) then
        pending[pod.unit_number] = {tick = event.tick, force = force.index, ids = ids}
      end
    end,
    on_cargo_pod_finished_ascending = function(event, entries, core)
      local pod = event.cargo_pod
      local pending = core.world().cargo_pods
      if not (event.launched_by_rocket and pending and pod and pod.valid and pod.unit_number) then return end
      local record = pending[pod.unit_number]
      if not record then return end
      pending[pod.unit_number] = nil
      local force = game.forces[record.force]
      if not (force and force.valid) then return end
      for _, entry in ipairs(entries) do
        if record.ids[entry.id] then core.unlock(force, entry) end
      end
    end,
  },
}

trackers["launches"] = {
  events = {
    on_rocket_launched = function(event, entries, core)
      local force = silo_force(event)
      if not force then return end
      -- The native force total includes other surfaces and cannot prove launch provenance.
      local total = add(core.force_data(force.index), "launches")
      each(entries, function(entry) core.progress(force, entry, total) end)
    end,
  },
}

trackers["launch-rate"] = {
  events = {
    on_rocket_launched = function(event, entries, core)
      local force = silo_force(event)
      if not force then return end
      local data = core.force_data(force.index)
      local recent = {}
      for _, tick in ipairs(data.launch_ticks or {}) do
        if tick > event.tick - 216000 then table.insert(recent, tick) end
      end
      table.insert(recent, event.tick)
      data.launch_ticks = recent
      each(entries, function(entry) core.progress(force, entry, #recent) end)
    end,
  },
}

-- Players of the launching force whose deaths are counted from the start and who never died.
trackers["immortal"] = {
  events = {
    on_rocket_launched = function(event, entries, core)
      local force = silo_force(event)
      if not force then return end
      for _, player in pairs(force.players) do
        local data = core.player_data(player.index)
        if data.deaths_known and (data.deaths or 0) == 0 then
          each(entries, function(entry) core.unlock(player, entry) end)
        end
      end
    end,
  },
}

trackers["silo-lost"] = {
  events = {
    on_entity_died = function(event, entries, core)
      local entity = event.entity
      if entity.valid and entity.type == "rocket-silo" and #entity.force.players > 0 then
        each(entries, function(entry) core.unlock(entity.force, entry) end)
      end
    end,
  },
  filters = {on_entity_died = function() return {{filter = "type", type = "rocket-silo"}} end},
}

---------------------------------------------------------------------------------------------------
-- Deaths (the counter itself is kept by control.lua for every player)

trackers["deaths"] = {
  events = {
    on_pre_player_died = function(event, entries, core)
      local player = player_of(event)
      if not player then return end
      local deaths = add(core.player_data(player.index), "tracked_deaths")
      each(entries, function(entry) core.progress(player, entry, deaths) end)
    end,
  },
}

trackers["deja-vu"] = {
  events = {
    on_pre_player_died = function(event, entries, core)
      local player = player_of(event)
      if not player then return end
      local data = core.player_data(player.index)
      local position, surface = player.position, player.surface_index
      local last = data.last_death
      if last and last.surface == surface then
        local dx, dy = position.x - last.x, position.y - last.y
        if dx * dx + dy * dy <= 25 then each(entries, function(entry) core.unlock(player, entry) end) end
      end
      data.last_death = {x = position.x, y = position.y, surface = surface}
    end,
  },
}

trackers["own-goal"] = {
  events = {
    on_pre_player_died = function(event, entries, core)
      local player = player_of(event)
      local cause, character = event.cause, player and player.character
      if cause and cause.valid and character and character.valid and cause == character then
        each(entries, function(entry) core.unlock(player, entry) end)
      end
    end,
  },
}

trackers["car-death"] = {
  events = {
    on_pre_player_died = function(event, entries, core)
      local player = player_of(event)
      local cause = event.cause
      if player and cause and cause.valid and cause.type == "car" then
        each(entries, function(entry) core.unlock(player, entry) end)
      end
    end,
  },
}

---------------------------------------------------------------------------------------------------
-- Research

trackers["infinite-research"] = {
  events = {
    on_research_finished = function(event, entries, core)
      local research = event.research
      if not (research and research.valid) or research.prototype.max_level < 4294967295 then return end
      local finished = research.researched and research.level or research.level - 1
      each(entries, function(entry) core.progress(research.force, entry, finished) end)
    end,
  },
}

---------------------------------------------------------------------------------------------------
-- paranoidal-CodexRPG (formerly PMRPGsystem): custom events from its remote interface "RPG".

trackers["rpg-level"] = {
  custom = function()
    if not has_remote("RPG", "get_on_player_level_up") then return nil end
    return {[remote.call("RPG", "get_on_player_level_up")] = function(event, entries, core)
      local player, level = player_of(event), tonumber(event.player_level)
      if player and level then each(entries, function(entry) core.progress(player, entry, level) end) end
    end}
  end,
}

trackers["rpg-attribute"] = {
  custom = function()
    if not has_remote("RPG", "get_on_player_updated_status") then return nil end
    return {[remote.call("RPG", "get_on_player_updated_status")] = function(event, entries, core)
      local player = player_of(event)
      if not (player and type(event.attribute) == "string") then return end
      local data = core.player_data(player.index)
      data.rpg_attributes = data.rpg_attributes or {}
      local total = add(data.rpg_attributes, event.attribute)
      each(entries, function(entry) core.progress(player, entry, total) end)
    end}
  end,
}

---------------------------------------------------------------------------------------------------
-- Legendary ruins of AbandonedRuins-paranoidal: facts of its custom event (remote
-- get_on_legendary_event; fields fact, force_index, player_index, kind, tier, feat, member, amount,
-- ferocity). Params of the entries: prototypes/legendary-ruins.lua.

local function legendary_matches(params, event)
  return params.fact == event.fact
    and (params.kind == nil or params.kind == event.kind)
    and (params.feat == nil or params.feat == event.feat)
    and (params.tier == nil or params.tier == event.tier)
    and (params.ferocity == nil or params.ferocity == event.ferocity)
end

local function legendary_collection()
  if has_remote("AbandonedRuins-paranoidal", "get_legendary_collection") then
    return remote.call("AbandonedRuins-paranoidal", "get_legendary_collection")
  end
end

local function legendary_progress(scope, entry, set, eligible, core)
  local params = entry.params
  if not (params.all and eligible) then
    core.progress(scope, entry, table_size(set))
    return
  end
  local any = false
  for kind, tier in pairs(eligible) do
    if not params.tier or params.tier == tier then
      if not set[kind] then return end
      any = true
    end
  end
  if any then core.unlock(scope, entry) end
end

local function reconcile_legendary(force, entries, core, eligible, only_collections)
  local own = core.force_data(force.index).legendary
  if not own then return end
  for _, entry in ipairs(entries) do
    local params = entry.params
    if params.scope ~= "player" and (params.all or not only_collections) then
      if params.set and own[params.set] then
        legendary_progress(force, entry, own[params.set], eligible, core)
      elseif params.sum then
        core.progress(force, entry, own[params.sum] or 0)
      end
    end
  end
end

trackers["legendary"] = {
  -- Reconcile aggregate achievements if the map's eligible set changed after the last event.
  poll = {every = MINUTE, run = function(entries, core)
    local eligible = legendary_collection()
    if not eligible then return end
    for _, force in ipairs(core.player_forces()) do reconcile_legendary(force, entries, core, eligible, true) end
  end},
  merge = function(entries, core, force)
    reconcile_legendary(force, entries, core, legendary_collection(), false)
  end,
  custom = function()
    if not has_remote("AbandonedRuins-paranoidal", "get_on_legendary_event") then return nil end
    return {[remote.call("AbandonedRuins-paranoidal", "get_on_legendary_event")] = function(event, entries, core)
      if type(event.fact) ~= "string" then return end
      local player = player_of(event)
      local force = event.force_index and game.forces[event.force_index] or (player and player.force)
      if not (force and force.valid) then return end
      local member = event.member or event.kind
      local amount = tonumber(event.amount) or 1
      local counted = {}   -- a counter shared by several entries grows once per event
      for _, entry in ipairs(entries) do
        local params = entry.params
        if legendary_matches(params, event) then
          local scope = params.scope == "player" and player or force
          if scope then
            local data = scope == player and core.player_data(player.index) or core.force_data(force.index)
            data.legendary = data.legendary or {}
            local own = data.legendary
            if params.set then
              local set = own[params.set] or {}
              own[params.set] = set
              if member then set[member] = true end
              legendary_progress(scope, entry, set, params.all and legendary_collection(), core)
            elseif params.sum then
              local key = (scope == player and "p" or "f") .. params.sum
              if not counted[key] then
                counted[key] = true
                add(own, params.sum, amount)
              end
              core.progress(scope, entry, own[params.sum])
            else
              core.unlock(scope, entry)
            end
          end
        end
      end
    end}
  end,
}

---------------------------------------------------------------------------------------------------
-- Small actions of players and other mods

trackers["rename"] = {
  events = {
    on_entity_renamed = function(event, entries, core)
      local player = player_of(event)
      if not player then return end
      local total = add(core.player_data(player.index), "renames")
      each(entries, function(entry) core.progress(player, entry, total) end)
    end,
  },
}

trackers["paint"] = {
  events = {
    on_entity_color_changed = function(event, entries, core)
      local entity = event.entity
      if not (entity.valid and ROLLING_STOCK[entity.type]) then return end
      local total = add(core.force_data(entity.force.index), "paints")
      each(entries, function(entry) core.progress(entity.force, entry, total) end)
    end,
  },
}

trackers["belt-reverse"] = {
  inputs = {
    ["ReverseEntireBelt"] = function(event, entries, core)
      local player = player_of(event)
      local selected = player and player.selected
      if not (selected and selected.valid and BELT_TYPES[selected.type]) then return end
      local total = add(core.player_data(player.index), "reverses")
      each(entries, function(entry) core.progress(player, entry, total) end)
    end,
  },
}

trackers["chunks"] = {
  events = {
    on_chunk_deleted = function(event, entries, core)
      -- only chunks deleted with the tool: a map trim of Delete-Chunk-Tool-reforged deletes hundreds
      local n = #event.positions
      local eraser = remote.interfaces["Delete-Chunk-Tool-reforged"]
      if eraser and eraser.count_trimmed then
        n = n - remote.call("Delete-Chunk-Tool-reforged", "count_trimmed", event.surface_index, event.positions)
      end
      if n <= 0 then return end
      local total = add(core.world(), "deleted_chunks", n)
      each(entries, function(entry) core.progress("world", entry, total) end)
    end,
  },
}

-- Drills marked for deconstruction by a script (AutoDeconstruct) rather than by a player.
trackers["auto-deconstruct"] = {
  events = {
    on_marked_for_deconstruction = function(event, entries, core)
      local entity = event.entity
      if event.player_index or not entity.valid or entity.type ~= "mining-drill" then return end
      local total = add(core.force_data(entity.force.index), "auto_deconstructed")
      each(entries, function(entry) core.progress(entity.force, entry, total) end)
    end,
  },
  filters = {on_marked_for_deconstruction = function() return {{filter = "type", type = "mining-drill"}} end},
}

-- The "unstuck" button of TimedSpawnControl-reforged.
trackers["unstuck"] = {
  events = {
    on_gui_click = function(event, entries, core)
      local element = event.element
      if not (element and element.valid and element.name == "unstuck") then return end
      if element.get_mod() ~= "TimedSpawnControl-reforged" then return end
      local player = player_of(event)
      each(entries, function(entry) core.unlock(player, entry) end)
    end,
  },
}

---------------------------------------------------------------------------------------------------
-- Big Monsters bosses: one of each kind killed by the force.

local BOSS_KINDS = {
  {"^biterzilla%d+$", "biterzilla"},
  {"^bm%-motherbiterzilla%d+$", "mother"},
  {"^bm%-volcano$", "volcano"},
  {"^bm%-worm%-boss", "worm"},
  {"^bm_fake_human_boss_", "human"},
}

local boss_kind_of, boss_kinds_total
local function boss_names()
  boss_kind_of, boss_kinds_total = {}, 0
  local names = {}
  for _, kind in ipairs(BOSS_KINDS) do
    local list = entity_names({patterns = {kind[1]}})
    if #list > 0 then boss_kinds_total = boss_kinds_total + 1 end
    for _, name in ipairs(list) do
      boss_kind_of[name] = kind[2]
      table.insert(names, name)
    end
  end
  return names
end

local function current_boss_count(data)
  local seen, total = {}, 0
  for _, kind in pairs(boss_kind_of or {}) do
    if data[kind] and not seen[kind] then seen[kind] = true; total = total + 1 end
  end
  return total
end

-- The sum produced of a list of items (all qualities and surfaces), from the shared statistics read.
trackers["produced-sum"] = {
  statistics = {
    needs = function(entries, core, force)
      local names, open = {}, false
      for _, entry in ipairs(entries) do
        if not core.is_done(force, entry, #entry.amounts) then
          open = true
          for _, name in ipairs(entry.params.items) do
            if prototypes.item[name] then names[name] = true end
          end
        end
      end
      if open and next(names) then return {item_in = names} end
    end,
    receive = function(entries, core, force, totals)
      local made = totals.item_in or {}
      for _, entry in ipairs(entries) do
        local total = 0
        for _, name in ipairs(entry.params.items) do total = total + (made[name] or 0) end
        core.progress(force, entry, total)
      end
    end,
  },
}

-- Detonations set off in a paranoidal-true-nukes test site, counted by that mod (remote getDetonationCount).
-- The remote is checked at each poll: paranoidal-true-nukes registers it after this mod's control.lua loads.
trackers["test-detonation"] = {
  poll = {every = MINUTE, run = function(entries, core)
    if not has_remote("True-Nukes Scripts", "getDetonationCount") then return end
    for _, force in ipairs(core.player_forces()) do
      for _, entry in ipairs(entries) do
        if not core.is_done(force, entry, #entry.amounts) then
          local total = 0
          for _, name in ipairs(entry.params.detonations) do
            local ok, n = pcall(remote.call, "True-Nukes Scripts", "getDetonationCount", force.index, name)
            if ok and type(n) == "number" then total = total + n end
          end
          core.progress(force, entry, total)
        end
      end
    end
  end},
}

trackers["bosses"] = {
  prepare = function()
    if #boss_names() == 0 then return false end
  end,
  merge = function(entries, core, force)
    if current_boss_count(core.force_data(force.index).bosses or {}) >= boss_kinds_total then
      each(entries, function(entry) core.unlock(force, entry) end)
    end
  end,
  events = {
    on_entity_died = function(event, entries, core)
      local kind = event.entity.valid and boss_kind_of[event.entity.name]
      local force = event.force
      if not (kind and force and force.valid) or #force.players == 0 then return end
      local data = core.force_data(force.index)
      data.bosses = data.bosses or {}
      if data.bosses[kind] then return end
      data.bosses[kind] = true
      local killed = current_boss_count(data.bosses)
      if killed >= boss_kinds_total then each(entries, function(entry) core.unlock(force, entry) end) end
    end,
  },
  filters = {on_entity_died = function() return name_filters(boss_names()) end},
}

return trackers

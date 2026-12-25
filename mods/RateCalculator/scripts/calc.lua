local calc_util = require("scripts.calc-util")

local gui = require("scripts.gui")

--- @class Set<T>: { [T]: boolean }

--- @alias CalculationError
--- | "max-crafting-speed"
--- | "incompatible-science-packs"
--- | "mixed-science-quality"
--- | "no-active-research"
--- | "no-input-fluid"
--- | "no-fuel"
--- | "no-mineable-resources"
--- | "no-power"
--- | "no-recipe"
--- | "quality-override"

--- @class Contribution
--- @field rates table<string, Rates>
--- @field errors Set<CalculationError>

--- @class CalculationSet
--- @field completed Set<string>
--- @field errors Set<CalculationError>
--- @field player LuaPlayer
--- @field rates table<string, Rates>
--- @field contributors table<uint64, Contribution>? Absent only on legacy aggregate-only sets.
--- @field temperatures_matched boolean? Rates projected for display since the last rebuild.
--- @field research_data ResearchData? Only present during sampling of a new lab.
--- @field pollutant string

--- @alias MachineCounts table<string, uint>

--- @class Rate
--- @field machine_counts MachineCounts
--- @field machines integer
--- @field rate double

--- @class Rates
--- @field type string
--- @field name string
--- @field quality string?
--- @field temperature double?
--- @field minimum_temperature double?
--- @field maximum_temperature double?
--- @field output Rate
--- @field input Rate

--- @class ResearchData
--- @field ingredients Ingredient[]
--- @field multiplier double

--- @param player LuaPlayer
--- @return CalculationSet
local function new_calculation_set(player)
  local pollutant = ""
  local pollutant_prototype = player.surface.pollutant_type
  if pollutant_prototype then
    pollutant = pollutant_prototype.name
  end
  return {
    completed = {},
    errors = {},
    player = player,
    rates = {},
    contributors = {},
    pollutant = pollutant,
  }
end

local entity_blacklist = {
  -- Transport Drones
  ["buffer-depot"] = true,
  ["fluid-depot"] = true,
  ["fuel-depot"] = true,
  ["request-depot"] = true,
}

--- @param set CalculationSet
--- @param entity LuaEntity
--- @param invert boolean
local function process_entity(set, entity, invert, name, type)
  local prototype = entity.prototype
  local emissions_per_second = prototype.emissions_per_second[set.pollutant] or 0

  if type == "burner-generator" or type == "generator" then
    calc_util.add_rate(
      set,
      "output",
      "item",
      "rcalc-power-dummy",
      "normal",
      prototype.get_max_power_output(entity.quality) * 60,
      invert,
      name
    )
  elseif prototype.electric_energy_source_prototype then
    emissions_per_second = calc_util.process_electric_energy_source(set, entity, invert, emissions_per_second)
  elseif prototype.fluid_energy_source_prototype then
    emissions_per_second = calc_util.process_fluid_energy_source(set, entity, invert, emissions_per_second)
  elseif prototype.heat_energy_source_prototype then
    calc_util.process_heat_energy_source(set, entity, invert)
  end

  if entity.burner then
    emissions_per_second = calc_util.process_burner(set, entity, invert, emissions_per_second)
  end

  if type == "assembling-machine" or type == "furnace" or type == "rocket-silo" then
    emissions_per_second = calc_util.process_crafter(set, entity, invert, emissions_per_second)
  elseif type == "beacon" then
    calc_util.process_beacon(set, entity)
  elseif type == "boiler" then
    calc_util.process_boiler(set, entity, invert)
  elseif type == "lab" then
    calc_util.process_lab(set, entity, invert)
  elseif type == "generator" then
    calc_util.process_generator(set, entity, invert)
  elseif type == "mining-drill" then
    calc_util.process_mining_drill(set, entity, invert)
  elseif type == "offshore-pump" then
    calc_util.process_offshore_pump(set, entity, invert)
  elseif type == "reactor" then
    calc_util.process_reactor(set, entity, invert)
  end

  if emissions_per_second > 0 then
    calc_util.add_rate(
      set,
      "output",
      "item",
      "rcalc-pollution-dummy",
      "normal",
      emissions_per_second,
      invert,
      name
    )
  elseif emissions_per_second < 0 then
    calc_util.add_rate(
      set,
      "input",
      "item",
      "rcalc-pollution-dummy",
      "normal",
      -emissions_per_second,
      invert,
      name
    )
  end
end

local function research_snapshot(force)
  local research = force.current_research
  if not research then return false end
  local energy, ingredients = research.research_unit_energy, research.research_unit_ingredients
  if energy <= 0 or #ingredients == 0 then return false end
  return {
    ingredients = ingredients,
    multiplier = 60 / energy,
  }
end

-- Fold the stored per-entity measurements, never resample live machines on removal.
local sides = {"input", "output"}
local function rebuild_set(set)
  set.rates, set.errors, set.temperatures_matched = {}, {}, nil
  for _, snapshot in pairs(set.contributors) do
    for id in pairs(snapshot.errors) do set.errors[id] = true end
    for _, r in pairs(snapshot.rates) do
      for _, side in ipairs(sides) do
        local rate = r[side]
        if rate.machines > 0 then
          -- A contributor is counted once per material and direction even if it had multiple result rows.
          local machine_name = next(rate.machine_counts)
          calc_util.add_rate(set, side, r.type, r.name, r.quality, rate.rate, false, machine_name,
            r.temperature, r.minimum_temperature, r.maximum_temperature)
        end
      end
    end
  end
end

--- @param set CalculationSet
--- @param entities LuaEntity[]
--- @param invert boolean
local function process_entities(set, entities, invert)
  local changed = false
  local research_by_force = {}
  local contributors = set.contributors
  for _, entity in pairs(entities) do
    -- All types admitted by the selection tool inherit EntityWithOwnerPrototype.
    local unit = entity.valid and entity.unit_number
    local name = unit and entity.name
    if unit and not entity_blacklist[name] then
      if invert then
        if contributors[unit] then
          contributors[unit] = nil
          changed = true
        end
      elseif not contributors[unit] then
        local research
        local entity_type = entity.type
        if entity_type == "lab" then
          local force = entity.force
          local index = force.index
          if research_by_force[index] == nil then research_by_force[index] = research_snapshot(force) end
          research = research_by_force[index] or nil
        end
        local sample = { rates = {}, errors = {}, player = set.player, pollutant = set.pollutant, research_data = research }
        process_entity(sample, entity, false, name, entity_type)
        contributors[unit] = {rates = sample.rates, errors = sample.errors}
        changed = true
      end
    end
  end
  if changed then rebuild_set(set) end
end

--- @param e EventData.on_player_selected_area
local function on_player_selected_area(e)
  if e.item ~= "rcalc-selection-tool" then
    return
  end
  if not next(e.entities) then
    return
  end
  local player = game.get_player(e.player_index)
  if not player then
    return
  end
  local set = new_calculation_set(player)
  process_entities(set, e.entities, false)
  gui.build_and_show(player, set, true)
  if player.mod_settings["rcalc-dismiss-tool-on-selection"].value then
    player.clear_cursor()
  end
end

--- @param e EventData.on_player_alt_selected_area
local function on_player_alt_selected_area(e)
  if e.item ~= "rcalc-selection-tool" then
    return
  end
  if not next(e.entities) then
    return
  end
  local player = game.get_player(e.player_index)
  if not player then
    return
  end
  local set = gui.get_current_set(player)
  local new_selection = not set or not set.contributors
  if set and not set.contributors then player.print({"gui.rcalc-legacy-selection"}) end
  if new_selection then set = new_calculation_set(player) end
  process_entities(set, e.entities, false)
  gui.build_and_show(player, set, new_selection)
end

--- @param e EventData.on_player_reverse_selected_area
local function on_player_alt_reverse_selected_area(e)
  if e.item ~= "rcalc-selection-tool" then
    return
  end
  if not next(e.entities) then
    return
  end
  local player = game.get_player(e.player_index)
  if not player then
    return
  end
  local set = gui.get_current_set(player)
  if not set then return end
  if not set.contributors then
    player.print({"gui.rcalc-legacy-selection"})
    return
  end
  process_entities(set, e.entities, true)
  gui.build_and_show(player, set)
end

--- @class Calc: event_handler
local calc = {}

calc.events = {
  [defines.events.on_player_alt_reverse_selected_area] = on_player_alt_reverse_selected_area,
  [defines.events.on_player_alt_selected_area] = on_player_alt_selected_area,
  [defines.events.on_player_selected_area] = on_player_selected_area,
}

return calc

-- Shared data-stage constructors. The caller supplies its ID catalogue; no
-- prototype or mutable field is reused between a vehicle and a suit.
local ports = require("__boblibrary__/portable-roboports")
local item = require("__boblibrary__/equipment-cost").item
local tech_icon = bobmods.lib.tech.technology_icon_constant
local modular = {"antenna", "chargepad", "robot"}
local buffer = {35, 75, 135, 215} -- MJ per personal charging module
local circuits = {"electronic-circuit", "advanced-circuit", "processing-unit", "processing-unit"}
local profiles = {
  personal = {root = "__bobequipment__/graphics/", group = "utility-equipment", factor = 1, first = 3},
  vehicle = {root = "__bobvehicleequipment__/graphics/", group = "vehicle-equipment", factor = 2, first = 1},
}
local function suffix(tier) return tier == 1 and "" or "-" .. tier end
local function art(profile, kind, tier)
  local root = profile.root
  if kind == "robot" then return "__boblibrary__/graphics/icons/construction-robot-" .. tier .. ".png", 32 end
  if kind ~= "port" then return "__boblibrary__/graphics/icons/roboport-" .. kind .. suffix(tier) .. ".png", 32 end
  if profile == profiles.vehicle then return root .. "equipment/vehicle-roboport-equipment" .. suffix(tier) .. ".png", 64 end
  if tier == 2 then return "__base__/graphics/equipment/personal-roboport-mk2-equipment.png", 128 end
  return root .. "icons/technology/personal-roboport-mk" .. tier .. "-equipment.png", 128
end
local function icons(profile, port_tier)
  if profile == profiles.vehicle then
    return tech_icon({icon = profile.root .. "technology/vehicle-roboport-equipment.png", icon_size = 128},
      "__boblibrary__/graphics/constants/constant-vehicle-equipment.png", 56, 64)
  end
  local path = port_tier and art(profile, "port", port_tier) or "__base__/graphics/equipment/personal-roboport-equipment.png"
  return tech_icon({icon = path, icon_size = 128}, "__core__/graphics/icons/technology/constants/constant-equipment.png")
end
local function inventory_sound(event, volume)
  return {filename = "__base__/sound/item/roboport-inventory-" .. event .. ".ogg", volume = volume}
end
local function inventory(profile, owner, name, kind, tier)
  local path, size = art(profile, kind, tier)
  local result = {
    type = "item", name = name, place_as_equipment_result = name, subgroup = profile.group,
    stack_size = 20, drop_sound = inventory_sound("move", 0.45), inventory_move_sound = inventory_sound("move", 0.45),
    pick_sound = inventory_sound("pickup", 0.35),
  }
  if kind == "port" then
    result.icon, result.icon_size, result.weight = path, size, 100000 * profile.factor
    if owner == "vehicle" then
      result.stack_size = 10
      result.order = "e[robotics]-f[roboport-" .. tier .. "]"
    else
      result.localised_description = {"item-description.personal-roboport-equipment"}
      result.order = "e[robotics]-b[personal-roboport-mk" .. tier .. "-equipment]"
    end
  else
    result.order = "e[robotics]-a[" .. owner .. "-roboport-equipment-" .. kind .. "-" .. tier .. "]"
    result.weight = 25000 * profile.factor
    result.icons = {
      {icon = profile.root .. "icons/" .. owner .. "-roboport-equipment-base.png", icon_size = 32},
      {icon = path, icon_size = size, scale = owner == "personal" and kind ~= "antenna" and 0.75 or nil},
    }
  end
  return result
end

local function energy(profile, kind, tier)
  local source = {type = "electric", usage_priority = "secondary-input"}
  if kind == "chargepad" or kind == "port" then
    source.buffer_capacity = buffer[tier] * profile.factor .. "MJ"
    source.input_flow_limit = profile == profiles.vehicle and (buffer[tier] / 5 .. "MW") or (buffer[tier] * 100 .. "kW")
  else
    local steps = kind == "antenna" and tier + 1 or tier
    source.buffer_capacity = 50 * steps .. "kJ"
    source.input_flow_limit = 10 * steps .. "kW"
    source.drain = 5 * steps .. "kW"
  end
  return source
end
local function equipment(profile, name, kind, tier)
  local path, pixels = art(profile, kind, tier)
  local combined = kind == "port"
  local span = combined and 2 or 1
  local charges = combined or kind == "chargepad"
  local capacity = combined and 10 or (kind == "robot" and 5 or 0)
  return {
    type = "roboport-equipment", name = name, take_result = name,
    sprite = {filename = path, width = pixels, height = pixels, priority = "medium"},
    shape = {type = "full", width = span, height = span},
    energy_source = energy(profile, kind, tier),
    charging_energy = charges and (500 * (tier + 1) .. "kW") or "1000kW",
    robot_limit = capacity * tier * profile.factor,
    construction_radius = (combined or kind == "antenna") and 10 + tier * 5 or 0,
    spawn_and_station_height = 0.4, charge_approach_distance = 2.6,
    recharging_animation = {
      filename = "__base__/graphics/entity/roboport/roboport-recharging.png", priority = "high",
      width = 37, height = 35, frame_count = 16, scale = 1.5, animation_speed = 0.5,
    },
    recharging_light = {intensity = 0.4, size = 5}, stationing_offset = {0, -0.6}, charging_station_shift = {0, 0.5},
    charging_station_count = charges and 2 * tier * profile.factor or 0,
    charging_distance = 1.6, charging_threshold_distance = 5,
    categories = profile == profiles.vehicle and {"car", "tank", "spidertron", "cargo-wagon"} or {"armor"},
  }
end

-- These are the non-Logistics bills. Vehicle pads intentionally cost the
-- same as suit pads; the other three families have a vehicle multiplier.
local function recipe(profile, family, kind, tier)
  local factor, board = profile.factor, circuits[tier]
  local materials, seconds
  if kind == "antenna" then
    materials = {item(board, 5 * factor), item("iron-gear-wheel", 20 * factor), item("steel-plate", 10 * factor)}
    seconds = 4
  elseif kind == "chargepad" then
    materials = {item(tier == 1 and "advanced-circuit" or board, tier == 1 and 2 or 5), item("steel-plate", 5), item("battery", 20)}
    seconds = 4
  elseif kind == "robot" then
    materials = {item(board, 10 * factor)}
    seconds = 2
  else
    materials = {
      item(tier == 1 and "advanced-circuit" or board, (tier == 1 and 10 or 20) * factor),
      item("iron-gear-wheel", 40 * factor), item("steel-plate", 20 * factor), item("battery", 20 * factor),
    }
    seconds = 10
  end
  if tier > 1 then table.insert(materials, 1, item(family[tier - 1])) end
  return {
    type = "recipe", name = family[tier], enabled = false, energy_required = seconds * tier,
    ingredients = materials, results = {item(family[tier])},
  }
end
local function research(profile, parts, tier, combined)
  local packs = {{"automation-science-pack", 1}, {"logistic-science-pack", 1}, {"chemical-science-pack", 1}}
  if tier == 4 then packs[#packs + 1] = {"production-science-pack", 1} end
  if tier >= 3 then packs[#packs + 1] = {"utility-science-pack", 1} end
  local effects, parents = {}, {}
  if combined then
    effects[1] = {type = "unlock-recipe", recipe = parts.port[tier]}
    if tier == 1 then parents = {"construction-robotics", parts.solar[1]}
    elseif tier == 2 then parents = {parts.port[1], "chemical-science-pack"}
    elseif tier == 3 then parents = {parts.port[2], "processing-unit", "utility-science-pack"}
    else parents = {parts.port[3], "production-science-pack"} end
  else
    for _, kind in ipairs(modular) do effects[#effects + 1] = {type = "unlock-recipe", recipe = parts[kind][tier]} end
    -- ports.research selects the available parents after both groups exist.
  end
  return {
    type = "technology", name = (combined and parts.port or parts.modular)[tier],
    icons = icons(profile, combined and tier), prerequisites = parents, effects = effects,
    unit = {count = tier * 50, time = 30, ingredients = packs},
  }
end

local function base_port(name, tier)
  local raw, profile = data.raw, profiles.personal
  local stack, grid, tech = raw.item[name], raw["roboport-equipment"][name], raw.technology[name]
  if not ports.combined then
    -- Keep Base IDs alive in saves; modular technology has its own parents.
    if stack then stack.hidden = true end
    if raw.recipe[name] then raw.recipe[name].hidden = true end
    if tech then tech.hidden, tech.enabled = true, false end
    return
  end
  local path, size = art(profile, "port", tier)
  if stack then stack.icons, stack.icon, stack.icon_size, stack.weight = nil, path, size, 100000 end
  if tech then tech.icon, tech.icons = nil, icons(profile, tier) end
  if not grid then return end
  local sprite = table.deepcopy(grid.sprite or {})
  if not (sprite.layers or sprite.filenames or sprite.stripes) then
    sprite.filename, sprite.width, sprite.height = path, size, size
    grid.sprite = sprite
  end
  if tier == 2 then
    local source = table.deepcopy(grid.energy_source)
    source.buffer_capacity, source.input_flow_limit = "75MJ", "7500kW"
    grid.energy_source = source
    grid.charging_energy, grid.robot_limit = "1500kW", 20
  end
end

return function(parts, owner)
  local profile, entries = profiles[owner], {}
  local function add(value) entries[#entries + 1] = value end
  local function group(kinds, first, combined)
    for _, kind in ipairs(kinds) do
      for tier = first, 4 do add(inventory(profile, owner, parts[kind][tier], kind, tier)) end
    end
    for _, kind in ipairs(kinds) do
      for tier = first, 4 do add(equipment(profile, parts[kind][tier], kind, tier)) end
    end
    for _, kind in ipairs(kinds) do
      for tier = first, 4 do add(recipe(profile, parts[kind], kind, tier)) end
    end
    for tier = first, 4 do add(research(profile, parts, tier, combined)) end
  end
  group(modular, 1, false)
  if owner == "personal" then
    for tier = 1, 2 do base_port(parts.port[tier], tier) end
  end
  if ports.combined then group({"port"}, profile.first, true) end
  data:extend(entries)
  ports.research(parts)
end

-- Both equipment mods have four tiers of antennas, charge pads and control
-- modules. Only the combined ports have different names and availability.
local raw = data.raw
local disabled = settings.startup["bobmods-logistics-disableroboports"]
local M = {combined = not (mods.boblogistics and disabled and disabled.value)}
local function parts(tier)
  return "bob-roboport-antenna-" .. tier, "bob-roboport-chargepad-" .. tier, "bob-roboport-door-" .. tier
end

-- data.lua: the same owner that supplies the Logistics parts is the gate
-- for the corresponding material upgrades in data-updates.lua.
function M.research(p)
  local standalone = {
    {"construction-robotics", p.solar[1]}, {p.modular[1], "chemical-science-pack"},
    {p.modular[2], "processing-unit", "utility-science-pack"}, {p.modular[3], "production-science-pack"},
  }
  for tier, name in ipairs(p.modular) do
    local owner = name
    local parents = standalone[tier]
    if M.combined then
      owner = p.port[tier]
      parents = tier == 1 and {owner} or {p.modular[tier - 1], owner}
    end
    raw.technology[name].prerequisites = parents
    if mods.boblogistics then
      for _, recipe in ipairs({parts(tier)}) do
        if raw.recipe[recipe] then bobmods.lib.tech.add_recipe_unlock(owner, recipe) end
      end
    end
  end
end

local grades = {
  [2] = {plate = "bob-aluminium-plate", gate = "bob-aluminium-processing", other = "bob-nickel-processing", gear = "cobalt-steel"},
  [3] = {plate = "bob-titanium-plate", gate = "bob-titanium-processing", other = "bob-battery-2", gear = "titanium"},
  [4] = {plate = "bob-nitinol-alloy", gate = "bob-nitinol-processing", other = "bob-battery-3", gear = "nitinol"},
}
local solder = {2, 3, 4, 6}
local cpu = "bob-advanced-processing-unit"
local cost = require("__boblibrary__/equipment-cost")
local item, api = cost.item, bobmods.lib.recipe
local function build(family, tier, rows)
  if not raw.recipe[family[tier]] then return end
  if tier > 1 then table.insert(rows, 1, item(family[tier - 1])) end
  api.set_ingredients(family[tier], rows)
end
local function gearing(name, grade, count, owner)
  local prefix = "bob-" .. grade.gear
  local gate = grade.gear == "cobalt-steel" and "bob-cobalt-processing" or grade.gate
  cost.add(name, prefix .. "-bearing", count, gate, owner)
  cost.replace(name, "iron-gear-wheel", prefix .. "-gear-wheel", gate, owner)
end
local function fallback(p, tier, port, owner, bill)
  local antenna, pad, modular = p.antenna[tier], p.chargepad[tier], p.modular[tier]
  -- Vehicle ports already have the complete fallback bill in their prototypes.
  if port and bill.base_port then
    if tier == 1 then api.set_ingredient(port, item("battery", 20)) end
    if tier == 2 then
      build(p.port, tier, {item("advanced-circuit", 20), item("iron-gear-wheel", 40), item("steel-plate", 20), item("battery", 20)})
    end
  end
  if tier == 4 then
    if port then cost.replace(port, "processing-unit", cpu) end
    cost.replace(antenna, "processing-unit", cpu)
    cost.replace(pad, "processing-unit", cpu)
  end
  if tier == 1 or not mods.bobplates then return end
  local grade, count = grades[tier], bill.bearings[tier]
  if port then
    if tier > 2 then cost.replace(port, "battery", grade.other) end
    gearing(port, grade, count, owner)
  end
  if tier == 2 then
    -- Only the non-Logistics modular fallback uses nickel housings.
    cost.replace(antenna, "steel-plate", "bob-nickel-plate", grade.other, modular)
    cost.replace(pad, "steel-plate", "bob-nickel-plate", grade.other, modular)
  else
    cost.replace(pad, "battery", grade.other)
  end
  gearing(antenna, grade, count, modular)
end

function M.update(p, bill)
  for tier, modular in ipairs(p.modular) do
    local port = M.combined and raw.recipe[p.port[tier]] and p.port[tier] or nil
    local owner = port and raw.technology[port] and port or modular
    local mast, charger, door = parts(tier)
    if raw.item[mast] and raw.item[charger] and raw.item[door] then
      local pads = bill.chargers * tier
      if port then
        build(p.port, tier, {item(mast, bill.masts), item(charger, pads), item(door), item("steel-plate", bill.housing)})
      end
      build(p.antenna, tier, {item(mast, bill.antennas[tier]), item(door), item("steel-plate", bill.antenna_housing)})
      build(p.chargepad, tier, {item(charger, pads), item("steel-plate", bill.pad_housing)})
    else
      fallback(p, tier, port, owner, bill)
    end
    local grade = grades[tier]
    if grade and mods.bobplates then
      if port then cost.replace(port, "steel-plate", grade.plate) end
      cost.replace(p.antenna[tier], "steel-plate", grade.plate)
      cost.replace(p.chargepad[tier], "steel-plate", grade.plate)
      cost.gate(owner, grade.gate)
      cost.gate(owner, grade.other)
    end
    local robot = p.robot[tier]
    if tier == 4 and raw.item[cpu] then
      cost.gate(owner, cpu)
      cost.replace(robot, "processing-unit", cpu)
    end
    cost.add(robot, "bob-solder", solder[tier])
    cost.add(robot, "bob-module-case", 1)
  end
  if raw.item["bob-module-case"] and raw.recipe["bob-module-case"] and raw.technology.robotics then
    bobmods.lib.tech.add_recipe_unlock("robotics", "bob-module-case")
    if bill.base_port then cost.gate("robotics", "plastics") end
  end
end
return M

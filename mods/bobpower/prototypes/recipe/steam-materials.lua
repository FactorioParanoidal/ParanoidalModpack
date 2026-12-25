-- Dependencies follow the part actually used, not just the presence of the
-- candidate item in another mod. Do not mix similarly named fluids into bills.
local api, tech = bobmods.lib.recipe, bobmods.lib.tech
local steam = require("prototypes.steam-series")
local bills = require("prototypes.recipe.steam-bills")
local common = require("prototypes.recipe.materials")
local M = {replace = common.replace, add = common.add}

-- Structure, processing research, pipe, optional pipe research. Index 1 is
-- the first *upgrade* of the solid boiler, but the first oil boiler itself.
local materials = {
  {pipe = "bob-steel-pipe"},
  {metal = "bob-nickel-plate", research = "bob-nickel-processing", pipe = "bob-aluminium-pipe", pipe_research = "bob-aluminium-processing"},
  {metal = "bob-invar-alloy", research = "bob-invar-processing", pipe = "bob-titanium-pipe", pipe_research = "bob-titanium-processing"},
  {metal = "bob-copper-tungsten-alloy", research = "bob-tungsten-processing", pipe = "bob-copper-tungsten-pipe"},
}

-- A converted liquid boiler returns its two fuel pipes, not the six
-- additional pipes in the regular tier upgrade. Stage the two sides together.
local function pipe_amount(rows, name)
  local amount
  for _, row in ipairs(rows or {}) do
    if (row.type or "item") == "item" and (row.name or row[1]) == name then
      if amount or row.amount_min or row.amount_max or (row.probability or 1) ~= 1 then return nil end
      amount = row.amount or row[2]
    end
  end
  return amount
end
local function conversion_pipe(forward, back, target)
  local source, reverse = data.raw.recipe[forward], data.raw.recipe[back]
  if not (source and reverse and data.raw.item[target]) then return end
  local input, output = source.ingredients, reverse.results
  local amount = pipe_amount(input, "pipe")
  if not amount or amount ~= pipe_amount(output, "pipe") then return end
  if pipe_amount(input, target) or pipe_amount(output, target) then return end
  local inputs = api.prepare_changes(source, {{"replace", "pipe", target}})
  if inputs and api.replace_product(back, "item", "pipe", target) then source.ingredients = inputs end
end

function M.thermal(family)
  local solid, oil = family == steam.boilers, family == steam.oil
  local convert = not solid and bills.conversions()
  for tier, spec in ipairs(materials) do
    local name = family[solid and tier + 1 or tier]
    if spec.metal then M.replace(name, "steel-plate", spec.metal, spec.research) end
    if oil and tier == 1 then
      if not convert then M.replace(name, "pipe", spec.pipe) end
    elseif solid or tier > 1 then
      -- Heat exchanger II already has its aluminium gate via the boiler.
      local parent = spec.pipe_research
      if not solid and not oil and tier == 2 then parent = nil end
      M.add(name, spec.pipe, oil and 6 or 4, parent)
    end
  end
  if not convert then return end
  local stem = oil and "bob-oil-boiler-" or "bob-heat-exchanger-"
  for tier, spec in ipairs(materials) do
    local forward, back = bills.pair(family, tier)
    if oil then conversion_pipe(forward or family[tier], back, spec.pipe) end
    tech.add_recipe_unlocks(stem .. tier, forward and {forward, back} or {back}, true)
  end
end
return M

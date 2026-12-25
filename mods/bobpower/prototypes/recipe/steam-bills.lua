-- Each pair of conversions is keyed by the normal boiler's temperature tier.
-- The first heat exchanger and oil boiler already have a boiler as their
-- regular input, so their return recipes have no extra forward counterpart.
local steam = require("prototypes.steam-series")
local pipes = require("prototypes.heat-series")
local M = {}
local function item(name, count) return {type = "item", name = name, amount = count or 1} end
M.item = item

function M.recipe(name, inputs, seconds)
  return {type = "recipe", name = name, enabled = false, energy_required = seconds,
    ingredients = inputs, results = {item(name)}}
end

local function mark(letter, y)
  return {icon = "__bobplates__/graphics/icons/" .. letter .. ".png", icon_size = 28, scale = 0.5, shift = {-8, y}}
end
local function icon(heat, backward)
  local base = heat and not backward and "heat-boiler" or "boiler"
  local layers = {{icon = "__base__/graphics/icons/" .. base .. ".png", scale = 0.5}}
  if backward then layers[2] = mark(heat and "h" or "f", -8)
  else
    layers[2] = mark("b", -8)
    if not heat then layers[3] = mark("f", 8) end
  end
  return layers
end

function M.conversions()
  local setting = settings.startup["bobmods-plates-convert-recipes"]
  return mods.bobplates and setting and setting.value
end

-- Use the same ID construction in the unlock pass and in the material pass.
function M.pair(family, tier)
  local boiler, other = steam.boilers[tier + 1], family[tier]
  local forward = tier > 1 and (other .. "-from-boiler-" .. (tier + 1)) or nil
  local back = boiler .. "-from-" .. other:gsub("^bob%-", "")
  return forward, back
end

function M.thermal(family)
  local heat = family == steam.exchangers
  local basic, to_other, to_boiler = {}, {}, {}
  local convert = M.conversions()
  for tier, name in ipairs(family) do
    local boiler = steam.boilers[tier + 1]
    local function parts() return heat and item(pipes[tier].name, 4) or item("pipe", 2) end
    local inputs
    if tier == 1 then inputs = {item(boiler), parts()}
    else
      inputs = {item(family[tier - 1]), item("steel-plate", heat and 10 or 5)}
      if heat then inputs[3] = parts() end
    end
    local time = heat and tier == 1 and 3 or nil
    basic[tier] = M.recipe(name, inputs, time)
    if convert then
      local forward, back = M.pair(family, tier)
      if forward then
        local recipe = M.recipe(name, {item(boiler), parts()})
        recipe.name, recipe.icons = forward, icon(heat, false)
        recipe.subgroup = heat and "bob-energy-heat-exchanger-convert" or "bob-energy-oil-boiler-convert"
        recipe.localised_name, recipe.allow_as_intermediate = {"entity-name." .. name}, false
        to_other[#to_other + 1] = recipe
      end
      local recipe = M.recipe(boiler, {item(name)}, time)
      recipe.name, recipe.icons, recipe.subgroup = back, icon(heat, true), "bob-energy-boiler-convert"
      recipe.results[2], recipe.main_product = parts(), boiler
      recipe.localised_name, recipe.allow_as_intermediate = {"entity-name." .. boiler}, false
      to_boiler[tier] = recipe
    end
  end
  data:extend(basic)
  if convert then data:extend(to_other); data:extend(to_boiler) end
end
return M

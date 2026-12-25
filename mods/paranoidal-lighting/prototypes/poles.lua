-- Lighted poles (after Lighted Electric Poles + by Optera): a "lighted-<pole>" copy of every electric pole that
-- has copper wires and its own item, with a hidden lamp "lighted-<pole>-lamp" placed under it by control.lua.
-- The lamp keeps the energy use of a real lamp; an electric pole prototype has no energy consumption of its own.
local light_scale = settings.startup["lepp_light_size_factor"].value
local LIGHT_SIZE_LIMIT = 75 -- largest light radius the engine draws without artefacts
local POLE_WEIGHT = 40000 -- lamp 20 kg + pole 20 kg
local FALLBACK_TECHNOLOGY = "lamp"
local BADGE = {{
  icon = "__paranoidal-lighting__/graphics/icons/lighted-pole-badge.png",
  icon_size = 32,
  tint = {r = 1, g = 1, b = 1, a = 0.85},
}}
local EMPTY = {filename = "__core__/graphics/empty.png", priority = "high", width = 1, height = 1}

local function copy(prototype, name)
  local p = table.deepcopy(prototype)
  p.name = name
  if p.minable and p.minable.result then p.minable.result = name end
  if p.place_result then p.place_result = name end
  p.icon, p.icon_size, p.icons = nil, nil, nil
  return p
end

-- Icons of the prototype with the badge on top (nil if the prototype has no usable icon).
local function badged_icons(prototype)
  local icons
  if prototype.icons then
    icons = {}
    for _, v in pairs(prototype.icons) do
      local layer = table.deepcopy(v)
      layer.icon_size = layer.icon_size or prototype.icon_size
      icons[#icons + 1] = layer
    end
  elseif prototype.icon then
    icons = {{icon = prototype.icon, icon_size = prototype.icon_size, tint = {r = 1, g = 1, b = 1, a = 1}}}
  else
    return nil
  end
  icons[#icons + 1] = table.deepcopy(BADGE[1])
  return icons
end

-- Index both directions before extending data. Only the first recipe sets menu order,
-- but unlocking a multi-output recipe must unlock every pole it produces.
local function recipes_making(products)
  local first, outputs = {}, {}
  for name, recipe in pairs(data.raw.recipe) do
    if recipe.results then
      for _, result in pairs(recipe.results) do
        if type(result) == "table" and (not result.type or result.type == "item") and products[result.name] then
          first[result.name] = first[result.name] or recipe
          local list = outputs[name] or {}
          list[#list + 1] = result.name
          outputs[name] = list
        end
      end
    end
  end
  return first, outputs
end

-- Poles that get a lighted copy: item name -> pole prototype.
local sources = {}
local lighted = {} -- original pole entity name -> true
for _, item in pairs(data.raw.item) do
  local pole = item.place_result and data.raw["electric-pole"][item.place_result]
  if pole and pole.draw_copper_wires ~= false
    and pole.maximum_wire_distance and pole.maximum_wire_distance > 0
    and pole.minable and pole.minable.result == item.name then
    sources[item.name] = pole
    lighted[pole.name] = true
  end
end

if not next(sources) then return end
local sorting_recipes, recipe_lookup = recipes_making(sources)
local pole_names = {} -- original item name -> lighted name
local new_prototypes = {}
for _, item in pairs(data.raw.item) do
  local pole = sources[item.name]
  if pole then
    pole.fast_replaceable_group = pole.fast_replaceable_group or "electric-pole"
    local name = "lighted-" .. pole.name
    local localised_name = {"entity-name.lighted-pole", {"entity-name." .. pole.name}}

    local new_pole = copy(pole, name)
    new_pole.icons = badged_icons(pole) or table.deepcopy(BADGE)
    new_pole.localised_name = localised_name
    if new_pole.next_upgrade then
      new_pole.next_upgrade = lighted[new_pole.next_upgrade] and "lighted-" .. new_pole.next_upgrade or nil
    end

    pole_names[item.name] = name
    local new_item = copy(item, name)
    new_item.icons = badged_icons(item) or table.deepcopy(BADGE)
    new_item.localised_name = localised_name
    new_item.order = (item.order or "") .. "-0"
    new_item.weight = POLE_WEIGHT

    local lamp = copy(data.raw.lamp["small-lamp"], name .. "-lamp")
    lamp.icons = table.deepcopy(new_pole.icons)
    lamp.localised_name = localised_name
    lamp.minable = nil
    lamp.next_upgrade = nil
    lamp.flags = {"not-blueprintable", "not-deconstructable", "placeable-off-grid", "not-on-map"}
    lamp.selectable_in_game = false
    lamp.collision_box = {{-0.1, -0.1}, {0.1, 0.1}}
    lamp.selection_box = {{-0.4, -0.4}, {0.4, 0.4}}
    -- The pole owns placement. Its invisible helper must not block resources or ore regeneration.
    lamp.collision_mask = {layers = {}}
    lamp.picture_off = EMPTY
    lamp.picture_on = EMPTY
    local light_size, lamp_count = 40, 1 -- a small lamp
    lamp.energy_usage_per_tick = "5kW"
    if light_scale > 0 then
      -- A small pole (wire reach 7.5) lights like a small lamp; the radius grows with the square root of the reach.
      light_size = math.floor(math.sqrt(new_pole.maximum_wire_distance) * (40 / math.sqrt(7.5)) * light_scale + 0.5)
      light_size = math.max(1, math.min(light_size, LIGHT_SIZE_LIMIT))
      lamp_count = math.ceil(light_size / 40)
      lamp.energy_usage_per_tick = light_size * 0.125 .. "kW"
    end
    lamp.light = {intensity = 0.9, size = light_size, color = {r = 1.0, g = 1.0, b = 1.0}}
    lamp.light_when_colored = {intensity = 1, size = light_size * 0.15, color = {r = 1.0, g = 1.0, b = 1.0}}

    local recipe = {
      type = "recipe",
      name = name,
      enabled = false,
      ingredients = {
        {type = "item", name = item.name, amount = 1},
        {type = "item", name = "small-lamp", amount = lamp_count},
      },
      results = {{type = "item", name = name, amount = 1}},
    }
    -- Sort next to the first recipe of the original pole.
    local first = sorting_recipes[item.name]
    if first then
      recipe.subgroup = first.subgroup
      if first.order then recipe.order = first.order .. "-0" end
    end

    new_prototypes[#new_prototypes + 1] = new_pole
    new_prototypes[#new_prototypes + 1] = new_item
    new_prototypes[#new_prototypes + 1] = lamp
    new_prototypes[#new_prototypes + 1] = recipe
  end
end
data:extend(new_prototypes)

-- Unlock each lighted pole wherever its original is unlocked (once per technology).
local unlocked = {} -- original item -> last technology that unlocked its lighted copy
for _, tech in pairs(data.raw.technology) do
  local effects = tech.effects
  if effects then
    -- Freeze the original length: appended unlocks are not inputs to this pass.
    for i = 1, #effects do
      local effect = effects[i]
      local products = effect.type == "unlock-recipe" and recipe_lookup[effect.recipe]
      if products then
        for _, product in ipairs(products) do
          if unlocked[product] ~= tech then
            unlocked[product] = tech
            effects[#effects + 1] = {type = "unlock-recipe", recipe = pole_names[product]}
          end
        end
      end
    end
  end
end

-- Poles available without research (the small wooden pole) are unlocked with lamps.
local fallback = data.raw.technology[FALLBACK_TECHNOLOGY]
if fallback then
  fallback.effects = fallback.effects or {}
  for original, name in pairs(pole_names) do
    if not unlocked[original] then
      table.insert(fallback.effects, {type = "unlock-recipe", recipe = name})
    end
  end
end

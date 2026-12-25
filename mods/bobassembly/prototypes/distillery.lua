local water = settings.startup["bobmods-plates-purewater"]
if not (water and water.value and settings.startup["bobmods-assembly-distilleries"].value) then return end
local raw, base = data.raw, "bob-distillery"
local donor = raw.furnace[base] or raw["assembling-machine"][base]
local plates = bobmods.plates
if not (donor and raw.item[base] and raw.technology["bob-electrolysis-1"] and plates
    and plates.distillery_animation and plates.distillery_animation_flipped
    and plates.distillery_working_visualisations and plates.distillery_working_visualisations_flipped) then return end

-- The technology, recipe, item and machine advance as a single chain. The
-- first upgrade uses the unsuffixed item and the electrolysis research.
local grades = {
  {color = "red",    tint = {0.7, 0.2, 0.1}, ice = {0.45, 0.1, 0.05}, speed = 1.5, power = "163kW", count = 50},
  {color = "blue",   tint = {0.1, 0.5, 0.7}, ice = {0.05, 0.3, 0.45}, speed = 2.1, power = "205kW", count = 75},
  {color = "purple", tint = {0.7, 0.1, 0.7}, ice = {0.45, 0.05, 0.45}, speed = 2.8, power = "242kW", count = 100},
  {color = "green",  tint = {0.1, 0.7, 0.1}, ice = {0.05, 0.45, 0.05}, speed = 3.5, power = "270kW", count = 150},
}
local science = {"automation-science-pack", "logistic-science-pack", "chemical-science-pack",
  "production-science-pack", "utility-science-pack"}
local function color(rgb) return {r = rgb[1], g = rgb[2], b = rgb[3]} end
local function input(name, amount) return {type = "item", name = name, amount = amount} end
local function graphics(entity, grade, flipped)
  local field = flipped and "graphics_set_flipped" or "graphics_set"
  local view = entity[field] or {}
  local animate = flipped and plates.distillery_animation_flipped or plates.distillery_animation
  local work = flipped and plates.distillery_working_visualisations_flipped or plates.distillery_working_visualisations
  view.animation = animate(color(grade.tint))
  view.working_visualisations = work(grade.speed)
  if feature_flags.freezing and mods["space-age"] then
    local ice = flipped and plates.frozenpatch2 or plates.frozenpatch1
    if ice then view.frozen_patch = ice(color(grade.ice)) end
  end
  entity[field] = view
end
local prototypes, previous = {}, base
local function add(prototype) prototypes[#prototypes + 1] = prototype end
for index, grade in ipairs(grades) do
  local tier = index + 1
  local name = base .. "-" .. tier
  local icon = "distillery-" .. grade.color .. ".png"
  local item = table.deepcopy(raw.item[base])
  item.name, item.place_result = name, name
  item.icon, item.icons, item.icon_size = "__bobassembly__/graphics/icons/" .. icon, nil, 64
  item.localised_name, item.localised_description = nil, nil
  add(item)
  add({
    type = "recipe", name = name, energy_required = 3, enabled = false,
    ingredients = {input(previous, 1), input("steel-plate", 3), input("copper-plate", 3), input("pipe", 2)},
    results = {input(name, 1)},
  })
  local entity = table.deepcopy(donor)
  entity.name, entity.icon, entity.icons, entity.icon_size = name, item.icon, nil, 64
  entity.localised_name, entity.localised_description = nil, nil
  entity.minable = {mining_time = 0.2, result = name}
  entity.max_health = 150 + 50 * tier
  entity.crafting_speed, entity.energy_usage, entity.module_slots = grade.speed, grade.power, tier
  entity.next_upgrade = grades[index + 1] and base .. "-" .. (tier + 1) or nil
  if tier > 2 then
    entity.icons_positioning = {{inventory_index = defines.inventory.crafter_modules, shift = {0, 0.7},
      scale = 0.4, multi_row_initial_height_modifier = -0.3, max_icons_per_row = math.ceil(tier / 2)}}
  end
  if feature_flags.freezing then entity.heating_energy = "50kW" end
  graphics(entity, grade, false)
  graphics(entity, grade, true)
  add(entity)
  local packs = {}
  for i = 1, tier do packs[i] = {science[i], 1} end
  add({
    type = "technology", name = name, icon = "__bobassembly__/graphics/icons/technology/" .. icon, icon_size = 128,
    prerequisites = tier == 2 and {"bob-electrolysis-1", "steel-processing", science[2]} or {previous, science[tier]},
    effects = {{type = "unlock-recipe", recipe = name}}, order = "d-f-" .. tier,
    unit = {count = grade.count, ingredients = packs, time = 30},
  })
  previous = name
end
data:extend(prototypes)

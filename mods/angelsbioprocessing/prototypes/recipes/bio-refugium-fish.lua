local AF = angelsmods.functions
local species = require("prototypes.fish-families")
local recipes = {}
local fish, breeding, press = "angels-bio-fish", "angels-bio-fish-breeding", "angels-bio-processor-press-fish"
local tank = "angels-bio-refugium-fish"
local fresh, dirty = "angels-liquid-fish-atmosphere", "angels-liquid-polluted-fish-atmosphere"
local nutrients, meat = "angels-liquid-nutrient-pulp", "angels-bio-raw-meat"
local raw_oil, oil, pulp = "angels-liquid-raw-fish-oil", "angels-liquid-fish-oil", "angels-fish-pulp"
local mineral, fermentation = "angels-liquid-mineral-oil", "angels-liquid-fermentation-raw"

local function item(name, amount) return {type = "item", name = name, amount = amount} end
local function fluid(name, amount) return {type = "fluid", name = name, amount = amount} end
local function recipe(name, category, group, order, time, inputs, outputs)
  local result = {
    type = "recipe", name = name, categories = {category}, subgroup = group, order = order,
    enabled = false, auto_recycle = false, energy_required = time, ingredients = inputs, results = outputs,
  }
  recipes[#recipes + 1] = result
  return result
end

local clean = recipe(fresh, "chemistry", fish, "b", 15,
  {fluid("water", 50), fluid("angels-water-saline", 50)}, {fluid(fresh, 100)})
clean.main_product = fresh
clean.icons = AF.create_liquid_recipe_icon(nil, {{194, 227, 91}, {184, 239, 0}, {156, 207, 0}})
clean.crafting_machine_tint = AF.get_recipe_tints({fresh, "water", "angels-water-saline", fresh})
local polluted = recipe(dirty .. "-raw-meat", "angels-liquifying", breeding, "b", 15,
  {fluid(fresh, 100), item(meat, 25)}, {fluid(dirty, 100)})
polluted.main_product, polluted.localised_name = dirty, {"fluid-name." .. dirty}
polluted.icons = AF.create_liquid_recipe_icon(nil, {{194, 227, 91}, {241, 50, 238}, {241, 50, 238}})
polluted.crafting_machine_tint = AF.get_fluid_recipe_tint(dirty)

local function stock(row, count)
  local inputs = {}
  if count == 2 and row.feed then inputs[1] = item(row.feed, 2) end
  inputs[#inputs + 1] = {type = "item", name = row.item, amount = count, ignored_by_stats = count}
  inputs[#inputs + 1] = fluid(nutrients, 20)
  inputs[#inputs + 1] = fluid(fresh, 100)
  return inputs
end

-- A second fish of the same kind is not necessarily the same output:
-- separate rolls, tooltip visibility and catalyst accounting are significant.
local function returned(row, count, extra, probability)
  local product = item(row.item, count)
  product.ignored_by_productivity, product.ignored_by_stats = count, count
  if extra then product.show_details_in_recipe_tooltip = false end
  product.independent_probability = probability
  return product
end
for _, row in ipairs(species) do
  local outputs
  if row.id == 0 then
    outputs = {returned(row, 2), returned(row, 1, true, 0.75), returned(row, 1, true, 0.5)}
  else
    -- Preserve the upstream Santa ray here; Beta 8 applies its own 85% roll after OV.
    outputs = {returned(row, 3), returned(row, 1, true, row.id ~= 3 and 0.85 or nil)}
  end
  outputs[#outputs + 1] = fluid(dirty, 100)
  local keep = recipe("angels-fish-keeping-" .. row.id, tank, fish, "a" .. row.order, 30, stock(row, 4), outputs)
  keep.icon, keep.icon_size = row.icon, row.size
end

for _, row in ipairs(species) do
  local offspring = {
    type = "item", name = row.item, amount_min = row.id == 0 and 2 or 5, amount_max = row.id == 0 and 4 or 10,
    ignored_by_productivity = 2, ignored_by_stats = 2,
  }
  local breed = recipe(row.breeding, tank, breeding, "a" .. row.order, 60,
    stock(row, 2), {offspring, fluid(dirty, 100)})
  breed.localised_name = {"recipe-name." .. row.breeding}
  breed.hide_from_signal_gui, breed.main_product, breed.allow_productivity = true, row.item, true
  breed.icons = {
    {icon = "__angelsbioprocessinggraphics__/graphics/icons/breeding.png", icon_size = 32},
    {icon = row.icon, icon_size = row.size},
  }
end
for _, row in ipairs(species) do
  local product = item(meat, row.meat)
  if row.id == 0 then product.independent_probability = 0.5 end
  local butcher = recipe("angels-fish-butchery-" .. row.id, "angels-bio-butchery", "angels-bio-fish-butchery",
    "a" .. row.order, 7.5, {item(row.item, 1)}, {product})
  butcher.localised_name = {"recipe-name.angels-butchering", {"item-name." .. row.item}}
  butcher.icons = AF.create_solid_recipe_icon({row.item}, meat)
end
for _, row in ipairs(species) do
  local order = "a[oil-extraction]-" .. row.order .. "[fish-" .. row.id .. "]"
  local extraction = recipe("angels-fish-pressing-" .. row.id, "angels-bio-pressing", press, order, row.time,
    {item(row.item, 1)}, {fluid(raw_oil, row.oil), item(pulp, row.pulp)})
  extraction.localised_name, extraction.main_product = {"fluid-name." .. raw_oil}, raw_oil
  extraction.icons = AF.create_viscous_liquid_recipe_icon(nil,
    {{200, 113, 48}, {200, 113, 48}, {241, 155, 57, 0.8}, {241, 155, 57, 0.8}}, {row.item})
  extraction.icon_size = 32
end
local extract = recipe("angels-fish-pulp-nutrients", "angels-nutrient-extractor", press, "c[nutrient-extraction]", 2,
  {item(pulp, 5)}, {fluid(nutrients, 20)})
extract.localised_name = {"fluid-name." .. nutrients}
extract.icons = AF.create_viscous_liquid_recipe_icon(nil, {{214, 135, 10}, nil, {239, 168, 44}}, {pulp})

local function filter(tier, kind, category, order, amount, byproduct)
  local input = item("angels-filter-" .. kind, 1)
  local output = item(byproduct, 1)
  output.ignored_by_productivity = 1
  if kind == "ceramic" then input.ignored_by_stats = 1 else output.ignored_by_stats = 1 end
  local result = recipe(raw_oil .. "-filtering-" .. tier, category, press, "b[oil-processing]-" .. order, 8,
    {fluid(raw_oil, 150), fluid("angels-thermal-water", 50), input},
    {fluid(oil, amount), fluid(mineral, 200 - amount), output})
  result.icons = AF.create_viscous_liquid_filtering_recipe_icon(kind,
    {{200, 113, 48}, {191, 155, 37}, {241, 155, 57, 0.8}, {244, 191, 15, 0.8}})
  result.icon_size = 32
end
filter(1, "coal", "angels-filtering", "b", 100, "angels-filter-frame")
filter(2, "ceramic", "angels-filtering-2", "c", 125, "angels-filter-ceramic-used")
local function refine(name, order, amount, byproduct)
  local result = recipe(name, "oil-processing", press, "b[oil-processing]-" .. order, 4,
    {fluid(oil, 100)}, {fluid(fermentation, amount), fluid(byproduct, 100 - amount)})
  result.icons = AF.create_liquid_recipe_icon({fermentation, byproduct}, {{244, 191, 15}, {214, 168, 29}, {191, 155, 37}})
end
refine("angels-liquid-fish-oil-refining", "d", 40, "lubricant")
refine("angels-advanced-liquid-fish-oil-refining", "e", 75, mineral)

local splinter = "angels-crystal-splinter-raw"
for tier, suffix in ipairs({"a", "b"}) do
  local inputs, output = {fluid(dirty, 50)}, item(splinter, 1)
  if tier == 1 then output.independent_probability = 0.4 else inputs[2] = item("angels-crystal-seed", 1) end
  local grow = recipe("angels-crystal-splinter-crystalization-" .. tier, "angels-crystallizing",
    "angels-bio-biter-processing-crystal-splinter", "a[crystalization]-" .. suffix, 8, inputs, {output})
  grow.localised_name = {"item-name." .. splinter}
  grow.icons = AF.add_number_icon_layer(AF.get_object_icons(splinter), tier, angelsmods.bioprocessing.number_tint)
end
data:extend(recipes)

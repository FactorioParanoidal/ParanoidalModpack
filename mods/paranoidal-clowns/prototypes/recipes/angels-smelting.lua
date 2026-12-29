local AF = angelsmods.functions
local parts = require("prototypes.recipes.parts")
local recipe, item, fluid = parts.recipe, parts.item, parts.fluid
local products = angelsmods.trigger.smelting_products
products.iron.plate = true
products.iron.ingot = true
products.manganese.ingot = true

local recipes = {}
local function melt(name, metal, number, order, ingredients, amount, icon)
  local product = "angels-liquid-molten-" .. metal
  local group = metal == "brass" and "angels-alloys-casting" or "angels-" .. metal .. "-casting"
  local category = metal == "steel" and "angels-induction-smelting-2" or "angels-induction-smelting"
  recipes[#recipes + 1] = recipe(name, category, group, 4, order, {
    localised_name = {"fluid-name." .. product}, ingredients = ingredients, results = {fluid(product, amount)},
    icons = AF.add_number_icon_layer(icon or AF.get_object_icons(product), number, angelsmods.smelting.number_tint),
    crafting_machine_tint = AF.get_fluid_recipe_tint(product),
  })
end

melt("molten-iron-smelting-6", "iron", 6, "i[liquid-molten-iron]-f", {
  item("angels-ingot-iron", 12), item("clowns-ingot-magnesium", 12), item("angels-ingot-manganese", 12),
}, 360)

-- Steel is a separate magnesium sink; its order intentionally uses the iron key.
if not (mods["bobplates"] or (mods["angelsindustries"] and angelsmods.industries.overhaul)) then
  melt("molten-steel-smelting-c2", "steel", 2, "i[liquid-molten-iron]-b", {
    item("angels-ingot-steel", 12), item("clowns-ingot-magnesium", 12), item("clowns-solid-white-phosphorus", 12),
  }, 360)
end

if products.aluminium.plate then
  melt("molten-aluminium-smelting-4", "aluminium", 4, "i[liquid-molten-aluminium]-c", {
    item("angels-ingot-aluminium", 12), item("clowns-ingot-magnesium", 12),
  }, 240)
  if products.zinc.plate then
    melt("molten-aluminium-smelting-5", "aluminium", 5, "i[liquid-molten-aluminium]-e", {
      item("angels-ingot-aluminium", 12), item("clowns-ingot-magnesium", 12), item("angels-ingot-zinc", 12),
    }, 360)
  end
end

if products.brass.plate then
  melt("angels-brass-smelting-4", "brass", 4, "b[brass]-a[liquid-molten-brass]-d", {
    item("angels-ingot-copper", 18), item("angels-ingot-zinc", 12), item("clowns-solid-white-phosphorus", 6),
  }, 360, {{icon = "__angelssmeltinggraphics__/graphics/icons/molten-brass.png", icon_size = 64, icon_mipmaps = 4, scale = 0.5}})
end

-- The sponge gets its number later in prototypes.overrides, the ingot here.
if products.titanium.plate then
  recipes[#recipes + 1] = recipe("angels-sponge-magnesium-titanium-smelting", "angels-chemical-smelting", "angels-titanium", 6, "ea", {
    localised_name = {"item-name.angels-sponge-titanium"}, main_product = "angels-sponge-titanium", icon_size = 32,
    ingredients = {fluid("angels-liquid-titanium-tetrachloride", 90), item("angels-solid-sodium", 8)},
    results = {item("angels-sponge-titanium", 24), item("angels-solid-salt", 8)},
  })
  recipes[#recipes + 1] = recipe("angels-pellet-magnesium-titanium-smelting", "angels-chemical-smelting", "angels-titanium", 6, "f[ingot-titanium]-c", {
    localised_name = {"item-name.angels-ingot-titanium"}, main_product = "angels-ingot-titanium",
    ingredients = {item("angels-pellet-titanium", 8), item("clowns-ingot-magnesium", 6)},
    results = {item("angels-ingot-titanium", 24), item("clowns-magnesium-ore", 6)},
    icons = AF.add_number_icon_layer(AF.get_object_icons("angels-ingot-titanium"), 3, angelsmods.smelting.number_tint),
    crafting_machine_tint = AF.get_fluid_recipe_tint("angels-ingot-titanium"),
  })
end

data:extend(recipes)

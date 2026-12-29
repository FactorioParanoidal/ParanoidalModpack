if bobmods.plates and settings.startup["bobmods-revamp-hardmode"].value == true then
  local powder = require("prototypes.powder")()
  local function electrolyse(id, input, water, hydrogen)
    local name = "bob-" .. id
    return {
      type = "recipe", name = name, icon = "__bobrevamp__/graphics/icons/" .. id .. ".png", icon_size = 32,
      subgroup = "bob-fluid-electrolysis", order = "b[fluid-chemistry]-b[" .. id .. "]",
      categories = {"bob-electrolysis"}, enabled = false, auto_recycle = false, energy_required = 1,
      ingredients = {{type = "item", name = input, amount = 1}, {type = "fluid", name = "water", amount = water}},
      main_product = name, allow_decomposition = false,
      results = {{type = "item", name = name, amount = 1}, {type = "fluid", name = "bob-hydrogen", amount = hydrogen}},
    }
  end

  data:extend({
    {
      type = "fluid",
      name = "bob-carbon-dioxide",
      icon = "__bobrevamp__/graphics/icons/carbon-dioxide.png",
      icon_size = 64,
      subgroup = "fluid",
      order = "a[fluid]-g[carbon-dioxide]",
      default_temperature = 15,
      max_temperature = 100,
      gas_temperature = -56.6,
      heat_capacity = "1kJ",
      base_color = { r = 0.5, g = 0.0, b = 0.0 },
      flow_color = { r = 0.0, g = 0.0, b = 0.0 },
    },

    {
      type = "item",
      name = "bob-limestone",
      icon = "__bobrevamp__/graphics/icons/limestone.png",
      icon_size = 64,
      subgroup = "bob-resource-chemical",
      order = "f[limestone]",
      stack_size = 100,
      drop_sound = {
        filename = "__base__/sound/item/resource-inventory-move.ogg",
        volume = 0.8,
      },
      inventory_move_sound = {
        filename = "__base__/sound/item/resource-inventory-move.ogg",
        volume = 0.8,
      },
      pick_sound = {
        filename = "__base__/sound/item/resource-inventory-pickup.ogg",
        volume = 0.6,
      },
      weight = 1000,
    },
    powder("sodium-chlorate", 32, 200, 500),
    powder("sodium-perchlorate", 32, 200, 500),

    {
      type = "recipe",
      name = "bob-limestone",
      icon = "__bobrevamp__/graphics/icons/limestone.png",
      icon_size = 64,
      subgroup = "bob-resource-chemical",
      order = "f[limestone]",
      categories = {"chemistry"},
      energy_required = 2,
      enabled = false,
      auto_recycle = false,
      ingredients = {
        { type = "item", name = "stone", amount = 1 },
      },
      results = {
        { type = "item", name = "bob-limestone", amount = 1 },
        { type = "fluid", name = "bob-carbon-dioxide", amount = 25, ignored_by_productivity = 25 },
      },
      main_product = "bob-limestone",
      crafting_machine_tint = {
        primary = { r = 0.7, g = 0.5, b = 0.3, a = 0.000 },
        secondary = { r = 0.7, g = 0.7, b = 0.7, a = 0.000 },
        tertiary = { r = 0.8, g = 0.4, b = 0.4, a = 0.000 },
      },
      emissions_multiplier = 0.2,
      allow_productivity = true,
    },

    electrolyse("sodium-chlorate", "bob-salt", 30, 60),
    electrolyse("sodium-perchlorate", "bob-sodium-chlorate", 10, 20),
    {
      type = "recipe",
      name = "bob-carbon-dioxide",
      categories = {"chemistry"},
      subgroup = "fluid-recipes",
      enabled = false,
      energy_required = 1,
      main_product = "bob-carbon-dioxide",
      ingredients = {
        { type = "item", name = "carbon", amount = 1 },
        { type = "fluid", name = "bob-oxygen", amount = 25 },
      },
      results = {
        { type = "fluid", name = "bob-carbon-dioxide", amount = 25 },
      },
    },
    {
      type = "recipe",
      name = "bob-carbon-dioxide-oil-processing",
      icon = "__bobrevamp__/graphics/icons/carbon-dioxide-oil-processing.png",
      icon_size = 64,
      subgroup = "fluid-recipes",
      order = "a[oil-processing]-c[carbon-dioxide-oil-processing]",
      categories = {"oil-processing"},
      enabled = false,
      energy_required = 5,
      ingredients = {
        { type = "fluid", name = "bob-carbon-dioxide", amount = 50 },
        { type = "fluid", name = "crude-oil", amount = 100 },
      },
      results = {
        { type = "fluid", name = "heavy-oil", amount = 60 },
        { type = "fluid", name = "light-oil", amount = 40 },
        { type = "fluid", name = "petroleum-gas", amount = 25 },
      },
      allow_decomposition = false,
      allow_productivity = true,
    },
  })

  -- The hard route replaces the water/hydrogen pair with a sodium salt
  -- loop. Keep the existing lithium yield, recipe category and flags.
  local api, routes = bobmods.lib.recipe, require("prototypes.routes")
  local cell = data.raw.recipe["bob-lithium-perchlorate"]
  if cell and routes.contains(cell.ingredients, "fluid", "water") and routes.contains(cell.results, "fluid", "bob-hydrogen")
      and routes.contains(cell.ingredients, "item", "bob-lithium-chloride") and routes.produces(cell.name, "item")
      and data.raw.item["bob-salt"] then
    local bill = api.prepare_changes(cell, {{"remove", "water", "fluid"},
      {"new", {type = "item", name = "bob-sodium-perchlorate", amount = 1}}})
    if bill then
      local results = {}
      for _, row in ipairs(cell.results) do
        if row.type ~= "fluid" or row.name ~= "bob-hydrogen" then results[#results + 1] = row end
      end
      bobmods.lib.item.add_new(results, {type = "item", name = "bob-salt", amount = 1})
      cell.ingredients, cell.results = bill, results
    end
  end
  if bobmods.plates.make_void_fluid_recipe then bobmods.plates.make_void_fluid_recipe("bob-carbon-dioxide", 25, 10) end
  if data.raw.recipe.concrete then
    if data.raw.item["bob-quartz"] then api.replace_ingredient("concrete", "iron-ore", "bob-quartz", "item") end
    if api.replace_ingredient("concrete", "stone-brick", "bob-limestone", "item") then
      bobmods.lib.tech.add_prerequisite("concrete", "bob-chemical-processing-2")
    end
  end
end

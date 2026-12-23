local raw, api, tech = data.raw, bobmods.lib.recipe, bobmods.lib.tech
local routes = require("prototypes.routes")
local active = routes.active
if raw.fluid["bob-carbon-dioxide"] then bobmods.lib.create_gas_bottle(raw.fluid["bob-carbon-dioxide"]) end
if not (bobmods.plates and settings.startup["bobmods-revamp-hardmode"].value) then return end

local chemistry = "bob-chemical-processing-2"
if active(chemistry) and routes.produces("bob-limestone", "item") then
  tech.add_recipe_unlock(chemistry, "bob-limestone")
  local calcium = raw.recipe["bob-calcium-chloride"]
  local bill = api.prepare_changes(calcium, {
    {"replace", "stone", "bob-limestone"},
    {"set", {type = "fluid", name = "bob-hydrogen-chloride", amount = 25}},
  })
  if bill and raw.fluid["bob-hydrogen"] and routes.produces(calcium.name, "item") then
    calcium.ingredients, calcium.main_product = bill, calcium.name
    routes.add_byproduct(calcium, {type = "fluid", name = "bob-hydrogen", amount = 10, ignored_by_productivity = 10})
  end
  local switched = false
  for _, name in ipairs({"bob-cobalt-oxide", "bob-cobalt-oxide-from-copper"}) do
    if raw.recipe[name] and api.replace_ingredient(name, "stone", "bob-limestone", "item") then switched = true end
  end
  if switched then tech.replace_prerequisite("bob-cobalt-processing", "bob-chemical-processing-1", chemistry) end
end
if raw.recipe["bob-petroleum-gas-cracking"] then
  api.set_ingredient("bob-petroleum-gas-cracking", {type = "fluid", name = "water", amount = 20})
end
local lithium = mods["space-age"] and "lithium-processing" or "bob-lithium-processing"
local salts = {"bob-sodium-chlorate", "bob-sodium-perchlorate"}
if active(lithium) and tech.add_recipe_unlocks(lithium, salts, true) and raw.fluid["bob-pure-water"] then
  for _, name in ipairs(salts) do api.replace_ingredient(name, "water", "bob-pure-water", "fluid") end
end
if active(chemistry) and routes.produces("bob-carbon-dioxide", "fluid") then
  tech.add_recipe_unlock(chemistry, "bob-carbon-dioxide")
  if raw.recipe["bob-carbon-dioxide-oil-processing"] and active("advanced-oil-processing") then
    tech.add_recipe_unlock("advanced-oil-processing", "bob-carbon-dioxide-oil-processing")
    tech.add_prerequisite("advanced-oil-processing", chemistry)
  end
end

-- Peroxide moves to both early owners. Prepare each acid separately: one
-- missing integration must not remove the remaining hydrazine unlock.
local peroxide = "bob-hydrogen-peroxide"
if routes.produces(peroxide, "fluid") then
  local all = true
  for _, row in ipairs({{"sulfur-processing", "bob-sulfuric-acid-2"}, {"bob-nitrogen-processing", "bob-nitric-acid"}}) do
    local owner, name = row[1], row[2]
    if active(owner) then
      tech.add_recipe_unlock(owner, peroxide)
      if raw.recipe[name] then api.replace_ingredient(name, "water", peroxide, "fluid") end
    else all = false end
  end
  if all and raw.technology["bob-hydrazine"] then tech.remove_recipe_unlock("bob-hydrazine", peroxide) end
end

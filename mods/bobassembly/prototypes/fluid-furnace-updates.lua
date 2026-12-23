local K = require("prototypes.upgrade-kit")
if not K.option("oilfurnaces") then return end
local api, raw = bobmods.lib.recipe, data.raw
local convert = settings.startup["bobmods-plates-convert-recipes"]
local function upgrade(name, reverse)
  local recipe = raw.recipe[name]
  if not (recipe and raw.item["bob-steel-pipe"]) then return end
  local bill = api.prepare_changes(recipe, {{"replace", "pipe", "bob-steel-pipe"}})
  if not bill then return end
  if convert and convert.value and raw.recipe[reverse] then
    -- Preserve the donor's return quantity, exclusions and product order.
    if not api.replace_product(reverse, "item", "pipe", "bob-steel-pipe") then return end
  end
  recipe.ingredients = bill
end
upgrade("bob-fluid-furnace", "steel-furnace-from-fluid-furnace")
for _, kind in ipairs({"mixing", "chemical"}) do
  local name = "bob-fluid-" .. kind .. "-furnace"
  if raw.recipe[name] then
    upgrade(name, "steel-" .. kind .. "-furnace-from-fluid-" .. kind .. "-furnace")
    K.limit(name, 4)
  end
end
-- The mixing conversion swaps the furnace body only. The chemical pair
-- separately adds and returns the five pipes for the reagent connection.
if convert and convert.value then
  upgrade("bob-fluid-chemical-furnace-from-fluid-furnace", "bob-fluid-furnace-from-fluid-chemical-furnace")
end

local raw, api, tech = data.raw, bobmods.lib.recipe, bobmods.lib.tech
local function substitute(name, old, new)
  return raw.recipe[name] and raw.item[new] and api.replace_ingredient(name, old, new, "item")
end
substitute("bob-electrolyser", "electronic-circuit", "bob-basic-circuit-board")
for _, name in ipairs({"bob-electrolyser", "bob-air-pump", "bob-water-pump", "bob-void-pump", "bob-distillery"}) do
  substitute(name, "pipe", "bob-copper-pipe")
end
for _, material in ipairs({"steel", "electric"}) do
  substitute("bob-" .. material .. "-chemical-furnace", "pipe", "bob-steel-pipe")
end
for tier, pipe in ipairs({"bob-bronze-pipe", "bob-aluminium-pipe"}) do
  substitute("bob-air-pump-" .. (tier + 1), "pipe", pipe)
  if substitute("bob-water-pump-" .. (tier + 1), "pipe", pipe) and tier == 2 then
    tech.add_prerequisite("bob-water-bore-3", "bob-aluminium-processing")
  end
end

if not settings.startup["bobmods-plates-convert-recipes"].value then return end
-- Change both directions together. A modded conversion may use a different
-- amount, return metadata, or no longer dismantle into pipes at all.
local function change_pipes(forward, reverse)
  local source, target = raw.recipe[forward], raw.recipe[reverse]
  if not (source and target and raw.item["bob-steel-pipe"]) then return end
  local bill = api.prepare_changes(source, {{"replace", "pipe", "bob-steel-pipe"}})
  if bill and api.replace_product(reverse, "item", "pipe", "bob-steel-pipe") then source.ingredients = bill end
end
for _, family in ipairs({"chemical", "mixing"}) do
  for _, tier in ipairs({"stone", "steel", "electric"}) do
    local base, variant = tier .. "-furnace", tier .. "-" .. family .. "-furnace"
    local forward = "bob-" .. variant .. "-from-" .. base
    local reverse = "bob-" .. base .. "-from-" .. variant
    if family == "chemical" and tier ~= "stone" then change_pipes(forward, reverse) end
    local owner = "bob-" .. variant
    if tier == "stone" then owner = family == "chemical" and "bob-chemical-processing-1" or "bob-alloy-processing" end
    tech.add_recipe_unlocks(owner, {forward, reverse})
  end
end

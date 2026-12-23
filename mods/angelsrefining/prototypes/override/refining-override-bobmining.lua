if not mods.bobmining then return end
local OV, raw = angelsmods.functions.OV, data.raw
-- Bob currently registers four wells. Older/add-on families can provide
-- number five. Do not enqueue edits for missing tiers, or rely on a hidden
-- technology alone to disable a recipe enabled by another provider.
local items, technologies, recipes = {}, {}, {}
for tier = 1, 5 do
  local name = "bob-water-miner-" .. tier
  if raw.item[name] then items[#items + 1] = name end
  if raw.technology[name] then technologies[#technologies + 1] = name end
  if raw.recipe[name] then recipes[#recipes + 1] = name end
end
if items[1] then angelsmods.functions.hide(items) end
if technologies[1] then OV.disable_technology(technologies) end
if recipes[1] then OV.disable_recipe(recipes) end

local OV, raw = angelsmods.functions.OV, data.raw
-- These are recipe IDs, not Bob's ore order. A missing stone leaves a hole
-- in the six slots rather than changing the products of later recipes.
local slots = {{"sapphire", "b"}, {"topaz", "e"}, {"ruby", "a"}, {"emerald", "c"}, {"amethyst", "d"}, {"diamond", "f"}}
local cut, crystal, disabled, hidden = {}, {}, {}, {}
for i, spec in ipairs(slots) do
  local stem = "bob-" .. spec[1]
  local gem, ore, recipe = stem .. "-3", stem .. "-ore", "angels-ore7-crystallization-" .. i
  if mods.bobplates and raw.item[gem] and raw.recipe[gem] then
    cut[#cut + 1] = {name = gem, results = {{type = "item", name = gem, amount = 1}}}
  end
  if raw.recipe[recipe] then
    if mods.bobplates and raw.item[ore] then
      raw.item[ore].order = spec[2]
      crystal[#crystal + 1] = {
        name = recipe, order = spec[2], results = {{"!!"}, {type = "item", name = ore, amount = 1}},
        icons = angelsmods.functions.create_liquid_recipe_icon({ore}, {{184, 231, 43}, {80, 172, 33}, {55, 126, 17}}),
        localised_name = {"recipe-name." .. recipe, {"item-name." .. ore}},
      }
    else
      disabled[#disabled + 1] = recipe
    end
  end
  if not mods.bobplates and mods.bobores and raw.item[ore] then hidden[#hidden + 1] = ore end
end
if cut[1] then OV.patch_recipes(cut) end
if crystal[1] then OV.patch_recipes(crystal) end
if disabled[1] then OV.disable_recipe(disabled) end
if hidden[1] then angelsmods.functions.hide(hidden) end

if not mods["aai-industry"] then return end
local recipes, items, api = data.raw.recipe, data.raw.item, bobmods.lib.recipe
local circuit, wood = recipes["electronic-circuit"], recipes["electronic-circuit-wood"]
local function consumes(recipe, name)
  for _, row in ipairs(recipe and recipe.ingredients or {}) do
    if (row.type or "item") == "item" and (row.name or row[1]) == name then return true end
  end
end

if mods.bobgreenhouse then
  if consumes(circuit, "stone-tablet") then api.remove_ingredient(circuit.name, "stone-tablet", "item") end
  if recipes["stone-tablet"] then api.hide("stone-tablet") end
  if items["stone-tablet"] then bobmods.lib.item.hide("stone-tablet") end
  if wood then api.hide(wood.name) end
  return
end

-- Only remove the old board if AAI actually installed its replacement.
-- Another mod may have provided a different circuit instead of the variant.
if consumes(circuit, "stone-tablet") and consumes(circuit, "bob-wooden-board") then
  api.remove_ingredient(circuit.name, "bob-wooden-board", "item")
end
if items["stone-tablet"] and recipes["stone-tablet"] and not recipes["stone-tablet"].hidden then
  for _, pair in ipairs({{"bob-basic-circuit-board", "bob-wooden-board"}, {"bob-phenolic-board", "wood"}}) do
    local name = pair[1]
    if recipes[name] and api.replace_ingredient(name, pair[2], "stone-tablet", "item") and mods.recycler then
      api.update_recycling_recipe_single(name)
    end
  end
end
if wood and not wood.hidden then
  -- With the Bob donor AAI adds raw wood alongside its wooden board. On
  -- other donors that wood can be the only substrate and must stay.
  if consumes(wood, "bob-wooden-board") then api.remove_ingredient(wood.name, "wood", "item") end
  if items["bob-solder"] then api.add_new_ingredient(wood.name, {type = "item", name = "bob-solder", amount = 1}) end
end

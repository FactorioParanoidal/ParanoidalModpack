require("__zzzparanoidal__.paralib")
-- Убираем только четыре семейства рецептов для трёх видов. Сами капсулы
-- и прототипы рыб нужны в старых сохранениях. Луч Санты (3) остаётся.
local tech, recipe = paralib.bobmods.lib.tech, paralib.bobmods.lib.recipe
for _, row in ipairs({
  {"angels-bio-refugium-fish-1", "angels-fish-keeping-"},
  {"angels-bio-refugium-fish-2", "angels-alien-fish-", "-raw"},
  {"angels-bio-refugium-butchery-1", "angels-fish-butchery-"},
  {"angels-bio-pressing-fish-1", "angels-fish-pressing-"},
}) do
  for id = 0, 2 do
    local name = row[2] .. id .. (row[3] or "")
    tech.remove_recipe_unlock(row[1], name)
    if data.raw.recipe[name] then recipe.hide(name) end
  end
end

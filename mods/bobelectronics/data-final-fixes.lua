if not mods["aai-industry"] then return end
local tech, technologies, recipes = bobmods.lib.tech, data.raw.technology, data.raw.recipe
local owner = technologies["bob-electronics"]
-- AAI's technology pass can run after Bob's updates. Move only the two
-- circuit unlocks, not the other recipes attached to either technology.
for _, name in ipairs({"electronic-circuit", "electronic-circuit-wood"}) do
  local recipe = recipes[name]
  if recipe and not recipe.hidden and owner and not owner.hidden and owner.enabled ~= false then
    if technologies.electronics then tech.transfer_recipe_unlocks("electronics", owner.name, {name}) end
    tech.add_recipe_unlock(owner.name, name)
  elseif technologies.electronics and (not recipe or recipe.hidden) then
    tech.remove_recipe_unlock("electronics", name)
  end
end
if mods.bobgreenhouse and technologies.electronics then tech.remove_recipe_unlock("electronics", "stone-tablet") end

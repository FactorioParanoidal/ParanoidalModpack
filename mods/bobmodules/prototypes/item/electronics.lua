local catalog = require("prototypes.recipe.families")
local items = {}
local function sound(material, action, volume, speed)
  return {filename = "__base__/sound/item/" .. material .. "-inventory-" .. action .. ".ogg", volume = volume, speed = speed}
end
local function part(name, row, order, stack, weight, material, move, pick, speed)
  items[#items + 1] = {
    type = "item", name = name, icon = "__bobmodules__/graphics/icons/" .. name:sub(5) .. ".png", icon_size = 64,
    subgroup = "bob-module-intermediates-" .. row, order = order, stack_size = stack, weight = weight,
    drop_sound = sound(material, "move", move, speed),
    inventory_move_sound = sound(material, "move", move, speed),
    pick_sound = sound(material, "pickup", pick, speed),
  }
end
local function processor(family, column, grade)
  local name = family.processors[grade]
  local order = "c-c" .. column .. "[" .. family.processors[1] .. "-" .. grade .. "]"
  part(name, grade + 1, order, 100, 5000 * 2 ^ (grade - 1), "electric-small", 1, 0.7)
end

-- Keep registration order as well as the visible row and column. The first
-- grade has an unnumbered ID, but the ordering key still ends in -1.
part("bob-module-case", 1, "c-0[bob-module-case]", 100, 2000, "metal-small", 0.8, 0.8)
part("bob-module-circuit-board", 1, "c-b4[bob-module-circuit-board]", 200, 5000, "wood", 0.7, 0.8, 0.85)
for i, family in ipairs(catalog.families) do
  if family.key ~= "quality" then processor(family, i + 3, 1) end
end
part("bob-module-contact", 1, "c-1[bob-module-contact]", 200, 500, "metal-small", 0.8, 0.8)
for grade, name in ipairs(catalog.boards) do
  local order = "c-b" .. (4 + grade) .. "[" .. catalog.boards[1] .. "-" .. grade .. "]"
  local first = grade == 1
  part(name, grade + 1, order, 200, 2500 * 2 ^ (grade - 1), "wood",
    first and 0.7 or 0.85, first and 0.8 or 0.85, first and 0.85 or 1.6)
end
for i, family in ipairs(catalog.families) do
  for grade = family.key == "quality" and 1 or 2, 3 do processor(family, i + 3, grade) end
end
data:extend(items)

-- Each grade points to its immediate predecessor, not a fixed numerical step.
-- The first grade has two sources; the final grade uses the vanilla item.
local grades = {}
for i, percent in ipairs({20, 35, 45, 55, 65, 70, 75, 80}) do
  local previous = grades[i - 1]
  grades[i] = {
    item = percent == 80 and "uranium-235" or percent .. "pc-uranium",
    icon = "__paranoidal-clowns__/graphics/nuclear/icons/" .. percent .. "%",
    ingredient = previous and previous.item,
    recipe = "clowns-centrifuging-" .. percent .. (previous and "pc" or "pc-ore"),
    hexafluoride = i == 1 and "clowns-centrifuging-20pc-hexafluoride" or nil,
    isotope_chance = i == 1 and 0.000055 or nil,
    item_order = string.char(97 + i),
    recipe_order = "a[uranium]-" .. string.char(97 + i + (previous and 1 or 0)),
    centrifuge = percent >= 65 and 2 or (percent >= 45 and 1 or nil),
  }
end
return grades

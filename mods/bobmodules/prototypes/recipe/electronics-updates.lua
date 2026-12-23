local catalog = require("prototypes.recipe.families")
local api, tech = bobmods.lib.recipe, bobmods.lib.tech
local item, boards = catalog.item, catalog.boards
local circuit = "bob-module-circuit-board"

if data.raw.item["bob-tin-plate"] then
  api.add_ingredient(circuit, item("bob-tin-plate", 2))
  api.add_ingredient(boards[1], item("bob-tin-plate", 2))
end
if data.raw.item["bob-silver-plate"] then
  api.add_ingredient(boards[2], item("bob-silver-plate", 4))
  tech.add_prerequisite("bob-modules-3", "bob-lead-processing")
end
if data.raw.item["bob-gold-plate"] then
  api.add_ingredient(boards[3], item("bob-gold-plate", 8))
  tech.add_prerequisite("bob-modules-4", "bob-gold-processing")
end
if data.raw.item["bob-tinned-copper-cable"] then
  api.replace_ingredient("bob-module-contact", "copper-cable", "bob-tinned-copper-cable")
end

local function substrate(recipe, name)
  if data.raw.item[name] then api.replace_ingredient(recipe, "plastic-bar", name) end
end
substrate(circuit, "bob-wooden-board")
substrate(boards[1], "bob-phenolic-board")
substrate(boards[2], "bob-fibreglass-board")
substrate(boards[3], "bob-fibreglass-board")

local etchant = "bob-ferric-chloride-solution"
if data.raw.fluid[etchant] then
  for _, name in ipairs({circuit, boards[1], boards[2], boards[3]}) do
    api.add_ingredient(name, {type = "fluid", name = etchant, amount = name == boards[3] and 50 or 25})
  end
  if mods["bobplates"] then
    tech.add_prerequisite("modules", "bob-chemical-processing-2")
    tech.add_prerequisite("advanced-circuit", "bob-chemical-processing-2")
  end
end

for _, name in ipairs({"bob-module-case", circuit, "bob-module-contact"}) do tech.add_recipe_unlock("modules", name) end

local parts = {"bob-basic-electronic-components", "bob-electronic-components", "bob-integrated-electronics", "bob-processing-electronics"}
local last_chip = data.raw.item["bob-advanced-processing-unit"] and "bob-advanced-processing-unit" or "processing-unit"
for _, family in ipairs(catalog.families) do
  if family.native then
    -- Pollution technologies already own their unlocks, as does tier 4 of each family.
    tech.add_recipe_unlock(family.modules[2], family.processors[1])
    tech.add_recipe_unlock(family.modules[3], family.processors[2])
  end
  local uses_gems = false
  for grade, name in ipairs(family.processors) do
    local recipe = data.raw.recipe[name]
    if recipe then
      if mods["bobelectronics"] then
        local inputs = {
          item(boards[grade], 1), item(parts[grade], family.lower), item(parts[grade + 1], family.upper),
        }
        if data.raw.item["bob-solder"] then inputs[4] = item("bob-solder", family.solder[grade]) end
        recipe.ingredients, recipe.allow_productivity = inputs, false
      elseif grade == 3 then
        api.add_ingredient(name, item(last_chip, 1))
      end
      -- A partial gem provider need not offer every colour. Gate each row
      -- on the stone it actually consumes, not the presence of ruby alone.
      local gem = "bob-" .. family.gems[grade] .. "-5"
      if data.raw.item[gem] then
        api.add_ingredient(name, item(gem, grade))
        uses_gems = true
      end
    end
  end
  if uses_gems and data.raw.technology["bob-gem-processing-3"] then
    tech.add_prerequisite(family.modules[2], "bob-gem-processing-3")
  end
end

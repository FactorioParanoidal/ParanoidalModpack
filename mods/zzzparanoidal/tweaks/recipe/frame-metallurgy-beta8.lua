-- Beta 8 (KaoExtended + zzzparanoidal), after Angels overrides/OV.execute.
-- Keep the expensive bootstrap route in Bob's mixing furnaces, not blast furnaces.
for _, name in ipairs({
    "bronze-alloy-x", "bob-brass-alloy-x", "bob-invar-alloy-x", "bob-cobalt-steel-alloy-x",
}) do
    local recipe = data.raw.recipe[name]
    if recipe then bobmods.lib.recipe.set_main_category(recipe, "bob-mixing-furnace") end -- Factorio 2.1: categories[1]
end

-- Beta 8 frames were machine-only. A dedicated category avoids changing other
-- recipes or the character; retain the current machines' ingredient limits.
local category = "paranoidal-structure-crafting"
data:extend({{ type = "recipe-category", name = category }})
-- A donor may lend its list to other machine types or to the character.
bobmods.lib.machine.type_if_add_category("assembling-machine", "crafting", category)
for _, name in ipairs({"basic", "intermediate", "advanced", "anotherworld"}) do
    local recipe = data.raw.recipe[name .. "-structure-components"]
    if recipe then bobmods.lib.recipe.set_main_category(recipe, category) end
end

-- The tier-III bootstrap used ordinary concrete, not the new Angels bricks.
local bill = require("tweaks.recipe.fixed-bill")
local concrete = {["angels-concrete-brick"] = "concrete"}
for _, name in ipairs({
    "angels-blast-furnace-3", "angels-induction-furnace-3",
    "angels-casting-machine-3", "angels-chemical-furnace-2",
}) do
    bill.replace_items(name, concrete)
end

-- Distinguish the seven recipe signals that otherwise share their product's icon.
local recipes = data.raw.recipe
for _, color in ipairs({"red", "orange", "yellow", "green", "blue", "purple"}) do
    local product = "bob-alien-artifact-" .. color
    local recipe = recipes[product .. "-from-small"]
    if recipe then
        recipe.localised_name = {"recipe-name.paranoidal-artifact-from-small", {"item-name." .. product}}
    end
end

local circuit = recipes["electronic-circuit-wood"]
if circuit then
    circuit.localised_name = {"recipe-name.paranoidal-electronic-circuit-from-basic-board"}
end

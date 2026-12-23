-- Beta 8 normal: снабжение ранней электронной цепочки.
-- Только цена постройки дробилки и связь водоочистки; механики/категории не меняются.
require("tweaks.recipe.fixed-bill").apply("angels-burner-ore-crusher", {ingredients = {
	{ type = "item", name = "stone", amount = 10 },
	{ type = "item", name = "iron-plate", amount = 10 },
	{ type = "item", name = "motor", amount = 4 },
}})
local water = data.raw.technology["angels-water-treatment"]
if water and water.max_level ~= "infinite" then
	-- Гидростанция требует простой каркас, открываемый металлургией I.
	local parents = { "angels-fluid-control", "basic-fluid-handling", "angels-metallurgy-1" }
	for _, name in ipairs(parents) do if not data.raw.technology[name] then return end end
	water.prerequisites = parents
end

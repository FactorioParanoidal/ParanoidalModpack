require("util")

-- Energy collects the new recipes once the last data.lua recipe has been registered.
local foreign_recipes = {}
for name in pairs(data.raw.recipe) do
	foreign_recipes[name] = true
end
YUOKI_PARANOIDAL = { foreign_recipes = foreign_recipes }

require("lib.yi-tools")

require("prototypes.z_groups")
require("prototypes.fuel_categorys")
require("prototypes.entity.e_defense")
require("prototypes.entity.e_defense_f12")
require("prototypes.entity.e_walls")
require("prototypes.entity.e_electric")
require("prototypes.entity.e_energy-gen")
require("prototypes.entity.y_entities")
require("prototypes.entity.e_projectiles")
require("prototypes.entity.e_advmachinery")
require("prototypes.entity.e_mastercrafted")
require("prototypes.entity.e_ultimates")
require("prototypes.entity.e_smelter")
require("prototypes.entity.e_entity219")
require("prototypes.entity.e_entity220")
require("prototypes.entity.e_energy-gen-bg")

require("prototypes.item.i_ores")
require("prototypes.z_fluids")
require("prototypes.item.i_electric")
require("prototypes.item.i_energy")
require("prototypes.item.y_items")
require("prototypes.item.i_defense")
require("prototypes.item.ir_dirty")
require("prototypes.item.ir_ammo")
require("prototypes.item.ir_parts")
require("prototypes.item.ir_process-machines")
require("prototypes.item.ir_tools")
require("prototypes.item.ir_stargate")

require("prototypes.recipe.r_defense")
require("prototypes.recipe.r_metal-process")
require("prototypes.recipe.r_fluids")
require("prototypes.recipe.r_electric")
require("prototypes.recipe.r_energy")
require("prototypes.recipe.y_recipies")

require("prototypes.objects.rie_turret_flame")
require("prototypes.objects.rie_turret_plasma")
require("prototypes.objects.y_player_styles")
require("prototypes.objects.y_player_styles_items")

-- Item definitions supply the icons used in recipes and exchanges below.
require("prototypes.z_items")
require("prototypes.z_recipes")

require("prototypes.item.ir_atomics")

-- Productivity is a recipe property in Factorio 2.1.
require("prototypes.y_intermediates_list")

-- ======================================================================
-- Yuoki Industries - Engines (merged from yi_engines 1.2.9)
-- ======================================================================

-- Engines catalogue
require("engines.prototypes.z_groups")
require("engines.prototypes.z_items")
require("engines.prototypes.z_fluids")
require("engines.prototypes.z_recipes")

-- manual code
require("engines.prototypes.e_farms")
require("engines.prototypes.e_mf-trans")
require("engines.prototypes.e_motor_pump")
require("engines.prototypes.e_assemblys")
require("engines.prototypes.e_sfeffe")
require("engines.prototypes.e_rheinsberg")
require("engines.prototypes.e_quantrinum-reactor")
require("engines.prototypes.e_andere")
require("engines.prototypes.recipes_mf")
require("engines.prototypes.r_externs")
require("engines.prototypes.e_pipes")
require("engines.prototypes.e_wandler")

-- Only the two Engines generators still supply separate horizontal/vertical sheets.
for _, name in ipairs({"ye_tfmw_generator-s", "ye_tfmw_turbine-s"}) do
	local entity = data.raw.generator[name]
	local horizontal, vertical = entity.horizontal_animation, entity.vertical_animation
	entity.pictures = {
		north = {animation = vertical}, east = {animation = horizontal},
		south = {animation = vertical}, west = {animation = horizontal},
	}
	entity.horizontal_animation, entity.vertical_animation = nil, nil
end

-- ======================================================================
-- Paranoidal fork
-- ======================================================================
require("prototypes.paranoidal.removals") -- removed content (start-game trivia, duplicates of the build)
require("prototypes.paranoidal.fabrication") -- C1/Y2/P3 as Yuoki fabricators for Yuoki components
require("prototypes.paranoidal.ingredients") -- Yuoki entry points and machines built from the build's late products
require("prototypes.paranoidal.crystallization") -- crystal seeds and seeded centrifuging
require("prototypes.paranoidal.agronomy") -- agronomy and trade changes
require("prototypes.paranoidal.energy") -- last data.lua recipe additions, MF/steam rules and ownership
YUOKI_PARANOIDAL.foreign_recipes = nil
require("prototypes.paranoidal.defense") -- F12+ turrets, Vitduo, high-tier repair tools
require("prototypes.paranoidal.economy") -- currencies are not fuel, quantrinum and techanic sign balance
require("prototypes.paranoidal.tips") -- tips and tricks: how the Yuoki mechanics work

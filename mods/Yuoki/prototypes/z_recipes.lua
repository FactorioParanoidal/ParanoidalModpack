local catalogue = require("prototypes.recipe.catalogue")
local item, fluid = catalogue.item, catalogue.fluid
local industry = catalogue.group("yuoki")
local liquids = catalogue.group("yuoki_liquids")
local power = catalogue.group("yuoki-energy")
local atomics = catalogue.group("yuoki-atomics")
local research = catalogue.group("vanilla")

-- A cooled block is a returned catalyst, not a productive output.
local function returned_block()
	return {type = "item", name = "y_block_cold", amount = 1, ignored_by_stats = 1, ignored_by_productivity = 1}
end

local function fame(order, sign, amount)
	return atomics("y_exchange_" .. order, "yuoki-stargate", 1, "y-stargate-f", order,
		{item(sign, amount)}, {item("y-fame")}, {icons = yi.lib.recipe.atomics.item_down(sign), auto_recycle = false})
end

data:extend({
	industry("y_crystal_dust", "yrcat_trockner", 8, "y_line3", "0",
		{fluid("y_richemulsion", 50)}, {item("y_crystal_dust", 2)}),
	liquids("y_richemulsion", "yrcat_hppump", 8, "y-fluid", "0",
		{fluid("y_emulsion", 100)}, {fluid("y_richemulsion", 100)}),
	liquids("y_emulsion", "yrcat_emulsion", 4, "y-fluid", "0",
		{item("y_steinmehl", 4), item("y-richdust"), fluid("water", 200)}, {fluid("y_emulsion", 100)}),
	-- Machine ingredients come from paranoidal/ingredients.
	industry("y_trockner", "crafting", 2, "y_line1", "u", {}, {item("y_trockner")}),
	liquids("y_hppump", "crafting", 3, "y_refine_machinery", "v", {}, {item("y_hppump")}),
	industry("y_crystalizer", "crafting", 3, "y_line1b", "u", {}, {item("y_crystalizer")}),
	liquids("y_mixer_emu", "crafting", 2, "y_refine_machinery", "u", {}, {item("y_mixer_emu")}),
	industry("y_steinmehl", "y-crushing", 2, "y_line3", "f", {item("stone-brick")}, {item("y_steinmehl", 8)}),
	atomics("ye_createbluesigns", "crafting", 10, "y-stargate-4", "9", {
		item("chemical-science-pack"), item("production-science-pack"), item("logistic-science-pack"),
		item("automation-science-pack"), item("military-science-pack"), item("utility-science-pack"),
	}, {item("ye_science_blue")}, {auto_recycle = false}),

	-- MOX fuel cycle.
	power("y_mox2fuelsplited", "yuoki-wonder", 20, "y-fuel", "9",
		{item("y_mox2fuel"), item("y_block_cold")}, {item("y_mox2fuelsplited", 10)}),
	power("y_mox2fuel", "yuoki-archaeology-wash", 10, "y-fuel", "8",
		{item("y_mox2heated"), fluid("water", 500)}, {item("y_mox2fuel")}),
	power("y_mox2mixed", "yuoki_mox", 7, "y-fuel", "8",
		{item("yi_graphite"), item("y-infused-uca2"), item("uranium-ore", 6)}, {item("y_mox2mixed")}),
	power("y_mox1fuel", "yuoki-archaeology-wash", 10, "y-fuel", "8",
		{item("y_mox1heated"), fluid("water", 500)}, {item("y_mox1fuel")}),
	power("y_mox1mixed", "yuoki_mox", 4, "y-fuel", "8",
		{item("yi_graphite"), item("y-raw-fuelnium"), item("uranium-ore")}, {item("y_mox1mixed")}),
	industry("y_moxmixer", "crafting", 5, "y_line1b", "9", {}, {item("y_moxmixer")}),
	industry("yi_graphite", "yuoki-formpress", 5, "yuoki-formpress", "u",
		{item("y-coal-dust", 12), item("y-richdust", 3)}, {item("yi_graphite")}),
	industry("y-orange-stuff", "smelting", 3, "yuoki-formpress", "m-refined-x2",
		{item("y-richdust", 3)}, {item("y-orange-stuff", 2)}),
	industry("y-conductive-wire-1", "crafting", 2, "y_parts_e", "pe6", {}, {item("y-conductive-wire-1", 4)}),
	industry("y_structure_electric", "crafting", 4, "y-parts", "p-g2a",
		{item("y_structure_element", 2), item("y-conductive-wire-1", 4), item("plastic-bar", 2)}, {item("y_structure_electric", 2)}),

	industry("y_hps_steel", "yuoki_smelter_recipe", 3, "yuoki-formpress", "0",
		{fluid("water", 10), item("y_block_heat"), item("y-pure-iron", 14)},
		{item("steel-plate", 6), returned_block(), item("y-slag", 8)}, {icon = "__Yuoki__/graphics/icons/stahl_recipe.png"}),
	industry("y_hps_purecopper", "yuoki_smelter_recipe", 3, "yuoki-formpress", "0",
		{item("y_block_heat"), fluid("water", 10), item("y-pure-copper", 9)},
		{returned_block(), item("copper-plate", 18), item("y-slag", 4)},
		{main_product = "copper-plate", icon = "__Yuoki__/graphics/icons/copper_recipe.png"}),
	industry("y_hps_pureiron", "yuoki_smelter_recipe", 3, "yuoki-formpress", "0",
		{fluid("water", 10), item("y-pure-iron", 9), item("y_block_heat")},
		{returned_block(), item("y-slag", 4), item("iron-plate", 18)},
		{main_product = "iron-plate", icon = "__Yuoki__/graphics/icons/plates_recipe.png"}),
	industry("y_block_heat", "yuoki_charger_recipe", 5, "y_parts_e", "t",
		{item("y_block_cold", 10), item("y-richdust")}, {item("y_block_heat", 10)}, {auto_recycle = false, allow_quality = false}),
	industry("y_block_cold", "yuoki-formpress", 4, "y_parts_e", "s",
		{item("y-raw-fuelnium", 2), item("y_structure_element", 6), item("y-richdust", 3)},
		{item("y_block_cold")}, {auto_recycle = false, allow_quality = false}),
	industry("y_smelter", "crafting", 5, "y_line1b", "t", {}, {item("y_smelter")}),
	industry("y_charger", "crafting", 5, "y_line1b", "s", {}, {item("y_charger")}),

	industry("ypfw_trader_sign", "yuoki_trader_ultimate", 30, "y-stargate-4", "a", {}, {item("ypfw_trader_sign")}),
	power("y_greensign_ulti", "yuoki_green_ultimate", 30, "y_ultimate_products", "d1", {}, {item("y_greensign")}),
	fame("b1", "y_greensign", 200), fame("b4", "ye_science_blue", 100),
	fame("b3", "y_rwtechsign", 2000), fame("b2", "ypfw_trader_sign", 1000),
	atomics("yi_slayerfame", "yuoki-stargate", 5, "y-stargate-f", "a",
		{item("ypfw_trader_sign", 500)}, {item("y-fame")}, {auto_recycle = false}),
	liquids("y_gauge_analog", "crafting", 2, "y_refine_parts", "0", {item("y_structure_vessel")}, {item("y_gauge")}),
	research("y_quantrinum_infusion", "yuoki-alien", 60, "y-tech", "0",
		{item("y-quantrinum"), item("y-crystal-cnd"), item("y-unicomp-a2", 5)},
		{item("y_quantrinum_infused"), item("ye_science_blue")}, {allow_quality = true}),
	research("y_data_crystal", "yuoki-wonder", 8, "y-tech", "0",
		{item("y-crystal2", 20), item("logistic-science-pack", 5)}, {item("y_crystal2_combined")}),

	-- Synthesis gas and catalyst recovery.
	liquids("y_ft", "chemistry", 5, "y-fluid", "c2", {fluid("y_syngas_raw", 140), item("y_catalyst_ft")},
		{fluid("light-oil", 10), fluid("petroleum-gas", 30), item("y_usedcatalyst")}, {icon = "__Yuoki__/graphics/icons/ctl_ft_32.png"}),
	liquids("y_rawsyngas2", "chemistry", 1.5, "y-fluid", "c4", {item("y_organic_dust", 4)}, {fluid("y_syngas_raw", 20)}),
	liquids("y_regcatft", "chemistry", 3, "y_refine_material", "bb",
		{item("y_usedcatalyst", 10), item("y-richdust", 2)}, {item("y_catalyst_ft", 10)}, {icon = "__Yuoki__/graphics/icons/icon_regftcat32.png"}),
	liquids("y_regcatbp", "chemistry", 3, "y_refine_material", "ba",
		{item("y_usedcatalyst", 10), item("y-unicomp-a2")}, {item("y_catalyst_bp", 10)}, {icon = "__Yuoki__/graphics/icons/icon_regbpcat28.png"}),
	liquids("y_coal2liquid", "chemistry", 5, "y-fluid", "c1",
		{fluid("y_hydrogen", 20), item("y-coal-dust", 10), item("y_catalyst_bp")},
		{item("y_usedcatalyst"), fluid("crude-oil", 10)}, {icon = "__Yuoki__/graphics/icons/ctl_b32.png"}),
	liquids("y_refinehydrogen", "chemistry", 3, "y-fluid", "d",
		{fluid("y_syngas_raw", 60), fluid("water", 60)}, {fluid("y_hydrogen", 50), fluid("petroleum-gas", 10)}),
	liquids("y_rawsyngas1", "chemistry", 1.5, "y-fluid", "c3", {item("y-coal-dust")}, {fluid("y_syngas_raw", 10)}),
	liquids("y_catalyst_ft", "crafting", 3, "y_refine_material", "ab",
		{item("y-raw-fuelnium"), item("y-unicomp-raw")}, {item("y_catalyst_ft", 4)}),
	liquids("y_catalyst_bp", "crafting", 3, "y_refine_material", "aa",
		{item("y-unicomp-raw"), item("y-raw-fuelnium"), item("iron-plate")}, {item("y_catalyst_bp")}),
	liquids("y_granulate_wood", "y-crushing", 2, "y_refine_raws", "0", {item("wood")}, {item("y_organic_dust", 7)}),
})

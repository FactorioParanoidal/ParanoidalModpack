-- Yuoki Engines (fMT-Export © YT). Catalogue order is preserved; no retired
-- canisters, transport tubes or superseded MF recipes are registered here.
local catalogue = require("prototypes.recipe.catalogue")
local item, fluid = catalogue.item, catalogue.fluid
local engines = catalogue.group("yi_engines")
local harvest = catalogue.group("yie_harvest")
local liquids = catalogue.group("yuoki_liquids")
local power = catalogue.group("yuoki-energy")

local function icon(file)
	return {icon = "__Yuoki__/engines/graphics/" .. file}
end

local function motor(name, category, seconds, amount)
	local force = fluid("y-mechanical-force", amount)
	force.temperature = 150
	return engines(name, category, seconds, "yie-fluids", "0", {}, {force}, icon("gear_basic.png"))
end

local function shaft(name, order, metal)
	return engines(name, "crafting", 1, "yie_tubes", order, {item("yie_hard_metals", metal)}, {item(name)})
end

-- Machine bills of materials shared with the build are assigned by
-- paranoidal/ingredients and paranoidal/energy before data.lua returns.
data:extend({
	engines("ye_mfheatmotor_m", "crafting", 3, "yie-engines", "m3",
		{item("ye_emotor_m"), item("y-iron-case", 2), item("y-heat-pipe", 6)}, {item("ye_mfheatmotor_m")}),
	engines("ye_tfmw_turbine-s", "crafting", 5, "yie_machinery", "2",
		{item("ye_emotor_m", 5), item("ye_science_blue", 10), item("yie_hard_metals", 50), item("y_greensign", 1000)},
		{item("ye_tfmw_turbine-s")}),
	harvest("yie_pureiron", "smelting", 3, "yie-processed", "C", {item("ye_organic_metall", 2)}, {item("y-pure-iron", 7)}),
	motor("ye_motorm_mf", "yrcat_motor", 2, 8),
	engines("ye_emotor_m", "crafting", 3, "yie-engines", "m2",
		{item("y-iron-case", 4), item("y-conductive-coil-1", 14), item("y-winding", 24), item("ye_science_blue")}, {item("ye_emotor_m")}),

	-- Aquaculture, animal feed and canned exports. Exports pay in currency, not science packs.
	harvest("ye_pool_slurry", "yrcat-fish", 180, "yie_fish", "x",
		{fluid("ye_blood", 200), fluid("water", 800), item("y_greensign", 30)}, {fluid("ye_slurry", 1100)}),
	harvest("ye_buechse_weiss_export", "yuoki-stargate", 4, "yie_trades_line2", "f2",
		{item("ye_buechse_white", 2)}, {item("ypfw_trader_sign", 800), item("y-unicomp-a2", 4)}, icon("icons/export_buechse_weiss.png")),
	harvest("ye_buechse_gelb_export", "yuoki-stargate", 4, "yie_trades_line2", "f2",
		{item("ye_buechse_gelb", 4)}, {item("ypfw_trader_sign", 400), item("y-unicomp-a2")}, icon("icons/export_buechse_gelb.png")),
	harvest("ye_grow_animal3fast", "yrcat_meat", 900, "yie_animals", "fa3",
		{item("ye_krakon2"), item("ye_substrat", 36), item("ye_futtermittel_c")},
		{item("ye_verotin", 36), fluid("ye_blood", 5), item("ye_rawmeat", 12)}, icon("icons/animal_3.png")),
	harvest("ye_futtermittel_d", "crafting", 5, "yie_agroproducts_crafted", "f4",
		{item("ye_sugar", 8), item("ye_corn_a", 32), item("y_organic_dust", 4)}, {item("ye_futtermittel_d")}),
	harvest("ye_futtermittel_c", "crafting", 5, "yie_agroproducts_crafted", "f3",
		{item("ye_celluose"), item("ye_fish2", 4), item("ye_sugar", 8)}, {item("ye_futtermittel_c")}),
	harvest("yie_bloodfrommeat", "yrcat_fluidhandle", 5, "yie_agroproducts", "a3",
		{fluid("y-mechanical-force", 4), item("ye_rawmeat", 4)}, {fluid("ye_blood")}),
	harvest("ye_buechse_white", "yrcat_fluidhandle", 5, "yie_agro_package_l2", "e5", {
		item("ye_buechse_empty", 12), item("ye_corn_b", 4), item("ye_sugar", 8), item("ye_fish2", 4), fluid("y-mechanical-force", 3),
	}, {item("ye_buechse_white", 12)}),
	harvest("ye_buechse_gelb", "yrcat_fluidhandle", 5, "yie_agro_package_l2", "e2",
		{item("ye_buechse_empty", 12), item("ye_corn_a", 120), fluid("y_hydrogen", 6), fluid("y-mechanical-force", 3)},
		{item("ye_buechse_gelb", 12)}),
	harvest("ye_buechse_empty", "yuoki-formpress", 5, "yie_agroproducts_packages", "s4",
		{fluid("y-mechanical-force", 3), item("yie_hard_metals")}, {item("ye_buechse_empty", 12)}),
	harvest("ye_export_fish2", "yuoki-stargate", 3, "yie_trades_line2", "exp10",
		{item("ye_package_fish2", 2)}, {item("ypfw_trader_sign", 370), item("ye_ice_container_empty", 2)}, icon("icons/ice_container_red_export.png")),
	harvest("ye_package_fish2", "crafting", 3, "yie_agro_package_l2", "d10",
		{item("ye_fish2", 10), item("ye_ice_container_filled")}, {item("ye_package_fish2")}),
	harvest("ye_fish2", "yrcat-fish", 270, "yie_fish", "d10",
		{item("ye_dna_fish2"), item("ye_rawmeat", 10), item("ye_corn_b", 30), fluid("ye_cornoil", 50)},
		{item("ye_fish2", 60), fluid("petroleum-gas", 20)}),
	harvest("ye_dna_fish2", "yuoki-stargate", 3, "yie_trades_import_line1", "imp1",
		{item("ypfw_trader_sign", 5000)}, {item("ye_dna_fish2", 5)}, icon("icons/dna_fish_2_imp.png")),
	harvest("ye_pool", "crafting", 3, "yie_agromachinery", "d4", {}, {item("ye_pool")}),
	power("y_unlimited_wood", "yuoki_green_ultimate", 5, "y_ultimate_products", "1",
		{}, {item("wood")}, {icon = "__base__/graphics/icons/wood.png"}),
	-- A chemical wash, not a source of mechanical energy.
	engines("ye_neutralisatzion", "yrcat_fluidhandle", 2, "yie-fluids", "v4",
		{fluid("sulfuric-acid", 9), item("ye_substrat", 40), fluid("water", 100)}, {fluid("y-con_water", 20)}, icon("icons/wh_plateq32.png")),

	-- Trade and refrigerated packaging.
	harvest("ye_export03", "yuoki-stargate", 3, "yie_trades_line1", "exp05",
		{item("ye_package_verotin", 10), item("y-fame", 2)}, {item("ypfw_trader_sign", 20), item("y-infused-uca2", 20)},
		icon("icons/package_verotin_trade.png")),
	harvest("ye_export02", "yuoki-stargate", 3, "yie_trades_line1", "exp04",
		{item("ye_package_omtrinit", 10)}, {item("ypfw_trader_sign", 50), item("y-fame")}, icon("icons/package-omtrinit-trade.png")),
	harvest("ye_dna_plant3", "yrcat_dna", 12, "yie_dnaline", "p2", {fluid("y-mechanical-force", 8), item("ye_corn_b", 18)},
		{item("ye_seed_b", 3), item("ye_zells"), item("y_greensign", 5)}, icon("icons/dna_plant_2.png")),
	engines("ye_icemaker", "crafting", 6, "yie_machinery2", "f1", {
		item("ye_fassembly1"), item("y-electric-air-heater"), item("y-mftrans-shaft", 4), item("pipe", 8), item("y_gauge", 3),
	}, {item("ye_icemaker")}),
	harvest("ye_ice_container_empty", "crafting", 4, "yie_agroproducts_packages", "s2",
		{item("y-heat-pipe", 2), item("y-iron-case", 2)}, {item("ye_ice_container_empty")}),
	engines("ye_package_verotin", "crafting", 4, "yie_agro_package", "d6",
		{item("ye_package_empty"), item("ye_verotin", 10)}, {item("ye_package_verotin")}),
	engines("ye_package_omtrinit", "crafting", 4, "yie_agro_package", "d5",
		{item("ye_package_empty"), item("ye_omtrinit", 12)}, {item("ye_package_omtrinit")}),
	engines("ye_package_c_meat", "crafting", 6, "yie_agro_package", "d2",
		{item("ye_ice_container_filled"), item("ye_meatcooked", 7), item("ye_package_empty")},
		{item("ye_package_c_meat"), item("ye_ice_container_empty")}),
	engines("ye_package_r_meat", "crafting", 6, "yie_agro_package", "d1",
		{item("ye_ice_container_filled", 2), item("ye_package_empty", 4), item("ye_rawmeat", 120)},
		{item("ye_package_r_meat", 4), item("ye_ice_container_empty", 2)}),
	harvest("ye_package_empty", "crafting", 4, "yie_agroproducts_packages", "s1",
		{item("y-iron-case"), item("y_organic_dust", 6)}, {item("ye_package_empty")}),
	harvest("ye_ice_container_filled", "yrcat_icemaker", 60, "yie_agroproducts_packages", "s3",
		{item("ye_ice_container_empty", 20), fluid("y-mechanical-force", 8), fluid("water", 400)}, {item("ye_ice_container_filled", 20)}),

	-- Genetics and cultivation.
	harvest("ye_grow_animal4", "yrcat_meat", 600, "yie_animals", "fa4",
		{item("ye_krakon3"), item("yie_hard_metals", 32), fluid("lubricant", 22), item("y-slag", 62)},
		{item("ye_organic_metall", 40), fluid("ye_slurry", 36), item("ye_science_blue", 3), fluid("sulfuric-acid", 18)}, icon("icons/animal_4.png")),
	harvest("ye_dna_animal4", "yrcat_dna", 20, "yie_dnaline", "g3", {
		item("ye_verotin", 3), item("ye_dna"), item("ye_substrat", 5), item("ye_science_blue", 2), fluid("y-mechanical-force", 100),
	}, {item("ye_krakon3"), item("y_greensign", 10)}),
	harvest("ye_dna_plant0", "yrcat_dna", 10, "yie_dnaline", "p1", {item("ye_corn_a", 20), fluid("y-mechanical-force", 6)},
		{item("ye_seed_a", 4), item("ye_zells"), item("y_greensign", 5)}, icon("icons/dna_plant_1.png")),
	harvest("ye_dna_plant1", "yrcat_dna", 20, "yie_dnaline", "p2", {item("ye_zells", 9), item("ye_science_blue")},
		{item("ye_base_green", 3), item("y_greensign", 10)}, icon("icons/dna_plant_3.png")),
	harvest("ye_grow_plant1", "yrcat-farm", 450, "yie_farming", "a14",
		{item("ye_base_green"), fluid("y-con_water", 80)}, {item("ye_substrat", 80), item("ye_zells", 3)}),
	harvest("ye_grow_animal3", "yrcat_meat", 1200, "yie_animals", "fa3",
		{item("ye_krakon2"), item("ye_substrat", 30), fluid("crude-oil", 10)},
		{item("ye_verotin", 30), item("ye_rawmeat", 8), fluid("ye_blood", 2), fluid("petroleum-gas", 34)}, icon("icons/animal_3.png")),
	harvest("ye_grow_animal2", "yrcat_meat", 900, "yie_animals", "fa2",
		{item("ye_krakon1"), item("y-pol-waste", 70), item("ye_seed_b", 40), fluid("ye_cornoil", 30)},
		{item("ye_rawmeat", 20), fluid("ye_blood", 3), item("ye_omtrinit", 24), fluid("ye_slurry", 42)}, icon("icons/animal_2.png")),
	harvest("ye_dna_animal3", "yrcat_dna", 20, "yie_dnaline", "g2",
		{item("ye_science_blue"), item("ye_dna")}, {item("ye_krakon2"), item("y_greensign", 10)}),
	harvest("ye_dna_animal2", "yrcat_dna", 20, "yie_dnaline", "g1",
		{item("ye_dna"), item("y_rwtechsign", 6)}, {item("ye_krakon1"), item("y_greensign", 5)}),

	-- Fabricators and research.
	engines("ye_dnasplicer", "crafting", 5, "yie_agromachinery", "a",
		{item("ye_fassembly2"), item("ye_science_blue", 4), item("y_rwtechsign", 20), item("y_structure_vessel", 8)}, {item("ye_dnasplicer")}),
	engines("ye_fassembly1", "crafting", 5, "yie_machinery2", "as-a", {}, {item("ye_fassembly1")}),
	engines("ye_fassembly_sp", "crafting", 5, "yie_machinery2", "as-c", {}, {item("ye_fassembly_sp")}),
	engines("ye_fassembly2", "crafting", 5, "yie_machinery2", "as-b", {}, {item("ye_fassembly2")}),
	engines("ye_science_blue", "yrcat_science", 20, "yie-parts", "a", {}, {item("ye_science_blue")}, icon("icons/tech02_32.png")),
	engines("yie_science_blue_gen", "crafting", 10, "yie_machinery2", "a", {}, {item("yie_science_blue_gen")}),
	engines("ye_center", "crafting", 1, "yie-parts", "a", {}, {item("ye_center")}),
	engines("y-quantrinum-reactor", "crafting", 5, "yie-engines", "a", {
		item("yie_hard_metals", 30), item("ye_science_blue", 8), item("y-winding", 30), item("ye_center", 8), item("y-raw-fuelnium", 8),
	}, {item("y-quantrinum-reactor")}),
	engines("yie_hard_metals", "crafting", 4, "yie-processed", "c1", {item("steel-plate", 2), item("coal", 3)}, {item("yie_hard_metals")}),

	-- Farm products and trade.
	liquids("ye_granulate_trifitan", "y-crushing", 3, "y_refine_raws", "4",
		{item("ye_celluose")}, {item("y_organic_dust", 14), item("y_greensign", 2)}),
	liquids("ye_granulate_vuger", "y-crushing", 3, "y_refine_raws", "2", {item("ye_corn_b")}, {item("y_organic_dust", 2)}),
	liquids("ye_granulate_corn", "y-crushing", 3, "y_refine_raws", "1", {item("ye_corn_a")}, {item("y_organic_dust")}),
	harvest("ye-corn2fluid", "yuoki-formpress", 30, "yie_agroproducts", "a1",
		{fluid("y-mechanical-force", 0.3), item("ye_corn_a", 100)}, {fluid("ye_cornoil", 20), item("y_greensign")}),
	harvest("ye_cooking_meat", "smelting", 4, "yie_agroproducts", "p07", {item("ye_rawmeat")}, {item("ye_meatcooked")}),
	harvest("ye_trademeat2", "yuoki-stargate", 30, "yie_trades_line1", "t01",
		{item("ye_package_c_meat", 20)}, {item("y-quantrinum")}, icon("icons/package_cooked_meat_trade.png")),
	harvest("ye_trademeat1", "yuoki-stargate", 3, "yie_trades_line1", "t00",
		{item("ye_package_r_meat", 4)}, {item("y-unicomp-a2", 4), item("ye_dna")}, icon("icons/package_raw_meat_trade.png")),
	liquids("ye_slurry2ethanol", "chemistry", 90, "y-fluid", "c04", {fluid("ye_slurry", 150), item("ye_sugar", 2)}, {fluid("y_syngas_raw", 30)}),
	harvest("ye_cornb_ws", "yrcat-farm", 270, "yie_farming", "a14",
		{fluid("water", 500), item("ye_seed_b", 2), fluid("ye_slurry", 62)}, {item("ye_corn_b", 400)}, icon("icons/icon_sugarcane_ws.png")),
	harvest("ye-growcorn_ws", "yrcat-farm", 200, "yie_farming", "a11",
		{fluid("water", 500), fluid("ye_slurry", 48), item("ye_seed_a")}, {item("ye_corn_a", 600)}, icon("icons/icon_corn_ws.png")),
	harvest("ye_dna_animal1", "yrcat_dna", 8, "yie_dnaline", "p06",
		{item("ye_rawmeat", 3), item("angels-token-bio"), fluid("y-mechanical-force", 3), fluid("ye_blood")},
		{item("ye_dna"), item("y_greensign", 5)}),
	harvest("ye_grow_animal_a", "yrcat_meat", 600, "yie_animals", "fa1",
		{fluid("water", 600), item("ye_corn_a", 140), item("ye_dna"), item("ye_corn_b", 50)},
		{item("ye_rawmeat", 52), fluid("ye_blood", 16), fluid("ye_slurry", 57)}, icon("icons/animal_1.png")),
	harvest("ye_dna_animal0", "crafting", 30, "yie_dnaline", "p05",
		{item("production-science-pack", 20), item("chemical-science-pack", 10)}, {item("ye_dna"), item("y_greensign", 20)}),
	harvest("ye_meatfarm", "crafting", 3, "yie_agromachinery", "mf2", {}, {item("ye_meatfarm")}),
	liquids("ye_canmachine", "crafting", 2, "y_refine_machinery", "0", {}, {item("ye_canmachine")}),
	engines("ye_tfmw_generator-s", "crafting", 1, "yie_machinery", "0",
		{item("yie_hard_metals", 30), item("ye_science_blue", 20), item("y_rwtechsign", 20)}, {item("ye_tfmw_generator-s")}),
	liquids("ye_biofuel", "y-crushing", 1, "y_refine_raws", "p04", {item("ye_biomixed")}, {item("y_organic_dust", 72), item("y_greensign", 10)}),
	harvest("ye_synwood", "crafting", 4, "yie_agroproducts", "p05",
		{item("ye_celluose", 18)}, {item("wood", 3), item("y_greensign", 5)}, {icon = "__base__/graphics/icons/wood.png"}),
	harvest("ye_sugar", "crafting", 6, "yie_agroproducts", "p03", {item("ye_corn_b", 30)}, {item("ye_sugar", 3), item("y_greensign")}),
	harvest("ye_biomixed", "advanced-crafting", 1, "yie_agroproducts", "p02",
		{item("ye_sugar", 4), item("ye_corn_a", 70)}, {item("ye_biomixed"), item("y_greensign", 3)}),
	harvest("ye_seed_b", "crafting", 1, "yie_farming", "a03",
		{item("ye_corn_a", 20), item("angels-solid-fertilizer", 10), item("production-science-pack")}, {item("ye_seed_b"), item("y_greensign", 5)}),
	harvest("ye_celluose", "y-crushing", 1, "yie_agroproducts", "p01",
		{item("ye_corn_a", 40), item("ye_corn_b", 80), fluid("water", 30)}, {item("ye_celluose", 12), item("y_greensign", 2)}),
	harvest("ye_cornb", "yrcat-farm", 420, "yie_farming", "a13", {fluid("water", 500), item("ye_seed_b")}, {item("ye_corn_b", 300)}),

	-- Power plant, shafts and early MF consumers.
	engines("ye_rheinsberg", "crafting", 5, "yie_machinery", "0", {
		item("ye_science_blue", 25), item("ye_emotor_m", 2), item("ye_omtrinit", 96),
		item("y_mox2mixed", 64), item("ye_center", 12), item("y-emotor-s", 14),
	}, {item("ye_rheinsberg")}),
	engines("ye_sturbine", "crafting", 1, "yie-engines", "0", {item("yie_hard_metals", 20), item("ye_science_blue", 10)}, {item("ye_sturbine")}),
	engines("ye_overheater", "crafting", 1, "yie_machinery", "0", {item("yie_hard_metals", 10), item("ye_science_blue", 3)}, {item("ye_overheater")}),
	motor("y-mf1c", "yrcat-mf1c", 1, 0.4),
	engines("y-emotor-s", "crafting", 1, "yie-engines", "m1", {}, {item("y-emotor-s")}),
	power("y-1stirling-engine", "crafting", 1, "y-parts", "a",
		{item("iron-gear-wheel", 3), item("engine-unit"), item("y-heat-pipe", 2)}, {item("y-1stirling-engine")}),
	engines("y-electric-air-heater", "crafting", 2, "yie_machinery", "d", {}, {item("y-electric-air-heater")}),
	shaft("y-mftrans-shaft", "1a", 1), shaft("y-mftrans-shaft-red", "1c", 1), shaft("y-mftrans-shaft-ground", "1b", 10),
	harvest("ye-growcorn", "yrcat-farm", 300, "yie_farming", "a10", {item("ye_seed_a"), fluid("water", 500)}, {item("ye_corn_a", 500)}),
	harvest("ye-cf2lubricant", "chemistry", 1, "yie_agroproducts", "a2",
		{fluid("ye_cornoil", 30)}, {fluid("lubricant", 10), item("y_greensign")}, icon("lubricant.png")),
	shaft("y-mftrans-shaft-ground-red", "1d", 10),
	harvest("ye-seed_a2", "crafting", 1, "yie_farming", "a01", {item("ye_corn_a", 20)}, {item("ye_seed_a"), item("y_greensign")}),
	harvest("ye-seed_a1", "crafting", 10, "yie_farming", "a00",
		{item("angels-solid-corn", 20), item("angels-solid-fertilizer", 10), item("production-science-pack")}, {item("ye_seed_a")}, icon("icons/icon_iseed.png")),
	engines("y-iron-case", "crafting", 1, "yie-parts", "a", {item("yie_hard_metals", 2)}, {item("y-iron-case")}),
	harvest("ye_farm", "crafting", 1, "yie_agromachinery", "mf1", {}, {item("ye_farm")}),
	engines("y-rmvpol", "yrcat-eg4", 2, "yie-processed", "a1", {fluid("water", 60), fluid("y-mechanical-force", 0.4)}, {item("y-pol-waste")}),
	engines("y-winding", "crafting", 1, "yie-parts", "i1", {item("iron-plate", 2), item("copper-cable", 14)}, {item("y-winding", 3)}),
	engines("y-quantrinum-charge", "crafting", 30, "yie-parts", "a",
		{item("y-iron-case"), item("y_quantrinum_infused")}, {item("y-quantrinum-charge", 2)}),
})

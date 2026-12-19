-- Only products and machines retained by the merged Engines branch.
local function item(name, file, stack, subgroup, order, request)
	return {
		type = "item", name = name, stack_size = stack, default_request_amount = request or 5,
		icon = "__Yuoki__/engines/graphics/" .. file, icon_size = 64,
		group = "yi_engines", subgroup = subgroup, order = order or "a",
	}
end

local function machine(name, file, stack, subgroup, order, request)
	local p = item(name, file, stack, subgroup, order, request)
	p.place_result = name
	return p
end

local function harvest(p)
	p.group = "yie_harvest"
	return p
end

local function product(name, file, stack, order, request, energy)
	local p = harvest(item(name, file, stack, "yie_agroproducts", order, request))
	if energy then p.fuel_categories, p.fuel_value = {"chemical"}, energy end
	return p
end

local fish_dna = harvest(item("ye_dna_fish2", "icons/dna_fish_2.png", 50, "yie_dnaline", "a9"))
fish_dna.icon_size = 32

data:extend({
	machine("ye_mfheatmotor_m", "entity/mf_heater_icon.png", 20, "yie-engines", "m3"),
	machine("ye_tfmw_turbine-s", "entity/turbine_70_icon.png", 10, "yie-exp", "c"),
	machine("ye_emotor_m", "entity/e-motor-m_icon.png", 20, "yie-engines", "m2"),
	machine("ye_trade_node", "icons/trade_node_icon.png", 30, "yie_machinery2", "a2"),
	product("ye_futtermittel_d", "icons/futtermittel_white.png", 400, "f4"),
	product("ye_futtermittel_c", "icons/futtermittel_rose.png", 400, "f3"),
	harvest(item("ye_buechse_white", "icons/buechse_weiss.png", 300, "yie_agro_package", "e5")),
	harvest(item("ye_buechse_gelb", "icons/buechse_gelb.png", 300, "yie_agro_package", "e2")),
	item("ye_buechse_empty", "icons/buechse_leer.png", 1000, "yie-parts", "b"),
	harvest(item("ye_package_fish2", "icons/ice_container_red.png", 75, "yie_agro_package", "d10")),
	product("ye_fish2", "icons/ematrix_rot_32.png", 300, "d10"),
	fish_dna,
	harvest(machine("ye_pool", "icons/pool_icon.png", 25, "yie_agromachinery", "d4")),
	machine("ye_icemaker", "entity/icemaker_icon.png", 25, "yie_machinery2", "f1"),
	item("ye_package_verotin", "icons/package_verotin.png", 50, "yie_agro_package", "d6"),
	item("ye_package_omtrinit", "icons/package-omtrinit.png", 50, "yie_agro_package", "d5"),
	item("ye_package_c_meat", "icons/package_cooked_meat.png", 50, "yie_agro_package", "d2"),
	item("ye_package_r_meat", "icons/package_raw_meat.png", 50, "yie_agro_package", "d1"),
	item("ye_package_empty", "icons/package_empty.png", 600, "yie-parts", "a", 50),
	item("ye_ice_container_empty", "icons/ice_container_empty.png", 400, "yie-parts", "a", 20),
	item("ye_ice_container_filled", "icons/ice_container_filled.png", 200, "yie-parts", "a", 10),
	machine("ye_dnasplicer", "entity/dna_splicer_icon.png", 20, "yie_agromachinery"),
	machine("ye_fassembly1", "entity/factory_var_1_icon.png", 20, "yie_machinery2", "f1"),
	machine("ye_fassembly_sp", "entity/factory_var_3_icon.png", 20, "yie_machinery2", "f3"),
	machine("ye_fassembly2", "entity/factory_var_2_icon.png", 20, "yie_machinery2", "f2"),
	machine("yie_science_blue_gen", "entity/science_gen_icon.png", 25, "yie_machinery", "a1"),
	item("yie_hard_metals", "icons/blechrolle_grau.png", 400, "yie-parts", "a1", 25),
	product("ye_krakon3", "icons/dna_meat_4.png", 100),
	product("ye_krakon2", "icons/dna_meat_3.png", 100),
	product("ye_krakon1", "icons/dna_meat_2.png", 100),
	harvest(item("ye_center", "icons/uni-k_zer_32.png", 100, "yie_dnaline")),
	product("ye_base_green", "icons/biomasse_a.png", 100),
	product("ye_zells", "icons/zellen_a.png", 100),
	product("ye_substrat", "icons/substrat_32.png", 100),
	product("ye_verotin", "icons/veroi_32.png", 100),
	product("ye_omtrinit", "icons/prisma_krist_32.png", 100),
	product("ye_organic_metall", "icons/lebmetal_32.png", 100),
	product("ye_meatcooked", "cooked_meat.png", 700, "a", 50),
	harvest(item("ye_dna", "icons/dna_meat_1.png", 100, "yie_farming")),
	product("ye_rawmeat", "raw_meat.png", 900, "a", 100),
	harvest(machine("ye_meatfarm", "entity/cage_empty_icon.png", 100, "yie_agromachinery")),
	machine("ye_canmachine", "canning-icon.png", 20, "yie_machinery"),
	machine("ye_tfmw_generator-s", "entity/energy2/hngen-o-icon.png", 10, "yie-exp"),
	item("ye_sugar", "sugar.png", 500, "yie-processed", "a", 25),
	product("ye_biomixed", "biomixed.png", 150, "a", 25, "80MJ"),
	product("ye_celluose", "cellulose.png", 150, "a", 25),
	product("ye_corn_b", "sugarcane.png", 800, "a", 100, "2MJ"),
	product("ye_seed_b", "sugar-seed.png", 25),
	machine("ye_rheinsberg", "entity/rheinsberg-icon.png", 25, "yie-exp"),
	machine("ye_sturbine", "entity/energy2/turbine_icon.png", 25, "yie-engines"),
	machine("ye_overheater", "entity/heater55_icon.png", 25, "yie-exp"),
	machine("y-emotor-s", "entity/e-motor-icon.png", 20, "yie-engines", "m1"),
	machine("y-1stirling-engine", "icons/fce-icon.png", 100, "yie-engines"),
	machine("y-electric-air-heater", "entity/energy2/air-heater-icon.png", 20, "yie-engines"),
	machine("y-mftrans-shaft-ground", "entity/shaft-pipe/shaft-ground-icon.png", 100, "yie_tubes", "a", 10),
	machine("y-mftrans-shaft-ground-red", "entity/shaft-pipe/shaft-ground-r-icon.png", 100, "yie_tubes", "a", 10),
	machine("y-mftrans-shaft", "entity/shaft-pipe/shaft-icon.png", 100, "yie_tubes", "a", 20),
	machine("y-mftrans-shaft-red", "entity/shaft-pipe/shaft-r-icon.png", 100, "yie_tubes", "a", 20),
	item("y-iron-case", "caseing-icon.png", 100, "yie-engines", "a", 10),
	machine("y-quantrinum-reactor", "entity/energy2/qr-icon.png", 20, "yie-engines"),
	machine("y-sfe", "entity/energy2/sfe-icon.png", 20, "yie-engines"),
	machine("y-ffe", "entity/energy2/ffe-icon.png", 20, "yie-parts"),
	item("y-winding", "winding-icon.png", 30, "yie-parts", "i1"),
	harvest(machine("ye_farm", "entity/farm-icon.png", 20, "yie_agromachinery")),
	product("ye_seed_a", "seed-icon.png", 25),
	product("ye_corn_a", "corn-icon.png", 800),
	item("y-quantrinum-charge", "quantrinum-32.png", 25, "yie-processed", "1"),
	item("y-pol-waste", "icons/kalkstein_32.png", 300, "yie-processed", "1", 100),
})

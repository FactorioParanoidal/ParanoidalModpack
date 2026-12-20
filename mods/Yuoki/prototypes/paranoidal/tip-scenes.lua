-- Each row is a path, not necessarily a complete recipe. Adjacent icons within
-- a stage belong together. A suffix after ':' is the amount or a short label.
-- Keep these paths readable even when the simulation is paused.
local scenes = {}
local function flow(id, rows, returns)
	scenes[id] = {rows = rows, returns = returns}
end

flow("intro", {
	{"logistic-science-pack", "y-stirling-solar-dish"},
	{"chemical-science-pack", "y-sfe", "y-mftrans-shaft", "y-seg"},
	{"production-science-pack", "y-res1 y-res2", "ye_fassembly1", "y_structure_element"},
	{"utility-science-pack", "y-quantrinum", "y-fame-gen", "y-stargate"},
})
scenes["solar-dish"] = {solar = true}
flow("mf-basics", {
	{"coal", "y-sfe", "fluid/y-mechanical-force:150°C", "y-mftrans-shaft", "y-seg"},
	{"y-sfe fluid/water:20 fluid/lubricant:0.5", "fluid/y-mechanical-force:4", "y-seg:95%"},
	{"fluid/y-mechanical-force:150°C", "y-mftrans-shaft-ground", "y-mftrans-shaft-ground", "y-seg"},
})
scenes["mf-engines"] = {
	columns = {"dry", "water", "lubricant"}, limits = {100, 100, 100}, unit = "%",
	rows = {{"y-sfe", 71, 83, 95}, {"y-ffe", 69, 80, 92}, {"ye_gasmotor", 74, 86, 99}},
}
flow("mf-resource", {
	{"y-emotor-s", "fluid/y-mechanical-force:0.4 fluid/water:60", "y-electric-air-heater", "y-pol-waste"},
	{"y-pol-waste:150", "y-mixed-fuel:2", "y-sfe"},
	{"steel-plate:4 coal:6", "yie_hard_metals:2"},
	{"steel-plate:3 coal:2 fluid/y-mechanical-force:2", "yie_hard_metals:2"},
})
flow("materials", {
	{"angels-ore1-pure angels-ore5-pure angels-ore6-pure", "centrifuge", "y-res1:3"},
	{"angels-ore2-pure angels-ore3-pure angels-ore4-pure", "centrifuge", "y-res2:3"},
	{"y-res1:3 fluid/water:200", "y_crusher2", "y-crush-yres1:5"},
	{"y-res2:3 fluid/water:200", "y_crusher2", "y-crush-yres2:5"},
})
flow("fabricators", {
	{"y-crush-yres1:6 y-crush-yres2:6", "ye_fassembly1:C1", "y-richdust:11"},
	{"y-richdust:3", "electric-furnace", "y-orange-stuff:2"},
	{"y_chip_plate:2 y_dotzetron:2 y-orange-stuff:4 bob-advanced-processing-unit", "ye_fassembly2:Y2", "y-chip-2 y_rwtechsign:3"},
	{"ye_fassembly1:×2", "ye_fassembly2:×3", "ye_fassembly_sp:×5"},
})
flow("currencies", {
	{"y-chip-2", "y_rwtechsign:3", "y-fame-gen"},
	{"ye_corn_a:20", "ye_seed_a y_greensign", "ye_green_ultimate"},
	{"yie_science_blue_gen", "ye_science_blue", "ye_emotor_m"},
	{"y-stargate", "ypfw_trader_sign", "ye_dna"},
})
flow("archaeology", {
	{"y_drillhead", "y-underground-drill", "y-dirt:8 y_drillhead_broken"},
	{"y-dirt:10 fluid/water:150", "y-dirtwasher", "stone:2 y-crystal2 fluid/y-con_water:150"},
	{"fluid/y-con_water:480", "y-c_mud:4 y-toxic-dust", "y-dry_mud"},
	{"iron-ore:15 y_toolhead fluid/water:80", "y-dirtwasher", "y-pure-iron:12", "iron-plate:24"},
})
flow("transmutation", {
	{"iron-ore:100", "y-atomic-constructor", "y-unicomp-a2"},
	{"angels-slag:100", "y-atomic-constructor", "y-unicomp-a2"},
	{"y-res1:20", "y-atomic-constructor", "y-unicomp-a2"},
	{"y-richdust:20", "y_formpress2", "y-unicomp-a2 angels-slag"},
})
flow("chemistry", {
	{"y-coal-dust", "fluid/y_syngas_raw:10"},
	{"y_organic_dust:4", "fluid/y_syngas_raw:20"},
	{"y_catalyst_ft fluid/y_syngas_raw:140", "fluid/light-oil:10 fluid/petroleum-gas:30 y_usedcatalyst"},
	{"y_usedcatalyst:10 y-richdust:2", "y_catalyst_ft:10"},
})
flow("crystallization", {
	{"stone-brick", "y_crusher2", "y_steinmehl:8"},
	{"y_steinmehl:4 y-richdust fluid/water:200", "y_mixer_emu", "fluid/y_emulsion:100"},
	{"fluid/y_emulsion:100", "y_hppump", "fluid/y_richemulsion:100", "y_trockner", "y_crystal_dust:4"},
	{"y_crystal_dust:4 fluid/y-mechanical-force:10", "y_crystalizer", "y-crystal-seed"},
})
flow("smelting", {
	{"y_block_cold:10 y-richdust fluid/y-mechanical-force:20", "y_charger", "y_block_heat:10"},
	{"y_block_heat y-pure-iron:9 fluid/water:10", "y_smelter", "iron-plate:18 angels-slag:4 y_block_cold"},
	{"y_block_cold", "y_charger", "y_block_heat", "y_smelter", "y_block_cold"},
}, {[3] = "y_block_cold"})
scenes.storage = {
	columns = {"capacity", "power"}, limits = {600, 40},
	rows = {{"y_compensator_25", 50, 8}, {"y-accumulator-b-tx", 200, 20}, {"y-accumulator-crystal-m", 600, 40}},
}
flow("agronomy", {
	{"angels-solid-corn:20 angels-solid-fertilizer:10 production-science-pack", "ye_seed_a"},
	{"ye_seed_a fluid/water:500", "ye_farm", "ye_corn_a:500"},
	{"ye_seed_a", "ye_corn_a:500", "ye_corn_a:20", "ye_seed_a y_greensign"},
	{"ye_corn_a:100 fluid/y-mechanical-force:0.3", "y_formpress2", "fluid/ye_cornoil:20 y_greensign"},
}, {[3] = "ye_seed_a"})
flow("research", {
	{"automation-science-pack logistic-science-pack military-science-pack chemical-science-pack production-science-pack utility-science-pack", "ye_science_blue"},
	{"yie_science_blue_gen:45MW", "ye_science_blue"},
	{"ye_science_blue ye_zells:9", "ye_dnasplicer", "ye_base_green:3 y_greensign:10"},
})
flow("alien", {
	{"y-unicomp-a2", "y-alien-infuser", "y-infused-uca2 y_rwtechsign:2"},
	{"y-unicomp-a2:15 y-raw-fuelnium:12 y-unicomp-raw:12 y-crystal2:8", "y-atomic-quantum-composer", "y-quantrinum:2 ye_science_blue"},
	{"y-quantrinum y-crystal-cnd y-unicomp-a2:5", "y-alien-infuser", "y_quantrinum_infused ye_science_blue"},
	{"y_quantrinum_infused y-iron-case", "y-quantrinum-charge:2"},
})
flow("centrifuge", {
	{"angels-ore1-pure angels-ore5-pure angels-ore6-pure", "centrifuge", "y-res1:3"},
	{"angels-ore1-pure angels-ore5-pure angels-ore6-pure", "bob-centrifuge-2 y-crystal-seed", "y-res1:5"},
	{"angels-ore1-pure angels-ore5-pure angels-ore6-pure", "bob-centrifuge-3 y-crystal-seed y-crystal-cnd", "y-res1:8 y-crystal-cnd:90%"},
})
flow("genetics", {
	{"production-science-pack:20 chemical-science-pack:10", "ye_dna"},
	{"ye_dna ye_corn_a:140 ye_corn_b:50 fluid/water:600", "ye_meatfarm", "ye_rawmeat:52 fluid/ye_blood:16 fluid/ye_slurry:57"},
	{"ye_rawmeat:3 fluid/ye_blood angels-token-bio fluid/y-mechanical-force:3", "ye_dnasplicer", "ye_dna y_greensign:5"},
	{"ye_krakon1 y-pol-waste:70 ye_seed_b:40 fluid/ye_cornoil:30", "ye_meatfarm", "ye_omtrinit:24"},
})
flow("heavy", {
	{"ye_emotor_m:3.5MW", "fluid/y-mechanical-force:150°C", "y_charger"},
	{"fluid/steam:500°C", "ye_sturbine", "fluid/y-mechanical-force:400°C fluid/water"},
	{"fluid/steam:950°C", "ye_sturbine", "fluid/y-mechanical-force:400°C fluid/steam:265°C"},
	{"fluid/y-mechanical-force:400°C", "ye_tfmw_generator-s:55.3MW"},
})
flow("obninsk", {
	{"yi_graphite y-infused-uca2 uranium-ore:6", "y_moxmixer", "y_mox2mixed"},
	{"y_mox2mixed:2 fluid/water:500", "y-obninsk-reactor", "y_mox2heated:2 fluid/y-mechanical-force:200"},
	{"y_mox2heated fluid/water:500", "y-dirtwasher", "y_mox2fuel:7GJ"},
	{"y_mox2fuel y_block_cold", "y-atomic-quantum-composer", "y_mox2fuelsplited:10"},
})
flow("nuclear", {
	{"ye_omtrinit:96 y_mox2mixed:64", "ye_rheinsberg"},
	{"fluid/water:160", "ye_rheinsberg", "fluid/steam:1000°C", "ye_tfmw_turbine-s:74MW"},
	{"y-quantrinum-charge", "y-quantrinum-reactor", "fluid/y-mechanical-force:300", "ye_tfmw_generator-s"},
})
scenes["sol-ray"] = {solar = true, collectors = true}
flow("trade", {
	{"y-fame-gen:1800s", "y-fame"},
	{"y_rwtechsign:25", "y-fame-gen:900s", "y-fame"},
	{"y-fame:10 y-accumulator-crystal-m y-alien-infuser y-crystal2:150 y-chip-2:8", "y-stargate"},
})
flow("exports", {
	{"y-orange-stuff:20", "y-stargate", "ypfw_trader_sign:40"},
	{"y-chip-2:10", "y-stargate", "ypfw_trader_sign:120"},
	{"y-fuel-reactor:5", "ye_trade_node", "ypfw_trader_sign:60"},
	{"ypfw_trader_sign:2000", "ye_trade_node", "ye_dna"},
})
flow("reverse", {
	{"iron-ore:100", "y-atomic-constructor", "y-unicomp-a2"},
	{"y-unicomp-a2 ypfw_trader_sign:5 y-raw-fuelnium", "y-atomic-constructor", "iron-ore:10"},
	{"y-unicomp-a2 ypfw_trader_sign:5 y-raw-fuelnium", "y-atomic-constructor", "uranium-ore:6"},
})
flow("food-trade", {
	{"ye_ice_container_empty:20 fluid/water:400 fluid/y-mechanical-force:8", "ye_icemaker", "ye_ice_container_filled:20"},
	{"ye_ice_container_filled ye_meatcooked:7 ye_package_empty", "ye_package_c_meat ye_ice_container_empty"},
	{"ye_ice_container_empty", "ye_icemaker", "ye_ice_container_filled ye_meatcooked ye_package_empty", "ye_package_c_meat ye_ice_container_empty"},
	{"ye_package_c_meat:20", "y-stargate", "y-quantrinum"},
}, {[3] = "ye_ice_container_empty"})
flow("defense", {
	{"bob-gun-turret-5 y-basic-t1-mf", "y_turret_gun2f12:28"},
	{"bob-gun-turret-5 y-basic-t1-mf", "y_turret_gun1f12:36"},
	{"bob-laser-turret-5 y-basic-t2-mf", "y_turret_laser22f12:34"},
	{"bob-laser-turret-5:2 y-basic-t2-mf:2 y_compensator_25", "y-weapon-ztt"},
})
scenes.repair = {
	columns = {"speed", "durability"}, limits = {30, 30000},
	rows = {{"bob-repair-pack-5", 10, 5000}, {"y-repair-durotal", 12, 8000},
		{"y-repair-krakon", 16, 15000}, {"y_repair_quantrinum", 30, 30000}},
}
flow("armor", {
	{"power-armor-mk2 y_rwtechsign:400 y-fame", "yi_armor_gray:9×9"},
	{"bob-power-armor-mk3 y_rwtechsign:600 y-fame", "yi_armor_red:10×10"},
	{"bob-power-armor-mk4 y_rwtechsign:1200 y-fame:6", "yi_armor_gold:11×11"},
	{"bob-power-armor-mk5", "yi_walker_a:12×12", "yi_walker_c:13×13"},
})
flow("ultimates", {
	{"ypfw_trader_sign:50000", "y_trade_ultimate:50MW", "ypfw_trader_sign"},
	{"ye_science_blue:30000", "ye_science_ultimate:50MW"},
	{"y_greensign:60000", "ye_green_ultimate", "y_greensign"},
	{"y_greensign:60000", "ye_green_ultimate", "wood"},
})
return scenes

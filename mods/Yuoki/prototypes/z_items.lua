-- Yuoki materials, machines and currencies. One definition per item, in catalogue order.
local function item(name, file, stack, subgroup, order, fields)
	local p = fields or {}
	p.type, p.name, p.stack_size = "item", name, stack
	p.icon, p.icon_size = "__Yuoki__/graphics/" .. file, p.icon_size or 64
	p.group, p.subgroup, p.order = p.group or "yuoki", subgroup, order
	return p
end

local function machine(name, file, subgroup, order, fields)
	local p = item(name, "entity/" .. file, 25, subgroup, order, fields)
	p.place_result = name
	return p
end

local function mox(name, file, stack, order, energy)
	return item(name, "icons/" .. file, stack, "y-fuel", order, {
		group = "yuoki-energy", fuel_value = energy, fuel_categories = energy and {"yfusion"},
	})
end

local function sign(name, file, recycle)
	return item(name, "icons/" .. file, 100000, "y-stargate-r", "a", {auto_recycle = recycle})
end

local hot = item("y_block_heat", "entity/block_heat_icon.png", 250, "y-parts", "t", {weight = 4 * kg, auto_recycle = false})
hot.pictures = { layers = {
	{size = 64, filename = hot.icon, scale = 0.5, mipmap_count = 1},
	{draw_as_light = true, size = 64, filename = hot.icon, scale = 0.5},
} }

data:extend({
	item("y_crystal_dust", "icons/yb-dusts.png", 200, "y_line3", "f"),
	item("y_steinmehl", "icons/stone-dust.png", 250, "yuoki-archaeology", "f", {weight = 2 * kg}),
	machine("y_mixer_emu", "water_mixer_icon.png", "y_refine_machinery", "u", {group = "yuoki_liquids"}),
	machine("y_crystalizer", "crys_icon.png", "y_line1b", "u"),
	machine("y_hppump", "hppump_icon.png", "y_refine_machinery", "v", {group = "yuoki_liquids"}),
	machine("y_trockner", "base_factory_icon.png", "y_line1b", "u"),

	mox("y_mox2fuelsplited", "mox-c_splitted_icon.png", 200, "9", "600MJ"),
	mox("y_mox2fuel", "mox2l.png", 200, "8", "7GJ"),
	mox("y_mox2heated", "mox2h.png", 100, "8"),
	mox("y_mox2mixed", "mox2p.png", 100, "8"),
	mox("y_mox1fuel", "mox1f.png", 400, "8", "1GJ"),
	mox("y_mox1heated", "mox1h.png", 100, "9"),
	mox("y_mox1mixed", "mox1e.png", 100, "8"),
	machine("y_moxmixer", "fuel_mixer_icon.png", "y_line1b", "9"),
	item("yi_graphite", "icons/graphite_rod.png", 100, "yuoki-formpress", "u"),
	item("y-conductive-coil-1", "icons/conductor_icon.png", 250, "y_parts_e", "a"),
	item("y-orange-stuff", "icons/orange_stuff_icon.png", 800, "y-raw-material", "a", {weight = 1.25 * kg}),
	item("y-conductive-wire-1", "icons/wire_1.png", 250, "y_parts_e", "pe6"),
	item("y_structure_electric", "icons/caseing-n4wCable_icon.png", 150, "y_parts_e", "p-g2a"),
	item("y-pure-copper", "icons/pure-copper-n.png", 250, "yuoki-formpress", "pc", {weight = 2 * kg}),
	item("y-pure-iron", "icons/pure-iron-n.png", 250, "yuoki-formpress", "pi", {weight = 2 * kg}),
	item("y-richdust", "icons/richdust.png", 500, "yuoki-archaeology", "a", {weight = 2 * kg}),
	hot,
	item("y_block_cold", "entity/block_cold_icon.png", 250, "y-parts", "s", {weight = 4 * kg, auto_recycle = false}),
	machine("y_smelter", "smelter_icon.png", "y_line1b", "t", {weight = 1000 * kg}),
	machine("y_charger", "charger_icon.png", "y_line1b", "a"),
	sign("y_greensign", "sign_green_icon.png", false),
	sign("ypfw_trader_sign", "sign_trader_icon.png", false),
	sign("y_rwtechsign", "sign_tech_icon.png", true),
	item("y-chip-2", "icons/chip2-icon.png", 250, "y_parts_e", "ac-2", {icon_size = 96, weight = 2 * kg}),
	item("y-chip-1", "icons/chip1-icon.png", 250, "y_parts_e", "ac-1"),
	item("y-basic-t2-mf", "icons/maschine-frame-2_icon.png", 50, "y-parts", "p-g5"),
	item("y-basic-t1-mf", "icons/maschine-frame_icon.png", 50, "y-parts", "p-g4"),
	item("yi_magnetron", "icons/magnetron_icon.png", 100, "y-parts", "a"),
	item("y_gauge", "icons/gauge.png", 100, "y_refine_parts", "a", {group = "yuoki_liquids"}),
	sign("ye_science_blue", "sign_science_icon.png", false),
	item("y-crystal2", "icons/crystal_2.png", 800, "y-raw-material", "a", {weight = 1.25 * kg}),
	item("y_quantrinum_infused", "icons/quantrinum_charged_icon.png", 25, "y-raw-material", "a"),
	item("y_crystal2_combined", "icons/blue_style.png", 250, "y-raw-material", "a", {weight = 4 * kg}),
	item("y_usedcatalyst", "icons/icon_spcat32.png", 300, "y_refine_material", "ca", {group = "yuoki_liquids"}),
	item("y-bluegear", "icons/bluegear_icon.png", 150, "y-parts", "p-g1"),
	item("y-dirt", "icons/dirt_32.png", 5000, "yuoki-archaeology", "a"),
	item("y_organic_dust", "icons/sawdust_32.png", 700, "y_refine_material", "a1", {group = "yuoki_liquids"}),
	item("y-raw-fuelnium", "icons/crystal_energy.png", 500, "y-raw-material", "a", {weight = 2 * kg}),
	item("y_catalyst_ft", "icons/icon_ftcat32.png", 320, "y_refine_material", "cc", {group = "yuoki_liquids"}),
	item("y_catalyst_bp", "icons/icon_bpcat28.png", 280, "y_refine_material", "cb", {group = "yuoki_liquids"}),
	item("y_structure_element", "icons/structur_element.png", 150, "y-parts", "p-g2"),
	item("y-heat-pipe", "icons/heat_pipe_icon.png", 150, "y-parts", "p-g6"),
	item("y-crystal-cnd", "icons/crystal_3.png", 500, "y-raw-material", "a", {weight = 20 * kg}),
	item("y-coal-dust", "icons/coal-dust.png", 100, "y-fuel", "a", {fuel_value = "3MJ", fuel_categories = {"chemical"}}),
	item("y-fame", "icons/fame-icon.png", 100, "y-stargate-f", "a", {auto_recycle = false}),
	item("y_structure_vessel", "icons/vessel_structure64_icon.png", 100, "y-parts", "p-g3"),
	item("y-quantrinum", "icons/quantrinum_icon.png", 25, "y-raw-material", "w-quantrinum", {weight = 40 * kg}),
	item("y-unicomp-a2", "icons/unicomp_icon.png", 500, "y-raw-material", "a", {auto_recycle = false, weight = 2 * kg}),
	-- Currency, not a burner fuel.
	item("y-infused-uca2", "icons/infused_uca2.png", 50, "y-fuel", "a"),
})

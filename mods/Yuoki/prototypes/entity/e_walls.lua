-- Vitduo is the only Yuoki wall in Paranoidal.
local function picture(file)
	return {{
		filename = "__Yuoki__/graphics/entity/wall_force/" .. file,
		priority = "extra-high", width = 48, height = 48, shift = {0.2, 0},
	}}
end

local wall = {
	type = "wall",
	name = "y-wall-forcefield",
	icon_size = 64,
	icon = "__Yuoki__/graphics/icons/wall-forcefield-icon.png",
	flags = { "placeable-neutral", "player-creation" },
	collision_box = { { -0.29, -0.29 }, { 0.29, 0.29 } },
	selection_box = { { -0.5, -0.5 }, { 0.5, 0.5 } },
	minable = { mining_time = 0.2, result = "y-wall-forcefield" },
	max_health = 800,
	corpse = "wall-remnants",
	repair_sound = { filename = "__base__/sound/manual-repair-simple.ogg" },
	mined_sound = { filename = "__base__/sound/deconstruct-bricks.ogg" },
	repair_speed_modifier = 2,
	fast_replaceable_group = "wall",
	vehicle_impact_sound = { filename = "__base__/sound/car-stone-impact.ogg", volume = 1 },
	connected_gate_visualization = {
		filename = "__core__/graphics/arrows/underground-lines.png",
		priority = "high", width = 64, height = 64, scale = 0.5,
	},
	circuit_connector = circuit_connector_definitions["wall"],
	circuit_wire_max_distance = default_circuit_wire_max_distance,
	default_output_signal = { type = "virtual", name = data.is_demo and "signal-green" or "signal-G" },
	attack_reaction = {{
		range = 3, damage_type = "physical", reaction_modifier = 0.25,
		action = {
			type = "direct",
			action_delivery = {
				{
					type = "instant",
					target_effects = {
						{ type = "create-sticker", sticker = "stun-sticker" },
						{ type = "push-back", distance = 1 },
					},
				},
				{
					type = "beam", beam = "electric-beam-no-sound", max_length = 1,
					duration = 1, source_offset = { 0, -1.31439 },
				},
			},
		},
	}},
	resistances = {
		{ type = "physical", decrease = 5, percent = 90 },
		{ type = "explosion", decrease = 2, percent = 50 },
		{ type = "fire", percent = 100 },
		{ type = "acid", percent = 80 },
	},
	pictures = {
		single = picture("wf_single.png"), straight_vertical = picture("wf_ns.png"),
		straight_horizontal = picture("wf_we.png"), corner_right_down = picture("wf_cr.png"),
		corner_left_down = picture("wf_cl.png"), t_up = picture("wf_single.png"),
		ending_right = picture("wf_el.png"), ending_left = picture("wf_er.png"),
	},
}

if not data.is_demo then
	local offsets = { top = {0, -30}, right = {12, -23}, bottom = {0, -17}, left = {-12, -23} }
	for color, channel in pairs({ green = "g", red = "r" }) do
		local diode = "wall_diode_" .. color
		wall[diode] = table.deepcopy(data.raw.wall["stone-wall"][diode])
		for side, offset in pairs(offsets) do
			wall[diode .. "_light_" .. side] = {
				minimum_darkness = 0.3, color = { [channel] = 1 },
				shift = util.by_pixel(offset[1], offset[2]), size = 1, intensity = 0.3,
			}
		end
	end
end

data:extend({wall})

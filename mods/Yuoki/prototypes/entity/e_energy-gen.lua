-- Steam and mechanical-force generators. All efficiencies are at most 1:
-- feeding an electric boiler back through a generator must not create energy.
local graphics = "__Yuoki__/graphics/"
local function sheet(file, width, height, frames, columns, shift, scale, speed)
	return {
		filename = graphics .. "entity/" .. file, width = width, height = height,
		frame_count = frames, line_length = columns, shift = shift, scale = scale, animation_speed = speed,
	}
end

local function generator(name, spec)
	local x, y = spec.collision[1], spec.collision[2]
	local w, h = spec.selection[1], spec.selection[2]
	local port = h - 0.5
	return {
		type = "generator", name = name, icon = graphics .. spec.icon, icon_size = 64,
		flags = {"placeable-neutral", "player-creation"}, minable = {mining_time = 1, result = name},
		max_health = spec.health, corpse = spec.corpse, fast_replaceable_group = spec.replace_group,
		resistances = spec.fire and {{type = "fire", percent = spec.fire}},
		collision_box = {{-x, -y}, {x, y}}, selection_box = {{-w, -h}, {w, h}},
		effectivity = spec.effectivity, fluid_usage_per_tick = spec.usage, maximum_temperature = spec.temperature,
		fluid_box = {
			volume = 200, production_type = "input-output", filter = spec.fluid,
			pipe_connections = {
				{flow_direction = "input-output", direction = defines.direction.south, position = {0, port}},
				{flow_direction = "input-output", direction = defines.direction.north, position = {0, -port}},
			},
		},
		energy_source = {type = "electric", usage_priority = spec.priority or "secondary-output"},
		pictures = {
			north = {animation = spec.vertical}, east = {animation = spec.horizontal},
			south = {animation = spec.vertical}, west = {animation = spec.horizontal},
		},
	}
end

local function small_generator(name, icon, priority, horizontal, vertical)
	return generator(name, {
		icon = "entity/energy-t2/" .. icon, health = 300, corpse = "small-remnants", fire = 70,
		collision = {1.3, 0.9}, selection = {1.5, 1}, priority = priority,
		fluid = "y-mechanical-force", effectivity = 0.95, usage = 0.0668, temperature = 150,
		horizontal = horizontal, vertical = vertical,
	})
end

-- Alien flux powers both collectors and the Stirling dish equally day and night.
local function panel(name, icon, power, radius, picture)
	local small = radius == 1
	local edge = radius - (small and 0.25 or 0.3)
	picture.filename = graphics .. "entity/" .. picture.filename
	picture.priority = "high"
	return {
		type = "solar-panel", name = name, icon_size = 64, icon = graphics .. icon,
		flags = {"placeable-neutral", "player-creation"}, minable = {mining_time = small and 0.5 or 1, result = name},
		max_health = small and 150 or 500, corpse = "medium-remnants",
		collision_box = {{-edge, -edge}, {edge, edge}}, selection_box = {{-radius, -radius}, {radius, radius}},
		energy_source = {type = "electric", usage_priority = "solar"}, picture = picture,
		production = power, performance_at_day = 1, performance_at_night = 1,
	}
end

data:extend({
	generator("y-obninsk-turbine", {
		icon = "icons/rensuir-turbine_icon.png", health = 500, corpse = "big-remnants", replace_group = "steam-engine",
		collision = {1.3, 1.3}, selection = {1.5, 1.5}, priority = "primary-output",
		fluid = "steam", effectivity = 1, usage = 2, temperature = 500,
		horizontal = sheet("rens_ah.png", 120, 96, 18, 9, {0, 0}),
		vertical = sheet("rens_av.png", 96, 128, 18, 18, {0, 0}),
	}),
	generator("y-notfall-generator-s2", {
		icon = "entity/energy-t2/lt-v2p-icon.png", health = 300, corpse = "small-remnants", fire = 70,
		collision = {1.3, 0.9}, selection = {1.5, 1},
		fluid = "steam", effectivity = 1, usage = 0.75, temperature = 165,
		horizontal = sheet("energy-t2/ss800h_sheet.png", 256, 256, 16, 4, {1, 0.325}, 0.5),
		vertical = sheet("energy-t2/ss800v_sheet.png", 256, 256, 16, 4, {0.5, 0}, 0.5),
	}),
	small_generator("y-seg", "seg-s_icon.png", "secondary-output",
		sheet("energy-t2/seg-ha-s2.png", 80, 90, 18, 18, {0.1, 0.1875}),
		sheet("energy-t2/seg-va-s.png", 112, 96, 18, 18, {0.4, 0.25})),
	small_generator("y-seg-p", "seg-p_icon.png", "primary-output",
		sheet("energy-t2/segn_we_sheet.png", 256, 256, 4, 4, {1, 0.125}, 0.5, 0.5),
		sheet("energy-t2/segn_ns_sheet.png", 256, 256, 4, 4, {0.5, 0.1875}, 0.5, 0.5)),
	generator("y-meg-s", {
		icon = "entity/energy-t2/meg-s-icon.png", health = 400, corpse = "small-remnants",
		collision = {2.3, 1.25}, selection = {2.5, 1.5},
		fluid = "y-mechanical-force", effectivity = 0.95, usage = 0.1333334, temperature = 150,
		horizontal = sheet("energy-t2/meg_219_ew_sheet.png", 192, 192, 16, 4, {0.46875, 0.34375}),
		vertical = sheet("energy-t2/meg_219_ns_sheet.png", 192, 192, 16, 4, {0.46875, -0.46875}),
	}),
	generator("y-beg", {
		icon = "entity/energy-t2/beg_icon.png", health = 300, corpse = "big-remnants", fire = 70,
		collision = {2.3, 1.3}, selection = {2.5, 1.5},
		fluid = "y-mechanical-force", effectivity = 0.92, usage = 0.25, temperature = 150,
		horizontal = sheet("energy-t2/beg-hac.png", 96, 160, 18, 18, {0, 0}),
		vertical = sheet("energy-t2/beg-vac.png", 160, 120, 18, 9, {0.015, 0}),
	}),
	generator("y-heg", {
		icon = "entity/energy-t2/heg-icon.png", health = 500, corpse = "big-remnants", fire = 70,
		collision = {3.3, 1.3}, selection = {3.5, 1.5},
		fluid = "y-mechanical-force", effectivity = 0.88, usage = 0.375, temperature = 150,
		horizontal = sheet("energy-t2/heg-ha.png", 100, 224, 18, 18, {0, 0}),
		vertical = sheet("energy-t2/heg-va.png", 224, 146, 18, 9, {0, -0.35}),
	}),
	panel("y-stirling-solar-dish", "icons/stir-solar-dish-icon.png", "30kW", 1,
		{filename = "stir-solar-dish.png", width = 128, height = 128, scale = 0.5, shift = {0, 0}}),
	panel("y_alien_solar", "entity/yi_alien_solar_icon.png", "1.5MW", 4,
		{filename = "solar_1_r21.png", width = 320, height = 320, shift = {1, -0.75}}),
	panel("y_alien_solar2", "entity/yi_alien_solar2_icon.png", "3MW", 5,
		{filename = "solar_2_r20.png", width = 384, height = 384, shift = {1, -0.75}}),
})

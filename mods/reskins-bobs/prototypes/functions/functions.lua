-- Copyright (c) 2024 Kirazy
-- Part of Artisanal Reskins: Bob's Mods
--
-- See LICENSE in the project directory for license information.

local bob = reskins.bobs
local setting = reskins.lib.settings.get_value
bob.directory = "__reskins-bobs__"

local custom_furnaces = setting("reskins-bobs-do-custom-furnace-variants")
bob.furnace_tint_index = {
	standard = custom_furnaces and setting("reskins-bobs-standard-furnace-color") or util.color("#ffb700"),
	mixing = custom_furnaces and setting("reskins-bobs-mixing-furnace-color") or util.color("#00bfff"),
	chemical = custom_furnaces and setting("reskins-bobs-chemical-furnace-color") or util.color("#f21f0c"),
}

-- Fuel names select the icon even when color comes from the tier. Keep three
-- independent entries, but just one uranium color when the fuel is shared.
local reactors = require("__reskins-bobs__.prototypes.functions.reactor-tiers")
local revamp = setting("bobmods-revamp-nuclear")
local second_fuel, third_fuel = reactors.fuels(revamp)
local fuel_colors = revamp and setting("reskins-bobs-do-bobrevamp-reactor-color")
local uranium = fuel_colors and util.color("#3acc0b") or nil
bob.nuclear_reactor_index = {
	["nuclear-reactor"] = { name = "uranium", tint = uranium },
	["bob-nuclear-reactor-2"] = { name = second_fuel, tint = uranium },
	["bob-nuclear-reactor-3"] = { name = third_fuel, tint = uranium },
}
if revamp == true and fuel_colors then
	bob.nuclear_reactor_index["bob-nuclear-reactor-2"].tint = util.color("#cca500")
	bob.nuclear_reactor_index["bob-nuclear-reactor-3"].tint = util.color(third_fuel == "deuterium-blue" and "#008ed0" or "#d00049")
end

-- ROBOT PARTICLE AND DEATH ANIMATIONS

-- Run through the directions as animation frames. Create the reverse copy
-- only after conversion; neither particle variant may mutate the flying robot.
local function animate(layer, shift)
	layer.frame_count, layer.direction_count = layer.direction_count, nil
	layer.animation_speed = 1
	layer.shift = util.add_shift(layer.shift, shift)
end

local function death_animations(source, shift)
	local forward = util.copy(source)
	if forward.layers then
		for _, layer in pairs(forward.layers) do animate(layer, shift) end
	else
		animate(forward, shift)
	end
	local reverse = util.copy(forward)
	if reverse.layers then
		for _, layer in pairs(reverse.layers) do layer.run_mode = "backward" end
	else
		reverse.run_mode = "backward"
	end
	return { forward, reverse }
end

local function fallback_particle(prototype)
	return {
		type = "optimized-particle",
		movement_modifier = 0.95,
		life_time = 1000,
		regular_trigger_effect_frequency = 2,
		regular_trigger_effect = {
			{
				type = "create-trivial-smoke", smoke_name = "smoke-fast",
				starting_frame_deviation = 5, probability = 0.5,
			},
			{
				type = "create-particle", particle_name = "spark-particle",
				tail_length = 10, tail_length_deviation = 5, tail_width = 5,
				probability = 0.2, initial_height = 0.2,
				initial_vertical_speed = 0.15, initial_vertical_speed_deviation = 0.05,
				speed_from_center = 0.1, speed_from_center_deviation = 0.05,
				offset_deviation = { { -0.25, -0.25 }, { 0.25, 0.25 } },
			},
		},
		ended_on_ground_trigger_effect = {
			type = "create-entity", entity_name = prototype.name .. "-remnants",
			offsets = { { 0, 0 } },
		},
	}
end

local function spiral(particle_name, expired)
	return {
		type = "create-particle", particle_name = particle_name,
		initial_height = 1.8, initial_vertical_speed = 0,
		frame_speed = expired and 0.5 or 1, frame_speed_deviation = 0.5,
		speed_from_center = 0, speed_from_center_deviation = expired and 0.1 or 0.2,
		offset_deviation = { { -0.01, -0.01 }, { 0.01, 0.01 } }, offsets = { { 0, 0.5 } },
	}
end

---Creates the death spiral and links it to the prototype.
---@param prototype data.CombatRobotPrototype|data.RobotWithLogisticInterfacePrototype
function bob.make_robot_particle(prototype)
	local particle_name = prototype.name .. "-dying-particle"
	local native_name = prototype.type .. "-dying-particle"
	local particles = data.raw["optimized-particle"]
	local donor = particles[particle_name] or particles[native_name]
	local particle
	if donor then
		-- The native particle also plays an impact sound. Preserve its other
		-- effects and detach the list before retargeting the corpse for a tier.
		particle = util.copy(donor)
		local ground = particle.ended_on_ground_trigger_effect or {}
		for _, effect in ipairs(ground.type and { ground } or ground) do
			if effect.type == "create-entity" and effect.entity_name == prototype.type .. "-remnants" then
				effect.entity_name = prototype.name .. "-remnants"
			end
		end
	else
		particle = fallback_particle(prototype)
	end
	particle.name = particle_name
	particle.pictures = death_animations(prototype.in_motion, { 0, 0 })
	particle.shadows = death_animations(prototype.shadow_in_motion, { -0.75, -0.40 })
	data:extend({ particle })

	-- The base flying robots already have the spiral followed by two
	-- play-sound effects. Bob tiers inherit that list by reference or copy.
	local dying, found = prototype.dying_trigger_effect or {}, false
	local effects = util.copy(dying.type and { dying } or dying)
	for _, effect in ipairs(effects) do
		if effect.type == "create-particle" and (effect.particle_name == native_name or effect.particle_name == particle_name) then
			effect.particle_name, found = particle_name, true
		end
	end
	if not found then effects[#effects + 1] = spiral(particle_name, false) end
	prototype.dying_trigger_effect = effects
	if prototype.type ~= "combat-robot" then return end

	-- Only replace Bob's stock visual; preserve custom deliveries and targets.
	local stock = { type = "direct", action_delivery = { type = "instant",
		source_effects = { type = "create-entity", entity_name = "explosion" } } }
	local expire = { type = "direct", action_delivery = { type = "instant", source_effects = spiral(particle_name, true) } }
	local original = prototype.destroy_action
	if not original or table.compare(stock, original) then
		prototype.destroy_action = expire
	else
		local actions = util.copy(original.type and { original } or original)
		for _, action in ipairs(actions) do if table.compare(action, expire) then return end end
		actions[#actions + 1] = expire
		prototype.destroy_action = actions
	end
end

-- Public entry points used by the assembly and compatibility passes.
local assembly = require("__reskins-bobs__.prototypes.functions.assembly-graphics")
bob.assembly_pipe_pictures = assembly.assembly_pipe_pictures
bob.furnace_pipe_pictures = assembly.furnace_pipe_pictures

-- MINING DRILL FUNCTIONS
-- Keep our own copies: other mods can replace the vanilla globals.
local drill = "__base__/graphics/entity/electric-mining-drill/electric-mining-drill-"
local function smoke(filename, width, height, x, y)
	return {
		priority = "high", filename = drill .. filename, line_length = 6,
		width = width, height = height, frame_count = 30, animation_speed = 0.4,
		shift = util.by_pixel(x, y), scale = 0.5,
	}
end

function bob.electric_mining_drill_smoke()
	return smoke("smoke.png", 48, 72, 0, 3)
end

function bob.electric_mining_drill_smoke_front()
	return smoke("smoke-front.png", 148, 132, -3, 9)
end

-- Extend, drill for fifteen cycles, then retract. While the drill head
-- spins the shadow sheet stays on frame 21. Both sequences last 195 frames.
local function drill_sequence(shadow)
	local sequence = { 1, 1 }
	for frame = 1, 20 do sequence[#sequence + 1] = frame end
	for cycle = 1, 15 do
		for frame = 21, 30 do sequence[#sequence + 1] = shadow and 21 or frame end
	end
	for frame = 21, 1, -1 do sequence[#sequence + 1] = frame end
	sequence[#sequence + 1], sequence[#sequence + 2] = 1, 1
	return sequence
end

bob.electric_drill_animation_sequence = drill_sequence(false)
bob.electric_drill_animation_shadow_sequence = drill_sequence(true)

function bob.electric_mining_drill_status_leds_working_visualisation()
	local tint = { 1, 1, 1 }
	local function led(direction, width, height, x, y)
		return {
			filename = drill .. direction .. "-light.png", width = width, height = height,
			tint = tint, draw_as_glow = true, shift = util.by_pixel(x, y), scale = 0.5,
		}
	end
	return {
		apply_tint = "status", always_draw = true,
		north_animation = led("N", 32, 32, 26, -48),
		east_animation = led("E", 32, 34, 38, -32),
		south_animation = led("S", 38, 46, 26, 26),
		west_animation = led("W", 32, 34, -39, -32),
	}
end

local function drill_light(t)
	t.north_position = { 0.8, -1.5 }
	t.east_position = { 1.2, -1 }
	t.south_position = { 0.8, 0.8 }
	t.west_position = { -1.2, -1 }
	return t
end

bob.electric_mining_drill_primary_light = drill_light({
	light = { intensity = 1, size = 3, color = { r = 1, g = 1, b = 1 }, minimum_darkness = 0.1 },
})
bob.electric_mining_drill_secondary_light = drill_light({
	always_draw = true,
	apply_tint = "status",
	light = { intensity = 0.2, size = 2, color = { r = 1, g = 1, b = 1 }, minimum_darkness = 0.1 },
})

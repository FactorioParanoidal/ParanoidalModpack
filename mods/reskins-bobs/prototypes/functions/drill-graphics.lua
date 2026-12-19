-- Copyright (c) 2024 Kirazy. See LICENSE.md.
-- Bob and Semi-Classic use the same moving parts and timing, but their frame
-- geometry, layer order, area overrides and fluid windows are different.
local family = require("__reskins-bobs__.prototypes.functions.mining-family")
local layer = family.layer
local bob = reskins.bobs
local dirs = { north = "N", east = "E", south = "S", west = "W" }
local function animated(sprite, count, line, sequence)
	sprite.frame_count, sprite.line_length, sprite.frame_sequence = count, line, sequence
	return sprite
end

local function tinted_layers(skin, folder, suffix, geometry, tint, speed)
	local stem = skin.root .. folder .. "/electric-mining-drill" .. suffix
	local body = stem .. "-baked"
	if skin.semi then
		local source = folder == "drill" and skin.machine or skin.machine .. "remnants/"
		body = source .. "electric-mining-drill" .. suffix
	end
	local mask = layer(stem .. "-mask", geometry, speed)
	mask.tint = tint
	local layers = { layer(body, geometry, speed), mask }
	if skin.semi then
		layers[3] = layer(stem .. "-highlights", geometry, speed)
		layers[3].blend_mode = reskins.lib.settings.blend_mode
	else
		mask.blend_mode = "additive"
	end
	return layers
end

local function head(skin, speed, tint, horizontal, front)
	local name = horizontal and "-horizontal" or ""
	local part = front and skin.tip or (horizontal and skin.horizontal or skin.vertical)
	local layers = tinted_layers(skin, "drill", name .. (front and "-front" or ""), part, tint, speed)
	for _, sprite in ipairs(layers) do animated(sprite, 30, 6, bob.electric_drill_animation_sequence) end
	local shadow = layer(skin.machine .. "electric-mining-drill" .. name .. "-shadow", horizontal and skin.side_shadow or skin.shadow, speed)
	shadow.draw_as_shadow = true
	layers[#layers + 1] = animated(shadow, 21, 7, bob.electric_drill_animation_shadow_sequence)
	return { layers = layers }
end

local function dust(front, positions)
	local visual = {
		constant_speed = true, synced_fadeout = true, align_to_waypoint = true, apply_tint = "resource-color",
		animation = front and bob.electric_mining_drill_smoke_front() or bob.electric_mining_drill_smoke(),
	}
	if positions then
		visual.north_position, visual.south_position = { 0, 0.25 }, { 0, 0.25 }
		visual.east_position, visual.west_position = { 0, 0 }, { 0, 0 }
	end
	return visual
end

local function directional_dust()
	return { constant_speed = true, fadeout = true, apply_tint = "resource-color" }
end

local fluids = {
	{ "window-background" }, { "fluid-background", "input-fluid-base-color" }, { "fluid-flow", "input-fluid-flow-color" },
}
local function windows(skin, speed, index, bottom)
	local channel = fluids[index]
	local visual = { always_draw = true, apply_tint = channel[2], secondary_draw_order = bottom and index - 50 or nil }
	local geometry = bottom and skin.bottom or skin.front
	for direction, parts in pairs(geometry) do
		local file = skin.machine .. "electric-mining-drill-" .. dirs[direction] .. "-wet-" .. channel[1]
		if parts.foreground then file = file .. "-front" end
		visual[direction .. "_animation"] = { layers = { layer(file, parts[index], speed) } }
	end
	return visual
end

local function graphics(skin, original, wet, area, tint, speed)
	-- Retain waypoints, frozen art and other fields. Never update a shared set in place.
	local g = {}
	for key, value in pairs(original) do g[key] = value end
	g.drilling_vertical_movement_duration = 10 / speed
	g.shift_animation_waypoint_stop_duration = 195 / speed
	g.shift_animation_transition_duration = 30 / speed
	local frames, smoke1, smoke2 = {}, directional_dust(), directional_dust()
	local rear = { always_draw = true, animated_shift = true }
	local front = { always_draw = true, animated_shift = true }
	local cover = { always_draw = true }
	local suffix = wet and "-wet" or ""
	local geometry = wet and skin.wet or skin.dry
	local area_root = area and (skin.root .. "area-frame/") or skin.machine
	for direction, letter in pairs(dirs) do
		local rects = geometry[direction]
		local part = "electric-mining-drill-" .. letter
		local stem = skin.machine .. part
		local frame = (rects.fixed and skin.machine or area_root) .. part
		local body = layer(frame .. suffix, rects[1], speed)
		local shadow = layer(stem .. suffix .. "-shadow", rects[2], speed)
		body.repeat_count, shadow.repeat_count, shadow.draw_as_shadow = 5, 5, true
		local layers = { body }
		local outlet = ((letter == "S" or (skin.semi and letter == "N")) and area_root or skin.machine) .. part
		local output = animated(layer(outlet .. "-output", skin.output[direction], speed), 5, 5)
		if letter ~= "S" then layers[2] = output end
		layers[#layers + 1] = shadow
		frames[direction] = { layers = layers }

		local key = direction .. "_animation"
		local plume = letter == "N" and smoke1 or smoke2
		plume[key] = { layers = { animated(layer(stem .. "-smoke", skin.smoke[direction], speed), 10, 5) } }
		local side = letter == "E" or letter == "W"
		rear[key] = head(skin, speed, tint, side, false)
		if side then front[key] = head(skin, speed, tint, true, true) end
		if rects[3] then
			local fascia = layer((letter == "N" and stem or area_root .. part) .. suffix .. "-front", rects[3], speed)
			if letter == "S" then
				fascia.repeat_count = 5
				cover[key] = { layers = { output, fascia } }
			elseif wet then
				cover[key] = { layers = { fascia } }
			else
				cover[key] = fascia
			end
		end
	end
	g.animation = frames
	local list = { dust(false, true), smoke1, rear, dust(true, not wet or skin.semi), smoke2 }
	local function add(visual) list[#list + 1] = visual end
	if skin.semi then
		if wet then
			for i = 1, 3 do
				add(windows(skin, speed, i, true))
				add(windows(skin, speed, i, false))
			end
		end
		add(cover)
		add(front)
		add(electric_mining_drill_status_leds_working_visualisation())
		add({
			light = { intensity = 1, size = 2, color = { r = 1, g = 1, b = 1 } },
			north_position = { 1, -2 }, east_position = { 1.5, -1.5 }, south_position = { 1, 0.5 }, west_position = { -1.5, -1.5 },
		})
	else
		if wet then for i = 1, 3 do add(windows(skin, speed, i, true)) end end
		add(front)
		if wet then for i = 1, 3 do add(windows(skin, speed, i, false)) end end
		add(cover)
		add(bob.electric_mining_drill_status_leds_working_visualisation())
		add(util.copy(bob.electric_mining_drill_secondary_light))
	end
	g.working_visualisations = list
	return g
end

return function(skin)
	family.drills(skin.semi and "semi-classic-mining-drill" or "mining", function(entity, area, tint, speed)
		local remnant = data.raw.corpse[entity.name .. "-remnants"]
		if remnant then
			local layers = tinted_layers(skin, "remnants", "-remnants", { 356, 328, 7, -0.5 }, tint)
			for _, sprite in ipairs(layers) do sprite.direction_count, sprite.priority = 1, nil end
			remnant.animation = make_rotated_animation_variations_from_sheet(4, { layers = layers })
		end
		if entity.graphics_set then entity.graphics_set = graphics(skin, entity.graphics_set, false, area, tint, speed) end
		if entity.wet_mining_graphics_set then
			entity.wet_mining_graphics_set = graphics(skin, entity.wet_mining_graphics_set, true, area, tint, speed)
		end
	end)
end

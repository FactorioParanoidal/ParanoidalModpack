-- Copyright (c) 2024 Kirazy. See LICENSE.
-- Assembly machines and furnaces. Only geometry and filenames are shared;
-- the Mini-Machines pass can resize each sprite and its shift separately.
local graphics = {}
local root = "__reskins-bobs__/graphics/entity/assembly/"

local function layer(filename, priority, width, height, x, y)
	return {
		filename = filename, priority = priority, width = width, height = height,
		shift = util.by_pixel(x, y), scale = 0.5,
	}
end

local function pair(stem, tint, priority, width, height, x, y)
	local base = layer(stem .. "-base-baked.png", priority, width, height, x, y)
	local mask = layer(stem .. "-mask.png", priority, width, height, x, y)
	mask.tint, mask.blend_mode = tint, "additive"
	return { layers = { base, mask } }
end

local machine_pipe = root .. "assembling-machine/pipes/assembling-machine-pipe-"
local furnace_pipe = root .. "electric-furnace/pipes/electric-furnace-pipe-"

function graphics.assembly_pipe_pictures(tint)
	return {
		north = pair(machine_pipe .. "N", tint, "extra-high", 71, 38, 2.25, 13.5),
		east = pair(machine_pipe .. "E", tint, "extra-high", 42, 76, -24.5, 1),
		south = pair(machine_pipe .. "S", tint, "extra-high", 88, 61, 0, -31.25),
		west = pair(machine_pipe .. "W", tint, "extra-high", 39, 73, 25.75, 1.25),
	}
end

function graphics.furnace_pipe_pictures(tint)
	return {
		-- The north connection has no mask, not even with custom colors.
		north = layer(furnace_pipe .. "N-base.png", "extra-high", 70, 26, 2.5, 10),
		east = pair(furnace_pipe .. "E", tint, "extra-high", 30, 70, -20.5, 3),
		south = pair(furnace_pipe .. "S", tint, "extra-high", 76, 58, 0.5, -30.5),
		west = pair(furnace_pipe .. "W", tint, "extra-high", 22, 68, 21.5, 2),
	}
end

-- All rectangles are width, height, shift x, shift y in pixels.
function graphics.furnace(name, body, shadow, remnants, reflection)
	local path = root .. name .. "/"
	local skin = {}

	function skin.animation(image, tint)
		local animation = pair(path .. image, tint, "high", body[1], body[2], body[3], body[4])
		local file = name == "electric-furnace" and name or "shadows/" .. image
		local shade = layer(path .. file .. "-shadow.png", "high", shadow[1], shadow[2], shadow[3], shadow[4])
		shade.draw_as_shadow = true
		animation.layers[3] = shade
		return animation
	end

	-- Electric remnants have different base and mask rectangles and stay local.
	if remnants then
		function skin.remnant(image, tint)
			local count = image == name and 1 or 4
			local animation = pair(path .. "remnants/" .. image .. "-remnants", tint, nil,
				remnants[1], remnants[2], remnants[3], remnants[4])
			for _, sprite in ipairs(animation.layers) do
				sprite.line_length, sprite.direction_count = count, count
			end
			return animation
		end
	end

	function skin.reflection()
		return {
			pictures = {
				filename = "__base__/graphics/entity/" .. name .. "/" .. name .. "-reflection.png",
				priority = "extra-high", width = reflection[1], height = reflection[2],
				shift = util.by_pixel(reflection[3], reflection[4]), variation_count = 1, scale = 5,
			},
			rotate = false, orientation_to_variation = false,
		}
	end
	return skin
end

function graphics.clear_recipe_pipes(entity)
	if not entity.fluid_boxes then return end
	entity.fluid_boxes_off_when_no_fluid_recipe = false
	for _, box in pairs(entity.fluid_boxes) do box.pipe_picture = nil end
end

-- A missing direction hides the effect. "full" means an unobstructed view.
function graphics.flicker(make, views)
	local effect = { fadeout = true, effect = "flicker" }
	if not views then
		effect.animation = make()
	else
		for direction, view in pairs(views) do
			effect[direction .. "_animation"] = make(view ~= "full" and view or nil)
		end
	end
	return effect
end

function graphics.disable_burner_light(entity)
	entity.energy_source.light_flicker = {
		color = { 0, 0, 0 }, minimum_light_size = 0, light_intensity_to_size_coefficient = 0,
	}
end

return graphics

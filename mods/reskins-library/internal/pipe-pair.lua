-- Copyright (c) 2024 Kirazy
-- Part of Artisanal Reskins: Library. See LICENSE.md for license information.

local lib = reskins.lib
local sprites = lib.sprites.pipes
local particles = { medium = 1, small = 2 }

local function finish(prototype, material, tier, tint, remnants)
	local inputs = { type = prototype.type, base_entity_name = prototype.type, particles = particles, tint = tint }
	lib.create_explosions_and_particles(prototype.name, inputs)
	local corpse = lib.create_remnant(prototype.name, inputs)
	corpse.animation = remnants(material)
	lib.icons.assign_deferrable_icon(lib.icons.pipes.get_icon(prototype, material, tier))
end

---Keep Bob's data-stage skin and Angel's optional data-updates override in
---their original stages. Skip incomplete families rather than mixing skins.
return function(prefix, material, tier, color)
	local pipe = data.raw.pipe[prefix .. "-pipe"]
	local ground = data.raw["pipe-to-ground"][prefix .. "-pipe-to-ground"]
	if not pipe or not ground then return end
	local tint = util.color(color)
	pipe.pictures = sprites.get_pipe(material)
	pipe.horizontal_window_bounding_box = { { -0.25, -0.28125 }, { 0.25, 0.15625 } }
	pipe.vertical_window_bounding_box = { { -0.28125, -0.5 }, { 0.03125, 0.125 } }
	finish(pipe, material, tier, tint, sprites.get_pipe_remnants)
	ground.pictures = sprites.get_pipe_to_ground(material)
	ground.fluid_box.pipe_covers = sprites.get_pipe_covers(material)
	finish(ground, material, tier, tint, sprites.get_pipe_to_ground_remnants)
end

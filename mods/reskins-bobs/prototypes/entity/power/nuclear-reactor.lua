-- Copyright (c) 2024 Kirazy. See LICENSE.
local power = reskins.bobs and reskins.bobs.triggers.power
if not (power and power.entities and power.nuclear) then return end

local lib = reskins.lib
local materials = require("__reskins-bobs__.prototypes.functions.reactor-tiers").materials
local inputs = {
	type = "reactor", icon_name = "nuclear-reactor", base_entity_name = "nuclear-reactor",
	mod = "bobs", group = "power",
}
local reactors = {
	["nuclear-reactor"] = { tier = 1, prog_tier = 3, material = materials[1] },
	["bob-nuclear-reactor-2"] = { tier = 2, prog_tier = 4, material = materials[2] },
	["bob-nuclear-reactor-3"] = { tier = 3, prog_tier = 5, material = materials[3] },
}
local path = "__reskins-bobs__/graphics/entity/power/nuclear-reactor/"
local remnants = path .. "remnants/nuclear-reactor-remnants"

local function vessel(filename)
	return { filename = filename, width = 302, height = 318, scale = 0.5, shift = util.by_pixel(-5, -7) }
end

local function remnant(filename)
	return {
		filename = filename, width = 410, height = 396, direction_count = 1,
		shift = util.by_pixel(7, 4), scale = 0.5,
	}
end

local function stack(make, stem, tint, pipes)
	local base = make(stem .. "-baked.png")
	local mask = make(stem .. "-mask.png")
	mask.blend_mode, mask.tint = "additive", tint
	return { layers = { base, mask, make(pipes) } }
end

local function patches(pipes, y)
	return { sheet = {
		filename = pipes .. "reactor-connect-patches.png", width = 64, height = 64,
		variation_count = 12, y = y, scale = 0.5,
	} }
end

local function skin(name, tint, material)
	local pipes = path .. "heat-pipes/" .. material .. "/"
	data.raw.corpse[name .. "-remnants"].animation = stack(remnant, remnants, tint, pipes .. "reactor-remnants.png")
	local entity = data.raw.reactor[name]
	entity.picture = stack(vessel, path .. "reactor", tint, pipes .. "reactor-piping.png")
	entity.picture.layers[4] = {
		filename = "__base__/graphics/entity/nuclear-reactor/reactor-shadow.png",
		width = 525, height = 323, scale = 0.5, shift = { 1.625, 0 }, draw_as_shadow = true,
	}
	entity.lower_layer_picture = {
		filename = pipes .. "reactor-base-pipes.png", width = 320, height = 316,
		scale = 0.5, shift = util.by_pixel(-1, -5),
	}
	-- Keep both rows and all twelve columns for later connection layouts.
	entity.connection_patches_connected = patches(pipes)
	entity.connection_patches_disconnected = patches(pipes, 64)
end

lib.set_inputs_defaults(inputs)
local fuel_colors = lib.settings.get_value("bobmods-revamp-nuclear") == true
	and lib.settings.get_value("reskins-bobs-do-bobrevamp-reactor-color") == true
for name, map in pairs(reactors) do
	if not data.raw[inputs.type][name] then goto continue end
	local tier = lib.tiers.get_tier(map)
	inputs.pipe_tier = map.tier
	inputs.fuel = reskins.bobs.nuclear_reactor_index[name]
	lib.create_explosion(name, inputs)
	if fuel_colors then
		inputs.reactor = reskins.bobs.nuclear_reactor_index[name]
		inputs.tint = inputs.reactor.tint
	else
		inputs.reactor = "reactor-" .. tier
		inputs.tint = lib.tiers.get_tint(tier)
	end
	lib.create_particle(name, inputs.base_entity_name, lib.particle_index.big, 1, inputs.tint)
	lib.create_particle(name, inputs.base_entity_name, lib.particle_index.medium, 2, inputs.tint)
	lib.create_remnant(name, inputs)
	skin(name, inputs.tint, map.material)
	inputs.icon_base = "nuclear-reactor-" .. reskins.bobs.nuclear_reactor_index[name].name .. "-" .. map.material
	lib.construct_icon(name, tier, inputs)
	::continue::
end

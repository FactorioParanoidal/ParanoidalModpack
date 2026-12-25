-- Copyright (c) 2024 Kirazy
-- Part of Artisanal Reskins: Library
--
-- See LICENSE.md in the project directory for license information.

local lib = reskins.lib
local util = require("util")
local skin_effects = require("__reskins-library__.internal.skin-effects")
reskins.internal.collect_skin_effects = skin_effects.collect
lib.directory = "__reskins-library__"

---@class ParseInputsInputs
---@field icon_size? data.SpriteSizeType
---@field technology_icon_size? data.SpriteSizeType
---@field make_explosions? boolean
---@field make_remnants? boolean
---@field make_icons? boolean
---@field tier_labels? boolean
---@field make_icon_pictures? boolean

---@class CreateRemnantInputs
---@field base_entity_name string
---@field type string
---@class CreateExplosionInputs : CreateRemnantInputs
---@class CreateExplosionsAndParticlesInputs : CreateExplosionInputs
---@field particles? table<ParticleType, integer>
---@field tint? data.Color
---@class SetupStandardEntityInputs : ParseInputsInputs, CreateExplosionsAndParticlesInputs, ConstructIconInputsOld

---@param inputs ParseInputsInputs
function lib.set_inputs_defaults(inputs)
	inputs.icon_size = inputs.icon_size or 64
	inputs.technology_icon_size = inputs.technology_icon_size or 128
	inputs.make_explosions = inputs.make_explosions ~= false
	inputs.make_remnants = inputs.make_remnants ~= false
	inputs.make_icons = inputs.make_icons ~= false
	inputs.tier_labels = inputs.tier_labels ~= false
	inputs.make_icon_pictures = inputs.make_icon_pictures ~= false
	return inputs
end

---@param name string
---@param tier integer
---@param inputs SetupStandardEntityInputs
function lib.setup_standard_entity(name, tier, inputs)
	lib.set_inputs_defaults(inputs)
	if inputs.make_explosions then lib.create_explosions_and_particles(name, inputs) end
	if inputs.make_remnants then lib.create_remnant(name, inputs) end
	if inputs.make_icons then lib.construct_icon(name, tier, inputs) end
end

local function set_order(prototype, inputs)
	if not prototype then return end
	if inputs.sort_order then prototype.order = inputs.sort_order end
	if inputs.sort_subgroup then prototype.subgroup = inputs.sort_subgroup end
end

---Only touch the skin's own explosion, never an unrelated base prototype.
---@param name string
---@param inputs AssignOrderInputs
function lib.assign_order(name, inputs)
	local entities = data.raw[inputs.type]
	set_order(entities and entities[name], inputs)
	set_order(data.raw.item[name], inputs)
	set_order(data.raw.explosion["ar-" .. name .. "-explosion"], inputs)
	set_order(data.raw.corpse[name .. "-remnants"], inputs)
end

-- Keep the existing public aliases and the direct prototype API in sync.
lib.create_remnant = lib.prototypes.create_remnant
lib.create_explosion = lib.prototypes.create_explosion
lib.particle_index = {
	["tiny-stone"] = "stone-particle-tiny",
	small = "metal-particle-small",
	["small-stone"] = "stone-particle-small",
	medium = "metal-particle-medium",
	["medium-long"] = "long-metal-particle-medium",
	["medium-stone"] = "stone-particle-medium",
	big = "metal-particle-big",
	["big-stone"] = "stone-particle-big",
	["big-tint"] = "metal-particle-big-tint",
}

-- Triggers, deliveries and effects can be singletons or arrays. Preserve
-- the particle-only order used for the preferred indices in skin definitions.
local function collect(node, effects)
	if not node then return end
	if node[1] then
		for _, entry in ipairs(node) do collect(entry, effects) end
	elseif node.action_delivery then
		collect(node.action_delivery, effects)
	elseif node.target_effects then
		collect(node.target_effects, effects)
	elseif node.type == "create-particle" then
		effects[#effects + 1] = node
	elseif node.type == "create-explosion" and not effects.redirect then
		effects.redirect = node
	end
end

local function particle_effects(owner, explosion)
	local effects = {}
	if not explosion then return effects end
	collect(explosion.created_effect, effects)
	local redirect = effects.redirect
	if not redirect or #effects > 0 then return effects end

	-- Belts and pipes redirect to a shared base. Never recolor it in place.
	local source = data.raw.explosion[redirect.entity_name]
	if not source then return effects end
	local name = "ar-" .. explosion.name .. "-base"
	if source.name ~= name then
		source = util.copy(source)
		source.name = name
		skin_effects.extend(owner, source)
		redirect.entity_name = name
	end
	collect(source.created_effect, effects)
	return effects
end

local function matches(effect, suffix)
	local name = effect and effect.particle_name
	if not name or not name:find(suffix, 1, true) then return false end
	if suffix == "metal-particle-medium" and name:find("long-metal-particle-medium", 1, true) then return false end
	if suffix == "metal-particle-big" and name:find("metal-particle-big-tint", 1, true) and not name:find("metal-particle-big-tinted", 1, true) then return false end
	return true
end

local function link_particle(effects, name, base, suffix, key, tint)
	local particle = lib.prototypes.create_particle_by_duplication(name, base, suffix, tint)
	if not particle then return end
	local target = effects[key]
	if not matches(target, suffix) then
		target = nil
		for _, effect in ipairs(effects) do
			if matches(effect, suffix) then target = effect; break end
		end
	end
	if target then target.particle_name = particle.name end
	return particle
end

---Single-particle API, including separate tints per particle and late overrides.
function lib.create_particle(name, base_entity_name, base_particle_name, key, tint)
	local explosion = data.raw.explosion["ar-" .. name .. "-explosion"]
	return link_particle(particle_effects(name, explosion), name, base_entity_name, base_particle_name, key, tint)
end

---@param name string
---@param inputs CreateExplosionsAndParticlesInputs
function lib.create_explosions_and_particles(name, inputs)
	local explosion = lib.create_explosion(name, inputs)
	if not explosion or not inputs.particles or not next(inputs.particles) then return end
	local effects = particle_effects(name, explosion)
	for particle, key in pairs(inputs.particles) do
		local suffix = assert(lib.particle_index[particle], "Неизвестный тип частиц: " .. tostring(particle))
		link_particle(effects, name, inputs.base_entity_name, suffix, key, inputs.tint)
	end
end

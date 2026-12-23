-- Prismatic Belts, Kirazy (MIT). Public data-stage API.
local sheets = require("__prismatic-belts__.prototypes.sheets")
local icons = require("__prismatic-belts__.prototypes.belt-icons")
local related = require("__prismatic-belts__.prototypes.connectables")
---@class PrismaticBelts.Api
local api = { defines = require("__prismatic-belts__.prototypes.defines") }

---@class PrismaticBelts.BeltSpritePreset
---@field belt_animation_set data.TransportBeltAnimationSetWithCorners
---@field remnants_animation data.RotatedAnimationVariations
---@field icon data.IconData
---@field technology_icon data.IconData
---@field tint data.Color

---@class PrismaticBelts.TransportBeltIconInputs
---@field use_three_arrow_variant? boolean
---@field base_tint? data.Color
---@field mask_tint? data.Color
---@field arrow_tint? data.Color

---@class PrismaticBelts.LogisticsTechnologyIconInputs
---@field base_tint? data.Color
---@field mask_tint? data.Color
---@field arrow_tint? data.Color
---@field structure_tint? data.Color

---@class PrismaticBelts.SpriteTintInputs
---@field base_tint? data.Color
---@field tint_base_as_overlay? boolean
---@field mask_tint? data.Color
---@field tint_mask_as_overlay? boolean
---@field omit_mask_layer? boolean
---@field arrow_tint? data.Color
---@field arrow_blend_mode? data.BlendMode
---@field tint_arrow_as_overlay? boolean

---@class PrismaticBelts.TransportBeltAnimationSetInputs: PrismaticBelts.SpriteTintInputs
---@field belt_sprites? PrismaticBelts.Api.Defines.BeltSprites

---@param belt_sprites PrismaticBelts.Api.Defines.BeltSprites
---@return data.RotatedSprite?
function api.get_transport_belt_frozen_patch(belt_sprites) return sheets.frozen(belt_sprites) end

---@param belt_preset PrismaticBelts.Api.Defines.BeltPresets
---@return PrismaticBelts.BeltSpritePreset
function api.get_preset(belt_preset) return sheets.preset(belt_preset) end

---@param inputs PrismaticBelts.LogisticsTechnologyIconInputs
---@return data.IconData[]
function api.get_transport_belt_technology_icon(inputs) return icons.technology(inputs) end

---@param inputs PrismaticBelts.TransportBeltIconInputs
---@return data.IconData[]
function api.get_transport_belt_icon(inputs) return icons.belt(inputs) end

---@param inputs PrismaticBelts.TransportBeltAnimationSetInputs
---@return data.TransportBeltAnimationSetWithCorners
function api.get_transport_belt_animation_set(inputs) return sheets.running(inputs) end

---@param name data.EntityID
---@param inputs PrismaticBelts.SpriteTintInputs
function api.create_or_update_remnants(name, inputs)
	sheets.assign_remains(name, sheets.remains(inputs))
end

---@deprecated Use create_or_update_remnants.
function api.create_remnant(name, inputs) api.create_or_update_remnants(name, inputs) end

---Call before changing the source belt: its old sheet determines the other targets.
---@param transport_belt data.TransportBeltPrototype
---@param animation_set data.TransportBeltAnimationSetWithCorners
---@param icon_inputs? PrismaticBelts.TransportBeltIconInputs
function api.apply_belt_animation_set_and_update_related_connectables(transport_belt, animation_set, icon_inputs)
	related.apply(transport_belt, animation_set, icon_inputs)
end

---@class PrismaticBelts.TransportBeltConnectableEntity
---@field name data.EntityID
---@field type_name "splitter"|"lane-splitter"|"underground-belt"|"loader-1x1"|"loader"

---@class PrismaticBelts.LogisticsTechnologyInputs: PrismaticBelts.LogisticsTechnologyIconInputs
---@field name data.TechnologyID

---@class PrismaticBelts.PresetTransformBeltInputs
---@field preset PrismaticBelts.Api.Defines.BeltPresets
---@field logistics_technology_name? data.TechnologyID
---@field forced_connectable_belt_entities? PrismaticBelts.TransportBeltConnectableEntity[]

---@class PrismaticBelts.TransformBeltInputs
---@field belt_animation_set PrismaticBelts.TransportBeltAnimationSetInputs
---@field belt_icon? PrismaticBelts.TransportBeltIconInputs
---@field logistics_technology? PrismaticBelts.LogisticsTechnologyInputs
---@field forced_connectable_belt_entities? PrismaticBelts.TransportBeltConnectableEntity[]

local function speed_class(speed)
	local classes = api.defines.belt_sprites
	if speed < 30 / 480 then return classes.standard end
	if speed < 60 / 480 then return classes.fast end
	return classes.turbo
end

local function palette(override, animation)
	if not override then return animation end
	return {
		use_three_arrow_variant = override.use_three_arrow_variant,
		base_tint = override.base_tint or animation.base_tint,
		mask_tint = override.mask_tint or animation.mask_tint,
		arrow_tint = override.arrow_tint or animation.arrow_tint,
		structure_tint = override.structure_tint,
	}
end

local function preset_transform(belt, input)
	local preset = sheets.preset(input.preset)
	-- Icon propagation must see the dedicated remnants, not a shared donor.
	sheets.assign_remains(belt.name, preset.remnants_animation)
	icons.assign(belt, { preset.icon })
	local technology = data.raw.technology[input.logistics_technology_name]
	if technology then icons.assign(technology, { preset.technology_icon }) end
	related.apply(belt, preset.belt_animation_set, { mask_tint = preset.tint })
end

local function layered_transform(belt, input)
	local animation = input.belt_animation_set or {}
	local icon = palette(input.belt_icon, animation)
	api.create_or_update_remnants(belt.name, animation)
	icons.assign(belt, icons.belt(icon))
	local tech = input.logistics_technology
	local target = tech and data.raw.technology[tech.name]
	if target then icons.assign(target, icons.technology(palette(tech, animation))) end
	-- Options can be shared by several tiers. Never store the inferred speed in them.
	local speed = animation.belt_sprites or speed_class(belt.speed)
	related.apply(belt, sheets.running(animation, speed), icon)
end

---@param name data.EntityID
---@param inputs? PrismaticBelts.TransformBeltInputs|PrismaticBelts.PresetTransformBeltInputs
function api.transform_belt_and_related_connectables(name, inputs)
	local entity = data.raw["transport-belt"][name]
	if not entity then return end
	inputs = inputs or {}
	if inputs.preset then preset_transform(entity, inputs) else layered_transform(entity, inputs) end
	related.force(entity, inputs.forced_connectable_belt_entities)
end

---@alias PrismaticBelts.TransportBeltInputsMapping table<data.EntityID, PrismaticBelts.TransformBeltInputs|PrismaticBelts.PresetTransformBeltInputs>
---@param transport_belt_inputs_map PrismaticBelts.TransportBeltInputsMapping
function api.transform_belts_and_related_connectables(transport_belt_inputs_map)
	for name, inputs in pairs(transport_belt_inputs_map) do
		api.transform_belt_and_related_connectables(name, inputs)
	end
end

return api

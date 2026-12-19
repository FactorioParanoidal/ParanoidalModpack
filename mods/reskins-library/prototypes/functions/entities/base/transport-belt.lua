-- Copyright (c) 2024 Kirazy
-- Part of Artisanal Reskins: Library
--
-- See LICENSE.md in the project directory for license information.

local setup = require("__reskins-library__.prototypes.functions.entities.base.belt-common")
local lib = reskins.lib

---Keep the running sheet for Prismatic when requested. Otherwise update the
---shared family set in place: underground belts and splitters also use it.
function lib.apply_skin.transport_belt(name, tier, tint, make_tier_labels, use_express_spritesheet, reskin_vanilla_entity, defer_animation)
	local base = use_express_spritesheet and "express-transport-belt" or "transport-belt"
	local entity, color = setup("transport-belt", name, tier, tint, make_tier_labels, reskin_vanilla_entity, base)
	if not entity or defer_animation then return end
	local styles = lib.defines.belt_sprites
	local sheet = use_express_spritesheet and styles.express or styles.standard
	local belt = lib.sprites.belts.get_belt_animation_set(sheet, color)
	if entity.belt_animation_set then
		entity.belt_animation_set.animation_set = belt.animation_set
	else
		entity.belt_animation_set = belt
	end
end

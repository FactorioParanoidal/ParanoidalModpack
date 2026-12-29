-- Prismatic Belts, Kirazy (MIT). Base, Bob and Omnienergy agree on tier
-- labels, but not on the sheet speed, use of presets or the AAI insert.
local sheets = require("__prismatic-belts__.prototypes.sheets")
local icons = require("__prismatic-belts__.prototypes.belt-icons")
local related = require("__prismatic-belts__.prototypes.connectables")
local colors = require("__reskins-sprite-utils__.colors")
local lib = mods["reskins-library"] and reskins.lib
if lib and reskins.bobs and reskins.bobs.triggers.logistics.entities == false then lib = nil end
local labels = lib and lib.settings.get_value("reskins-bobs-do-belt-entity-tier-labeling") == true
local custom = lib and lib.settings.get_value("reskins-lib-customize-tier-colors")

local function assign_belt(entity, tier, layers)
	-- The ground picture follows the new skin, not the GUI label switch.
	-- Leave non-Reskins item variations alone outside these belt families.
	local bob = lib and reskins.bobs and mods["boblogistics"] and (entity.name == "bob-basic-transport-belt" or tier == 4 or tier == 5)
	local pictures
	if labels or bob or (custom and tier >= 1 and tier <= 3) then
		pictures = lib.sprites.create_sprite_from_icons(layers)
	end
	if labels then
		local label = lib.tiers.append_tier_labels or lib.tiers.add_tier_labels_to_icons
		layers = label(tier, layers)
	end
	icons.assign(entity, layers, pictures)
end

return function(name, tier, technology_name, speed, options)
	local belt = data.raw["transport-belt"][name]
	if not belt then return end
	local technology = data.raw.technology[technology_name]
	if options.preset and not custom then
		local has_remnants = data.raw.corpse[name .. "-remnants"] ~= nil
		local preset = sheets.preset(options.preset, has_remnants, technology ~= nil)
		if has_remnants then sheets.assign_remains(name, preset.remnants_animation) end
		assign_belt(belt, tier, { preset.icon })
		related.apply(belt, preset.belt_animation_set, { mask_tint = preset.tint })
		if technology then icons.assign(technology, { preset.technology_icon }) end
		return
	end

	local tint = lib and lib.tiers.get_belt_tint(tier) or colors.from_argb(options.argb)
	local input = { mask_tint = tint, belt_sprites = speed }
	-- Sprite Utils follows the current corpse link. Attach our fallback before
	-- assigning icons, or a Bob belt without entity skins repaints small-remnants.
	sheets.assign_remains(name, sheets.remains(input))
	assign_belt(belt, tier, icons.belt(input))
	local set = sheets.running(input)
	if options.ice then set.frozen_patch = sheets.frozen(options.ice) end
	local patch
	if not options.skip_loader then patch = input end
	related.apply(belt, set, patch)
	if technology then icons.assign(technology, icons.technology(input)) end
end

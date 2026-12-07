local api = require("prototypes.api")
local migration = require("__prismatic-belts__.prototypes.flib-migration")
local sprite_utils = {
	icons = require("__reskins-sprite-utils__.icons"),
	colors = require("__reskins-sprite-utils__.colors"),
}

if not mods["boblogistics"] then
	return
end

local transport_belts = {
	["bob-basic-transport-belt"] = {
		mask_tint = sprite_utils.colors.from_argb("D17D7D7D"),
		logistics_technology = "logistics-0",
	},
	["bob-turbo-transport-belt"] = {
		mask_tint = sprite_utils.colors.from_argb("D1A510E5"),
		logistics_technology = "logistics-4",
	},
	["bob-ultimate-transport-belt"] = {
		mask_tint = sprite_utils.colors.from_argb("D116F263"),
		logistics_technology = "logistics-5",
	},
}

local function is_same_or_newer(version, version_to_compare_with)
	local v1 = migration.format_version(version)
	local v2 = migration.format_version(version_to_compare_with)

	if v1 and v2 then
		return v1 >= v2
	end
	return nil
end

if is_same_or_newer(mods["boblibrary"], "2.1.0") then
	transport_belts["turbo-transport-belt"] = transport_belts["bob-turbo-transport-belt"]
end

local is_reskin_adaptation_needed = mods["reskins-library"] and not (reskins.bobs and (reskins.bobs.triggers.logistics.entities == false))
if is_reskin_adaptation_needed then
	transport_belts["bob-basic-transport-belt"].tier = 0
	transport_belts["bob-turbo-transport-belt"].tier = 4
	transport_belts["bob-ultimate-transport-belt"].tier = 5

	transport_belts["bob-basic-transport-belt"].mask_tint = reskins.lib.tiers.get_belt_tint(0)
	transport_belts["bob-turbo-transport-belt"].mask_tint = reskins.lib.tiers.get_belt_tint(4)
	transport_belts["bob-ultimate-transport-belt"].mask_tint = reskins.lib.tiers.get_belt_tint(5)
end

-- Paranoidal's definite colors can use the finished sheets immediately. Keep
-- the original layered inputs for other palettes and for standalone Prismatic.
local pack_sheets = {
	["bob-basic-transport-belt"] = { "bob-basic", 0x80, 0x80, 0x80 },
	["turbo-transport-belt"] = { "bob-turbo", 0xB4, 0x59, 0xFF },
	["bob-ultimate-transport-belt"] = { "bob-ultimate", 0x2E, 0xE5, 0x5C },
}

local function matches_baked_tint(color, sheet)
	if not color then return false end
	local r, g, b, a = color.r or color[1] or 0, color.g or color[2] or 0, color.b or color[3] or 0,
		color.a or color[4] or 1
	local scale = (r > 1 or g > 1 or b > 1 or a > 1) and 1 or 255
	return math.abs(r * scale - sheet[2]) <= 0.5 and math.abs(g * scale - sheet[3]) <= 0.5
		and math.abs(b * scale - sheet[4]) <= 0.5 and math.abs(a * scale - 255) <= 0.5
end

local function animation_for(name, tint)
	local turbo = api.defines.belt_sprites.turbo
	local sheet = mods["zzzparanoidal"] and pack_sheets[name]
	local setting = settings.startup["paranoidal-bob-basic-belt-64-frames"]
	local use_16 = sheet and name == "bob-basic-transport-belt" and not (setting and setting.value)
	local use_baked = sheet and matches_baked_tint(tint, sheet)
	local sprites = use_16 and not use_baked and api.defines.belt_sprites.standard or turbo
	local result = api.get_transport_belt_animation_set({ mask_tint = tint, belt_sprites = sprites })
	if use_baked then
		local frames = use_16 and 16 or 64
		result.alternate = not use_16
		result.animation_set = {
			filename = "__zzzparanoidal__/graphics/entity/prismatic-baked/" .. sheet[1] .. "-transport-belt-" .. frames .. ".png",
			priority = "extra-high", width = 128, height = 128, scale = 0.5,
			frame_count = frames, direction_count = 20,
		}
	elseif use_16 then
		-- As before, only the running sheet changes with 16 frames; the ice patch is the turbo one.
		result.frozen_patch = api.get_transport_belt_frozen_patch(turbo)
	end
	return result
end

-- Setup all the entities to use the updated belt animation sets
for name, options in pairs(transport_belts) do
	local entity = data.raw["transport-belt"][name]
	if not entity then
		goto continue
	end

	local icon_data = api.get_transport_belt_icon({
		mask_tint = options.mask_tint,
	})

	---@type DeferrableIconData
	local assignable_belt_icon = {
		name = entity.name,
		type_name = entity.type,
		icon_data = icon_data,
	}

	if is_reskin_adaptation_needed then
		-- Append tier labels for reskins-library
		local do_labels = reskins.lib.settings.get_value("reskins-bobs-do-belt-entity-tier-labeling") == true
		assignable_belt_icon.icon_data = do_labels and reskins.lib.tiers.add_tier_labels_to_icons(options.tier, icon_data) or icon_data
		assignable_belt_icon.pictures = do_labels and reskins.lib.sprites.create_sprite_from_icons(icon_data, 1.0) or nil
	end

	sprite_utils.icons.assign_deferrable_icon(assignable_belt_icon)

	local animation_set = animation_for(name, options.mask_tint)
	-- Paranoidal: icon inputs let AAI basic/turbo/ultimate loaders get the colored belt icon layers.
	api.apply_belt_animation_set_and_update_related_connectables(entity, animation_set, {
		mask_tint = options.mask_tint,
	})

	api.create_or_update_remnants(entity.name, { mask_tint = options.mask_tint })

	---@type DeferrableIconData
	local assignable_tech_icon = {
		name = options.logistics_technology,
		type_name = "technology",
		icon_data = api.get_transport_belt_technology_icon({ mask_tint = options.mask_tint }),
	}
	sprite_utils.icons.assign_deferrable_icon(assignable_tech_icon)

	::continue::
end

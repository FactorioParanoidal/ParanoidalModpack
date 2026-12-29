-- Copyright (c) 2024 Kirazy. See LICENSE in the project directory.
-- Shared builders only. The beltboxes, craters, stacks and science packs
-- still own their respective stages and settings.
local lib = reskins.lib
local M = {}

function M.machine_tint(tier)
	local hsl = lib.RGBtoHSL(lib.tiers.get_belt_tint(tier))
	hsl.s = math.max(hsl.s - 0.1, 0)
	return lib.HSLtoRGB(hsl)
end

function M.machine(name, entity, tier, inputs, stem, loader)
	lib.setup_standard_entity(name, tier, inputs)
	local tint = inputs.tint
	if loader then
		entity.structure.direction_in.sheets[3].tint = tint
		entity.structure.direction_out.sheets[3].tint = tint
	else
		entity.graphics_set.animation.layers[2].tint = tint
		local visual = entity.graphics_set.working_visualisations[1]
		local r, g, b = (tint.r + 0.95) / 2, (tint.g + 0.95) / 2, (tint.b + 0.95) / 2
		visual.animation.tint = { r = r, g = g, b = b }
		visual.light.color = { r = r, g = g, b = b }
	end

	local layers = {
		{ icon = stem .. "-base.png", icon_size = 64, scale = 0.5 },
		{ icon = stem .. "-mask.png", icon_size = 64, scale = 0.5, tint = tint },
	}
	-- The label belongs on the icon only. Both assignments take their own copy.
	local pictures = lib.sprites.create_sprite_from_icons(layers, 1)
	lib.icons.assign_deferrable_icon({
		name = entity.name, type_name = entity.type, pictures = pictures,
		icon_data = lib.tiers.append_tier_labels(tier, layers),
	})
end

local crate = {
	item = "deadlock-crate-", pack = "deadlock-packrecipe-", unpack = "deadlock-unpackrecipe-",
	root = "__DeadlockCrating__/graphics/icons/", base = "mipmaps/crate.png", size = 64, scale = 0.7,
}
local stack = {
	item = "deadlock-stack-", pack = "deadlock-stacks-stack-", unpack = "deadlock-stacks-unstack-",
	root = "__deadlock-beltboxes-loaders__/graphics/icons/", base = "square/blank.png", size = 32, scale = 0.85,
}

local function arrow(profile, recipe, layers, direction, dy)
	if not recipe then return end
	local icons = util.copy(layers)
	icons[#icons + 1] = {
		icon = profile.root .. "square/arrow-" .. direction .. "-64.png", icon_size = 64, scale = 0.25,
		shift = profile == crate and { 0, dy } or nil,
	}
	recipe.icons = icons
end

local function append(layers, extras)
	if not extras then return end
	for _, layer in ipairs(extras) do layers[#layers + 1] = layer end
end

local function package_item(item, profile)
	-- These APIs return detached, normalized layers. Move the badges back
	-- once, in display order, never onto the source item or each stack row.
	local body, tiers = lib.tiers.remove_tier_labels_from_icons(lib.icons.get_icon_from_prototype_by_reference(item))
	local symbols, letters
	body, symbols = lib.icons.remove_symbols_from_icons(body)
	body, letters = lib.icons.remove_letters_from_icons(body)
	body = lib.icons.scale_icon(body, profile.scale, false)
	local layers = { { icon = profile.root .. profile.base, icon_size = profile.size, scale = 32 / profile.size } }
	local pictures
	if profile == stack then
		for row = 1, -1, -1 do
			for _, layer in pairs(body) do
				local copy = row == -1 and layer or util.copy(layer)
				copy.shift = util.add_shift(copy.shift or { 0, 0 }, { 0, row * 3 })
				layers[#layers + 1] = copy
			end
		end
		-- A ground stack is unlabelled; a ground crate includes the badges.
		pictures = lib.sprites.create_sprite_from_icons(layers, 1)
	else
		append(layers, body)
	end
	append(layers, symbols)
	append(layers, letters)
	append(layers, tiers)

	local name = item.name
	local target = data.raw.item[profile.item .. name]
	if target then
		target.icons = layers
		target.pictures = pictures or lib.sprites.create_sprite_from_icons(layers, 1)
	end
	arrow(profile, data.raw.recipe[profile.pack .. name], layers, "d", 4)
	arrow(profile, data.raw.recipe[profile.unpack .. name], layers, "u", -4)
end

function M.crate(item) package_item(item, crate) end
function M.stack(item) package_item(item, stack) end
return M

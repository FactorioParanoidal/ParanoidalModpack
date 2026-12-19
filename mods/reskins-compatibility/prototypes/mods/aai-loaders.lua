-- Copyright (c) 2024 Kirazy
-- Part of Artisanal Reskins: Compatibility. See LICENSE for license information.

if not (mods["aai-loaders"] and reskins.bobs) then return end
local flags = reskins.bobs.triggers.logistics
if not (flags.entities or flags.technologies) then return end
local lib = reskins.lib
-- Prismatic may later insert belt art. Mark only pictures we actually own.
local ground = {}
if mods["prismatic-belts"] then reskins.compatibility.loader_pictures = ground end
local prefixes = { "basic-", "", "fast-", "express-", "turbo-", "ultimate-" }

-- Return an independent stack so a shared source doesn't gain another
-- highlight or acquire the last loader's tint. Append only one highlight.
local function tinted(layers, field, pattern, tint)
	if not layers then return end
	local result, light
	for i, layer in ipairs(layers) do
		local file = layer[field]
		if file and file:find(pattern) then
			result = result or util.copy(layers)
			result[i].tint = tint
			light = util.copy(layer)
		end
	end
	if not light then return end
	light.tint = { 0.25, 0.25, 0.25, 0 }
	if field == "filename" then light.blend_mode = "additive-soft" end
	result[#result + 1] = light
	return result
end

local function reskin_loader(loader, tier, tint)
	if loader.structure then
		local structure = {}
		for k, v in pairs(loader.structure) do structure[k] = v end
		for _, key in ipairs({ "direction_in", "direction_out" }) do
			local direction = structure[key]
			local sheets = direction and tinted(direction.sheets, "filename", "_tint%.png$", tint)
			if sheets then
				local owned = {}
				for k, v in pairs(direction) do owned[k] = v end
				owned.sheets = sheets
				structure[key] = owned
			end
		end
		loader.structure = structure
	end
	if not loader.icons then return end
	local source = lib.icons.get_icon_from_prototype_by_reference(loader)
	local icon = tinted(source, "icon", "_mask", tint) or source
	local pictures = lib.sprites.create_sprite_from_icons(icon)
	lib.icons.assign_deferrable_icon({
		name = loader.name, type_name = loader.type,
		icon_data = lib.tiers.append_tier_labels(tier, icon), pictures = pictures,
	})
	local item = data.raw.item[loader.name]
	if item then ground[loader.name] = item.pictures end
end

local loaders = data.raw["loader-1x1"] or {}
for i, prefix in ipairs(prefixes) do
	local name, tier = "aai-" .. prefix .. "loader", i - 1
	local loader, technology = loaders[name], data.raw.technology[name]
	if flags.entities and loader then reskin_loader(loader, tier, lib.tiers.get_belt_tint(tier)) end
	if flags.technologies and technology and technology.icons then
		technology.icons = tinted(technology.icons, "icon", "_mask", lib.tiers.get_belt_tint(tier)) or technology.icons
	end
end

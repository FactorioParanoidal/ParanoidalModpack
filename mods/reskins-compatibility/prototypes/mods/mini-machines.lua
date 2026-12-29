-- Copyright (c) 2024 Kirazy. See LICENSE in the project directory.
if not mods["mini-machines"] then return end

local triggers = reskins.compatibility.triggers.minimachines
local lib = reskins.lib
local new_techs, linked_techs = {}, {}
local sources, profiles = {}, {}

-- Keep the original target order, but share one path transformation per
-- family. Technology tiers do not necessarily follow the machine tiers.
local function family(prefix, kind, folder, ...)
	local profile = {
		kind = kind, scale = prefix == "mini-refinery-" and 3 / 5 or 2 / 3,
		pattern = "/" .. folder:gsub("%-", "%%-") .. "/", replacement = "/" .. folder .. "/mini-",
	}
	for tier = 1, select("#", ...) do
		local name = prefix .. tier
		sources[name] = select(tier, ...)
		profiles[name] = profile
	end
	return profile
end

local function link(prefix, technology, first, last)
	for tier = first, last do linked_techs[prefix .. tier] = technology .. (tier == 1 and "" or "-" .. tier) end
end

-- These two Bob bases were baked from external Base icons. The library's
-- highlight-bake-v5-data registers the two miniature triples separately:
-- the full bake drops '-icon-base', but the miniature bake retains it.
local function bob_bake(profile, group, name)
	local root = "__reskins-bobs__/graphics/icons/" .. group .. "/" .. name .. "/"
	profile.baked = root .. name .. "-baked.png"
	profile.mini_baked = root .. "mini-" .. name .. "-icon-base-baked.png"
end

local assembler = "assembling-machine"
if triggers.chemplants.angels then
	-- Angel's has no corresponding technology reskin here.
	family("mini-chemplant-", assembler, "chemical-plant", "angels-chemical-plant",
		"angels-chemical-plant-2", "angels-chemical-plant-3", "angels-chemical-plant-4")
elseif triggers.chemplants.bobs then
	family("mini-chemplant-", assembler, "chemical-plant", "chemical-plant",
		"bob-chemical-plant-2", "bob-chemical-plant-3", "bob-chemical-plant-4")
	new_techs["mini-chemplant-1"] = { mod = "bobs", group = "assembly", tier = 1, prog_tier = 2, icon_name = "chemical-plant" }
	link("mini-chemplant-", "bob-chemical-plant", 2, 4)
end

if triggers.electrolysers then
	family("mini-electro-", assembler, "electrolyser", "bob-electrolyser", "bob-electrolyser-2",
		"bob-electrolyser-3", "bob-electrolyser-4", "bob-electrolyser-5")
	new_techs["mini-electro-1"] = {
		mod = "bobs", group = "assembly", tier = 1, technology_icon_size = 256, icon_name = "electrolyser",
		icon_base = "electrolyser-1", icon_mask = "electrolyser-1", icon_highlights = "electrolyser-1",
	}
	link("mini-electro-", "bob-electrolyser", 2, 5)
end

if triggers.assemblers then
	family("mini-assembler-", assembler, assembler, "assembling-machine-1", "assembling-machine-2", "assembling-machine-3",
		"bob-assembling-machine-4", "bob-assembling-machine-5", "bob-assembling-machine-6")
	link("mini-assembler-", "automation", 1, 6)
end

if triggers.miners then
	family("mini-miner-", "mining-drill", "electric-mining-drill", "electric-mining-drill",
		"bob-mining-drill-1", "bob-mining-drill-2", "bob-mining-drill-3", "bob-mining-drill-4")
	new_techs["mini-miner-1"] = { mod = "bobs", group = "mining", tier = 1, icon_name = "mining-drill" }
	link("mini-miner-", "bob-drills", 2, 5)
end

if triggers.radar then
	local radar = family("mini-radar-", "radar", "radar", "radar", "bob-radar-2", "bob-radar-3", "bob-radar-4", "bob-radar-5")
	if reskins.bobs then bob_bake(radar, "warfare", "radar") end
	new_techs["mini-radar-1"] = { mod = "bobs", group = "warfare", tier = 1, icon_name = "radar" }
	link("mini-radar-", "bob-radar", 2, 5)
end

if triggers.refineries then
	family("mini-refinery-", assembler, "oil-refinery", "oil-refinery", "bob-oil-refinery-2", "bob-oil-refinery-3", "bob-oil-refinery-4")
	new_techs["mini-refinery-1"] = { mod = "bobs", group = "assembly", tier = 1, prog_tier = 2, icon_name = "oil-refinery" }
	link("mini-refinery-", "oil-processing", 2, 4)
end

if triggers.centrifuges then
	family("mini-centrifuge-", assembler, "centrifuge", "centrifuge", "bob-centrifuge-2", "bob-centrifuge-3")
	link("mini-centrifuge-", "bob-centrifuge", 2, 3)
end

if triggers.storagetanks then
	family("mini-tank-", "storage-tank", "storage-tank", "storage-tank", "bob-storage-tank-2", "bob-storage-tank-3", "bob-storage-tank-4")
	for tier = 1, 4 do
		new_techs["mini-tank-" .. tier] = { group = "mini-machine", tier = tier, prog_tier = tier + 1, icon_name = "storage-tank" }
	end
end

if triggers.beacons then
	local beacon = family("mini-beacon-", "beacon", "beacon", "beacon", "bob-beacon-2", "bob-beacon-3")
	if reskins.bobs and not mods["classic-beacon"] then bob_bake(beacon, "modules", "beacon") end
	link("mini-beacon-", "effect-transmission", 1, 3)
end

if triggers.furnaces then
	family("mini-furnace-", "furnace", "electric-furnace", "electric-furnace", "bob-electric-furnace-2", "bob-electric-furnace-3")
	-- Bob prefixes the filename with bob-mini-, not the folder with mini-.
	-- Match the actual layers: Angel's filtering furnaces also use the mixing art.
	local root = "__reskins-bobs__/graphics/icons/assembly/"
	local common = root .. "electric-furnace/"
	local files = {}
	for _, kind in ipairs({ "chemical", "mixing", "chemical-mixing" }) do
		local name = "electric-" .. kind .. "-furnace"
		local folder = root .. "bob-" .. name .. "/"
		local full = folder .. "bob-" .. name .. "-icon-"
		local mini = folder .. "bob-mini-" .. name .. "-icon-"
		files[full .. "base.png"] = mini .. "base.png"
		-- Only the full mixing bake lives in the shared furnace directory.
		local baked = kind == "mixing" and common .. "bob-" .. name .. "-icon-" or full
		files[baked .. "base-baked.png"] = mini .. "base-baked.png"
		for _, suffix in ipairs({ "mask.png", "highlights.png" }) do
			local target = kind == "mixing" and common .. "mini-electric-furnace-icon-" or mini
			files[full .. suffix] = target .. suffix
			if kind == "mixing" then files[common .. "electric-furnace-icon-" .. suffix] = target .. suffix end
		end
	end
	family("mini-bobchem-", assembler, "electric-chemical-furnace", "bob-electric-chemical-furnace").files = files
	family("mini-bobmetal-", assembler, "electric-mixing-furnace", "bob-electric-mixing-furnace").files = files
	family("mini-bobmulti-", assembler, "electric-chemical-mixing-furnace", "bob-electric-chemical-mixing-furnace", "bob-electric-chemical-mixing-furnace-2").files = files
	for tier = 1, 3 do linked_techs["mini-furnace-" .. tier] = "advanced-material-processing-" .. (tier + 1) end
	linked_techs["mini-bobmetal-1"] = "bob-electric-mixing-furnace"
	linked_techs["mini-bobchem-1"] = "bob-electric-chemical-furnace"
	linked_techs["mini-bobmulti-1"] = "bob-multi-purpose-furnace-1"
	linked_techs["mini-bobmulti-2"] = "bob-multi-purpose-furnace-2"

	for _, name in ipairs({ "mini-bobchem-1", "mini-bobmetal-1", "mini-bobmulti-1", "mini-bobmulti-2" }) do
		local entity = data.raw[assembler][name]
		if entity and entity.fluid_boxes then
			local box = entity.fluid_boxes[1]
			box.pipe_picture = reskins.bobs.assembly_pipe_pictures(box.pipe_picture.east.layers[2].tint)
		end
	end
end

local overlay = { icon = "__reskins-library__/graphics/icons/mini-machine-overlay.png", icon_size = 64, scale = 0.5 }
if data.raw.furnace["mini-recycler-1"] then
	lib.icons.assign_deferrable_icon({
		name = "mini-recycler-1", type_name = "furnace",
		icon_data = { { icon = "__reskins-compatibility__/graphics/icons/mini-machines/mini-recycler.png", icon_size = 64, scale = 0.5 }, overlay },
	})
	linked_techs["mini-recycler-1"] = "recycling"
end

local function technology(name, source_name)
	local source, target = data.raw.technology[source_name], data.raw.technology[name]
	if not (source and target) then return end
	-- Read before clearing: newly created technologies are their own donor.
	local layers = lib.icons.add_icons_from_prototype_to_icon_by_reference({
		icon = "__reskins-library__/graphics/technology/mini-machine-underlay.png", icon_size = 256, scale = 1,
	}, source, 0.8)
	layers[#layers + 1] = { icon = "__reskins-library__/graphics/technology/mini-machine-overlay.png", icon_size = 256, scale = 1 }
	lib.icons.clear_icon_from_prototype_by_reference(target)
	target.icons = layers
end

reskins.internal.create_icons_from_list(new_techs, { mod = "compatibility", type = "technology" })
for name in pairs(new_techs) do technology(name, name) end
for name, source in pairs(linked_techs) do technology(name, source) end

local function miniature(file, profile)
	if profile.files and profile.files[file] then return profile.files[file] end
	if profile.baked and file == profile.baked then return profile.mini_baked end
	return (file:gsub(profile.pattern, profile.replacement))
end

local function miniaturize(sprite, profile)
	if sprite.filename then
		sprite.filename = miniature(sprite.filename, profile)
	elseif sprite.sheet then
		miniaturize(sprite.sheet, profile)
	else
		for _, child in ipairs(sprite.layers or sprite.sheets or sprite) do miniaturize(child, profile) end
	end
end

local function apply_item(name, source, profile)
	local icons = lib.icons.get_icon_from_prototype_by_reference(source)
	if not lib.icons.is_icons_using_reskins_images(icons) then return end
	for _, layer in ipairs(icons) do layer.icon = miniature(layer.icon, profile) end
	icons[#icons + 1] = overlay
	local pictures = source.pictures and util.copy(source.pictures)
	if pictures then miniaturize(pictures, profile) end
	lib.icons.assign_deferrable_icon({ name = name, type_name = "item", icon_data = icons, pictures = pictures })
end

for name, source in pairs(sources) do
	local profile = profiles[name]
	local entities = data.raw[profile.kind]
	if entities[source] and entities[name] then
		lib.prototypes.rescale_remnants_of_prototype(entities[name], profile.scale)
		apply_item(name, data.raw.item[source], profile)
	end
end

-- V5 neutral bakes. This is an allowlist, not a filename fallback: every
-- highlight, mask and base must match, even for an item with a known name.
-- Most highlights have one mask shared by all bases; index those directly.
local bakes = {}
local function add(light, mask, base, output)
	local row = bakes[light]
	if not row then
		row = { mask = mask }
		bakes[light] = row
	elseif row.mask ~= mask then
		row.extra = row.extra or {}
		local extra = row.extra[mask] or {}
		row.extra[mask] = extra
		row = extra
	end
	row[base] = output
end

local angels = "__reskins-angels__/graphics/"
local bobs = "__reskins-bobs__/graphics/"
local compat = "__reskins-compatibility__/graphics/"
local library = "__reskins-library__/graphics/"
local icon, tech = "-icon", "-technology"
local function directory(owner, group, name, suffix)
	return owner .. (suffix == tech and "technology/" or "icons/") .. group .. "/" .. name .. "/"
end

local function layers(stem, base, output)
	base = base or stem
	add(stem .. "-highlights.png", stem .. "-mask.png", base .. "-base.png", (output or base) .. "-base-baked.png")
end

local function standard(owner, suffix, group, names)
	for name in names:gmatch("%S+") do
		layers(directory(owner, group, name, suffix) .. name .. suffix)
	end
end

standard(angels, icon, "bioprocessing", "algae-farm")
standard(angels, icon, "petrochem", [[
	advanced-chemical-plant advanced-gas-refinery air-filter chemical-plant electric-boiler
	electrolyser gas-refinery separator steam-cracker]])
standard(angels, icon, "refining", [[
	crystallizer electrowinning-cell filtration-unit hydro-plant liquefier ore-crusher ore-flotation-cell
	ore-leaching-plant ore-powderizer ore-refinery ore-sorting-facility salination-plant thermal-extractor washing-plant]])
standard(angels, icon, "smelting", [[
	blast-furnace casting-machine chemical-furnace induction-furnace ore-processing-machine
	pellet-press powder-mixer sintering-oven strand-casting-machine]])
standard(angels, tech, "petrochem", "advanced-gas-processing gas-processing")
standard(angels, tech, "refining", "water-treatment")
standard(angels, tech, "smelting", "powder-metallurgy-special-vanilla")
local research = require("__reskins-library__.internal.angels-research")
for _, group in ipairs({ "refining", "smelting" }) do
	for name, base in pairs(research[group]) do
		local root = directory(angels, group, name, tech)
		local stem = root .. name .. tech
		local output = name == "advanced-ore-refining" and root .. "ore-sorting-baked.png" or stem .. "-base-baked.png"
		add(stem .. "-highlights.png", stem .. "-mask.png", base, output)
	end
end

standard(bobs, icon, "assembly", [[
	assembling-machine bob-electric-chemical-furnace bob-electric-chemical-mixing-furnace centrifuge distillery
	electric-furnace steel-chemical-furnace steel-furnace stone-chemical-furnace stone-furnace]])
standard(bobs, icon, "equipment", "battery energy-shield exoskeleton fission-reactor laser-defense night-vision part-robot solar-panel")
standard(bobs, icon, "logistics", [[
	bulk-inserter construction-robot filter-bulk-inserter filter-flipped-bulk-inserter filter-inserter flipped-bulk-inserter
	inserter locomotive logistic-robot pump repair-pack robot-tool storage-tank-all-corners storage-tank]])
local frame = bobs .. "icons/logistics/flying-robot-frame/flying-robot-frame-icon"
add(frame .. "-highlights.png", "__boblogistics__/graphics/icons/flying-robot-frame/flying-robot-frame-icon-mask.png",
	frame .. "-base.png", frame .. "-base-baked.png")
standard(bobs, icon, "mining", "electric-mining-drill")
standard(bobs, icon, "plates", "air-pump battery water-pump")
standard(bobs, icon, "power", [[
	big-electric-pole boiler fluid-generator heat-source-burner heat-source-fluid oil-boiler solar-panel-large
	solar-panel steam-engine steam-turbine substation]])
standard(bobs, icon, "technology", "science-pack")
standard(bobs, icon, "vehicle-equipment", "vehicle-battery vehicle-energy-shield vehicle-fission-cell vehicle-part-robot vehicle-plasma-turret")
standard(bobs, icon, "warfare", "artillery-turret artillery-wagon drone gun-turret laser-turret plasma-turret robot-tool-combat sniper-turret tank")
standard(bobs, tech, "assembly", "automation centrifuge chemical-plant distillery electronics-machines oil-refinery")
standard(bobs, tech, "equipment", "battery energy-shield exoskeleton fission-reactor laser-defense night-vision personal-roboport-1 personal-roboport-2 solar-panel")
standard(bobs, tech, "logistics", "bulk-inserter inserter repair-pack robotics robots")
standard(bobs, tech, "mining", "mining-drill pumpjack")
standard(bobs, tech, "plates", "air-compressor battery electric-chemical-furnace electric-mixing-furnace fluid-handling multi-purpose-furnace water-bore")
standard(bobs, tech, "power", "accumulator boiler fluid-generator oil-boiler power-poles solar-energy steam-engine steam-turbine substation")
standard(bobs, tech, "technology", "science-pack")
standard(bobs, tech, "vehicle-equipment", "vehicle-battery vehicle-energy-shield vehicle-fission-cell vehicle-plasma-turret vehicle-roboport")
standard(bobs, tech, "warfare", "artillery-wagons artillery drone gun-turrets laser-turrets plasma-turrets radar sniper-turrets tank")
standard(compat, icon, "extendedangels", [[
	arboretum bioprocessor butchery composter hatchery nutrient-extractor press refugium-biter refugium-fish
	refugium-puffer seed-extractor tree-generator-desert tree-generator-swamp tree-generator-temperate]])
standard(library, icon, "base", "oil-refinery splitter transport-belt underground-belt")
standard(library, icon, "common", "chemical-plant")
standard(library, tech, "base", "logistics")

-- Extra sprites in existing directories, including miniature machines.
local function mini(owner, group, name)
	local prefix = name:gsub("^bob%-", "bob-mini-")
	if prefix == name then prefix = "mini-" .. name end
	layers(directory(owner, group, name, icon) .. prefix .. icon)
end
mini(angels, "petrochem", "chemical-plant")
for _, name in ipairs({ "assembling-machine", "bob-electric-chemical-furnace", "bob-electric-chemical-mixing-furnace",
	"bob-electric-mixing-furnace", "centrifuge", "electric-furnace" }) do mini(bobs, "assembly", name) end
mini(bobs, "logistics", "storage-tank")
mini(bobs, "mining", "electric-mining-drill")
mini(bobs, "modules", "beacon")
mini(bobs, "warfare", "radar")
mini(library, "base", "oil-refinery")
mini(library, "common", "chemical-plant")
layers(bobs .. "icons/assembly/assembling-machine/steam-smoke-stack")
layers(bobs .. "icons/assembly/electrolyser/electrolyser-1-icon")
for i = 1, 2 do layers(bobs .. "icons/equipment/personal-roboport/personal-roboport-" .. i .. icon) end

-- Shared highlights over different bases.
local function numbered(group, name, suffix, count, prefix)
	local root = directory(bobs, group, name, suffix) .. (prefix or name)
	for i = 1, count do layers(root .. suffix, root .. "-" .. i .. suffix) end
end
numbered("equipment", "part-antenna", icon, 4)
numbered("equipment", "part-chargepad", icon, 4)
numbered("equipment", "modular-equipment", tech, 4)
numbered("logistics", "robo-charge-port", icon, 4, "large-robo-charge-port")
for _, name in ipairs({ "robo-charge-port", "robochest", "roboport-chargepad", "roboport", "zone-expander" }) do
	numbered("logistics", name, icon, 4)
end
numbered("power", "accumulator", icon, 3)
numbered("vehicle-equipment", "vehicle-part-antenna", icon, 4)
numbered("vehicle-equipment", "vehicle-roboport", icon, 4)
local drill = bobs .. "icons/mining/electric-mining-drill/"
layers(drill .. "electric-mining-drill-icon", drill .. "large-area-electric-mining-drill-icon")
local mining = bobs .. "technology/mining/mining-drill/"
layers(mining .. "mining-drill-technology", mining .. "area-mining-drill-technology")
local field = compat .. "icons/extendedangels/field/field"
for _, biome in ipairs({ "basic", "desert", "swamp", "temperate" }) do layers(field .. icon, field .. "-" .. biome .. icon) end

local function power(name, suffix, variants, aliases)
	local root = directory(bobs, "power", name, suffix) .. name
	for variant in variants:gmatch("%S+") do layers(root .. suffix, root .. "-" .. variant .. suffix) end
	for variant in aliases:gmatch("%S+") do
		local prefix = root .. "-" .. variant .. "-"
		layers(root .. suffix, prefix .. "aluminum" .. suffix, prefix .. "titanium" .. suffix)
	end
end
power("heat-exchanger", icon, "aluminum-invar base gold-copper silver-aluminum silver-titanium", "")
power("heat-exchanger", tech, "aluminum-invar base gold-copper silver-titanium", "silver")
power("nuclear-reactor", icon, [[deuterium-blue-gold-copper deuterium-pink-gold-copper thorium-silver-titanium
	uranium-aluminum-invar uranium-base uranium-gold-copper uranium-silver-titanium]], "thorium-silver uranium-silver")
power("nuclear-power", tech, [[deuterium-blue-gold-copper deuterium-pink-gold-copper thorium-aluminum-invar thorium-silver-titanium
	uranium-aluminum-invar uranium-base uranium-gold-copper uranium-silver-titanium]], "thorium-silver uranium-silver")

-- An external source and its pre-remap local name resolve to the same bake.
local function external(root, name, suffix, source, output)
	local stem = root .. name .. suffix
	local light, mask = stem .. "-highlights.png", stem .. "-mask.png"
	local baked = root .. output .. "-baked.png"
	add(light, mask, source .. output .. ".png", baked)
	add(light, mask, stem .. "-base.png", baked)
end
for name, group in pairs({ ["cargo-wagon"] = "logistics", ["fluid-wagon"] = "logistics", pumpjack = "mining",
	beacon = "modules", ["medium-electric-pole"] = "power", ["solar-panel-small"] = "power", radar = "warfare" }) do
	external(directory(bobs, group, name, icon), name, icon, "__base__/graphics/icons/", name == "solar-panel-small" and "solar-panel" or name)
end

-- Only these families accept both the original and the remapped mask.
local function shared(root, source, name, alternate, suffix, count)
	local stem, other = root .. name .. suffix, source .. alternate .. suffix
	local light, mask, alt = stem .. "-highlights.png", stem .. "-mask.png", other .. "-mask.png"
	for i = 1, count do
		local file = alternate .. (count > 1 and "-" .. i or "") .. suffix .. "-base"
		add(light, mask, source .. file .. ".png", root .. file .. "-baked.png")
		add(light, alt, source .. file .. ".png", root .. file .. "-baked.png")
	end
	if count == 1 then add(light, alt, stem .. "-base.png", stem .. "-base-baked.png") end
end
shared(bobs .. "icons/assembly/electric-furnace/", bobs .. "icons/assembly/bob-electric-mixing-furnace/",
	"electric-furnace", "bob-electric-mixing-furnace", icon, 1)
shared(bobs .. "technology/plates/electric-mixing-furnace/", bobs .. "technology/plates/advanced-material-processing/",
	"electric-mixing-furnace", "advanced-material-processing", tech, 1)
shared(bobs .. "icons/equipment/part-chargepad/", bobs .. "icons/vehicle-equipment/vehicle-part-chargepad/",
	"part-chargepad", "vehicle-part-chargepad", icon, 4)

local function menu(stem, directory_name, mask, names)
	local root = "__zzzparanoidal__/graphics/" .. directory_name .. "-menu-beta8/"
	local output = stem:match("^(.+/)")
	for name in names:gmatch("%S+") do
		add(stem .. "-highlights.png", root .. mask .. ".png", root .. name .. ".png", output .. name .. "-baked.png")
	end
end
menu(bobs .. "icons/equipment/part-chargepad/part-chargepad-icon", "gems-equipment", "826a4c7fcfa4ebe16558",
	"069def7d7489889e4d4b 0908ee1f8aa5df29b6c3 49c673bad4e31f728c85 c857d2d0f5fcc7119570")
menu(bobs .. "icons/mining/pumpjack/pumpjack-icon", "production", "0b998d74c89f450f1eb9", "a68d5458f6830e45ab79")
local warehouse = compat .. "icons/extendedangels/warehouse/"
for _, prefix in ipairs({ "logistic-warehouse-active-provider", "logistic-warehouse-buffer", "logistic-warehouse-passive-provider",
	"logistic-warehouse-requester", "logistic-warehouse-storage", "warehouse" }) do
	add(warehouse .. "warehouse-icon-highlights.png", warehouse .. "warehouse-icon-mask.png",
		angels .. "icons/addons-storage/warehouse/" .. prefix .. "-icon-base.png", warehouse .. prefix .. "-icon-base-baked.png")
end
return bakes

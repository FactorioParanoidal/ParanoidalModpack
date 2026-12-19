-- Shared shells and hidden companions. A body can be placed by two items,
-- but only the ordinary one is a mining product and the primary place result.
local variants = require "scripts.variants"
local dir = "__paranoidal-deep-storage__/graphics/icon/"
local M = {}

local function icon(name)
	return dir .. name .. ".png"
end

function M.item(name, size, order, icons)
	local item = {
		type = "item", name = name, place_result = name, stack_size = size,
		order = order, subgroup = "storage", flags = {"primary-place-result"},
	}
	if icons then item.icons = icons else item.icon, item.icon_size = icon(name), 64 end
	return item
end

function M.packed(name, order, icons)
	local packed = variants.packed_name(name)
	local label = icons and {"item-name.logistic-memory-unit-with-tags", {"entity-name." .. name}}
		or {"item-name." .. packed}
	local layers = icons or {{icon = icon(name), icon_size = 64}}
	layers[1].scale = 0.5
	layers[#layers + 1] = {icon = dir .. "packing-tape-50.png", icon_size = 64}
	return {
		type = "item-with-tags", name = packed, place_result = name,
		order = order, subgroup = "storage", icons = layers,
		weight = 10000000, stack_size = 1, hidden = true, flags = {"not-stackable"},
		localised_name = label, localised_description = {"entity-description." .. name},
	}
end

local function box(half)
	return {{-half, -half}, {half, half}}
end

function M.power(name, half)
	return {
		type = "electric-energy-interface", name = name .. "-powersource",
		localised_name = {"entity-name." .. name}, localised_description = {"entity-description." .. name},
		icon = icon(name), icon_size = 64, quality_indicator_scale = 0,
		energy_source = {type = "electric", usage_priority = "secondary-input", buffer_capacity = "1J"},
		energy_usage = "1000W", collision_box = box(half), collision_mask = {layers = {}},
		selectable_in_game = false, remove_decoratives = "false", hidden = true,
		flags = {"placeable-neutral", "not-selectable-in-game", "not-rotatable", "not-flammable", "placeable-off-grid"},
	}
end

local function empty()
	return {filename = "__core__/graphics/empty.png", priority = "extra-high", size = 1}
end

function M.signal(name, distance, gx, gy, rx, ry)
	local points = {}
	for i = 1, 4 do
		points[i] = {wire = {green = {gx, gy}, red = {rx, ry}}, shadow = {green = {gx, gy}, red = {rx, ry}}}
	end
	local signal = {
		type = "constant-combinator", name = name .. "-combinator",
		icon = icon(name), icon_size = 64, quality_indicator_scale = 0,
		circuit_wire_connection_points = points, circuit_wire_max_distance = distance,
		collision_box = box(0.5), selection_box = box(0.5), collision_mask = {layers = {}},
		selection_priority = 51, placeable_by = {item = name, count = 0},
		hidden = true, remove_decoratives = "false",
		flags = {"placeable-neutral", "not-deconstructable", "not-flammable", "not-upgradable", "not-rotatable", "hide-alt-info", "placeable-off-grid"},
		activity_led_light_offsets = {{0, 0}, {0, 0}, {0, 0}, {0, 0}},
	}
	if name == "memory-unit" then signal.sprites, signal.activity_led_sprites = empty(), empty() end
	return signal
end

return M

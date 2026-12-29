-- Copyright (c) 2024 Kirazy
-- Part of Artisanal Reskins: Library
--
-- See LICENSE.md in the project directory for license information.

if ... ~= "__reskins-library__.api.icons" then return require("__reskins-library__.api.icons") end

local util = require("util")
---@class Reskins.Lib.Icons
local icons = { pipes = require("__reskins-library__.api.icons.pipes") }

-- Artisanal Reskins technology composites use a 256-pixel canvas, including
-- for the explicit equipment and effect offsets. It is not the item canvas.
local function dimension(technology) return technology and 256 or 32 end

local function named(name, kind)
	assert(name and name ~= "", "Недопустимый параметр: 'name' не должен быть nil или пустой строкой.")
	assert(kind and kind ~= "", "Недопустимый параметр: 'type_name' не должен быть nil или пустой строкой.")
	local group = data.raw[kind]
	return group and group[name]
end

local function blank(technology)
	return { icon = "__core__/graphics/empty.png", icon_size = 1, scale = dimension(technology) }
end
function icons.empty_icon() return blank(false) end
function icons.empty_technology_icon() return blank(true) end

local function reskins_layer(layer)
	return layer and layer.icon and layer.icon:find("__reskins-", 1, true) == 1
end

function icons.is_icons_using_reskins_images(icon_data)
	if not icon_data then return false end
	for _, layer in ipairs(icon_data) do if reskins_layer(layer) then return true end end
	return false
end

function icons.clear_icon_from_prototype_by_reference(prototype)
	if prototype then prototype.icon, prototype.icon_size, prototype.icons = nil, nil, nil end
end

function icons.clear_icon_from_prototype_by_name(name, type_name)
	icons.clear_icon_from_prototype_by_reference(named(name, type_name))
end

-- Only copy nested tables when present. Keep draw_background, floating and
-- any additional IconData properties during composition and transforms.
local function clone_layer(layer)
	local copy = {}
	for k, value in pairs(layer) do copy[k] = type(value) == "table" and util.copy(value) or value end
	return copy
end

-- Read dimensions without cloning a temporary IconData for ground sprites.
function icons.layer_dimensions(layer, technology, fallback_size)
	assert(type(layer) == "table" and not layer[1], "'icon_datum' должен иметь тип IconData, а не быть массивом.")
	local file = layer.icon
	if type(file) ~= "string" or not file:find("^__[^/]+__/.+%.[%w]+$") then
		error("Недопустимый путь к значку: " .. tostring(file))
	end
	local size = layer.icon_size or fallback_size or defines.constant.default_icon_size
	assert(type(size) == "number" and size > 0 and size % 1 == 0, "'icon_size' должен быть положительным целым числом.")
	return size, layer.scale or dimension(technology) / size
end

local function normalize(layer, technology, fallback_size)
	local size, scale = icons.layer_dimensions(layer, technology, fallback_size)
	local copy = clone_layer(layer)
	copy.icon_size, copy.scale = size, scale
	return copy
end

---@param icon_datum data.IconData
---@param is_technology_icon? boolean
---@return data.IconData
function icons.add_missing_icon_defaults(icon_datum, is_technology_icon)
	return normalize(icon_datum, is_technology_icon)
end

local function append_layers(result, layers, technology, fallback_size)
	for _, layer in ipairs(layers) do result[#result + 1] = normalize(layer, technology, fallback_size) end
	return result
end

---@param icon_data data.IconData[]
---@param is_technology_icon? boolean
---@return data.IconData[]
function icons.add_missing_icons_defaults(icon_data, is_technology_icon)
	assert(icon_data, "Недопустимый параметр: 'icon_data' не должен быть nil.")
	return append_layers({}, icon_data, is_technology_icon)
end

local function single(technology, icon, icon_size, scale, shift, tint)
	local layer = { icon = icon, icon_size = icon_size, scale = scale }
	layer.icon_size, layer.scale = icons.layer_dimensions(layer, technology)
	if shift ~= nil then layer.shift = util.copy(shift) end
	if tint ~= nil then layer.tint = util.copy(tint) end
	return layer
end

function icons.create_icon(icon, icon_size, scale, shift, tint)
	return single(false, icon, icon_size, scale, shift, tint)
end

function icons.create_technology_icon(icon, icon_size, scale, shift, tint)
	return single(true, icon, icon_size, scale, shift, tint)
end

-- Read explicit layers only. Resolving a recipe's implicit product is separate.
local function append_prototype(result, prototype)
	local technology = prototype.type == "technology"
	if prototype.icons and prototype.icons[1] then
		return append_layers(result, prototype.icons, technology, prototype.icon_size)
	end
	assert(prototype.icon, "Для прототипа должно быть задано поле 'icon' или 'icons': " .. tostring(prototype.name))
	result[#result + 1] = single(technology, prototype.icon, prototype.icon_size)
	return result
end

function icons.get_icon_from_prototype_by_reference(prototype)
	if not prototype then return nil end
	return append_prototype({}, prototype)
end

function icons.get_icon_from_prototype_by_name(name, type_name)
	return icons.get_icon_from_prototype_by_reference(named(name, type_name))
end

-- Resolve only the product Factorio can inherit from. Do not select the
-- first row of a mixture or guess between a fluid and a same-named item.
function icons.recipe_icon_product(recipe)
	local rows = recipe and recipe.results
	if not (rows and rows[1]) or recipe.main_product == "" then return end
	local name = recipe.main_product or (#rows == 1 and (rows[1].name or rows[1][1]))
	if not name then return end
	local kind
	for _, row in ipairs(rows) do
		if (row.name or row[1]) == name then
			local current = row.type or "item"
			if kind and kind ~= current then return end
			kind = current
		end
	end
	if kind == "fluid" then return data.raw.fluid[name] end
	if kind ~= "item" then return end
	if data.raw.item[name] then return data.raw.item[name] end
	for subtype in pairs(defines.prototypes.item) do
		local group = data.raw[subtype]
		if group and group[name] then return group[name] end
	end
end

-- Keep recipe-specific art and mandatory icons (e.g. main_product = "").
-- Only an exact copy of the old product icon is redundant on a recipe.
local function inherit_product_icon(product)
	local recipe = data.raw.recipe[product.name]
	if not recipe or not (recipe.icon or recipe.icons) then return end
	if icons.recipe_icon_product(recipe) ~= product then return end
	if recipe.icons and product.icons and table.compare(recipe.icons, product.icons) then
		icons.clear_icon_from_prototype_by_reference(recipe)
	elseif not recipe.icons and not product.icons and recipe.icon and recipe.icon == product.icon
		and (recipe.icon_size or 64) == (product.icon_size or 64) then
		icons.clear_icon_from_prototype_by_reference(recipe)
	end
end

-- Takes ownership of the detached, normalized stack. Every other recipient
-- still gets an independent copy, including all mutable tints and shifts.
local function assign_prepared(name, type_name, layers, pictures)
	local group = data.raw[type_name]
	local target = group and group[name]
	assert(layers[1], "Массив слоёв значка не должен быть пустым.")
	local used = false
	local function assign(prototype)
		if not prototype then return end
		local is_item = defines.prototypes.item[prototype.type]
		if is_item or prototype.type == "fluid" then inherit_product_icon(prototype) end
		prototype.icon, prototype.icon_size = nil, nil
		if used then
			local copy = {}
			for i, layer in ipairs(layers) do copy[i] = clone_layer(layer) end
			prototype.icons = copy
		else
			prototype.icons, used = layers, true
		end
		if is_item and pictures then prototype.pictures = util.copy(pictures) end
	end
	assign(target)
	if type_name == "technology" or type_name == "recipe" or type_name == "fluid" then return end
	if type_name ~= "item" then assign(data.raw.item[name]) end
	if type_name ~= "item-with-entity-data" then assign(data.raw["item-with-entity-data"][name]) end
	-- The generated explosion is the one linked by create_explosion. Leave
	-- the base explosion alone when a separate AR variant exists.
	assign(data.raw.explosion["ar-" .. name .. "-explosion"] or data.raw.explosion[name .. "-explosion"])
	assign(data.raw.corpse[name .. "-remnants"])
end

function icons.assign_icons_to_prototype_and_related_prototypes(name, type_name, icon_data, pictures)
	assert(name and name ~= "", "Недопустимый параметр: 'name' не должен быть nil или пустой строкой.")
	assign_prepared(name, type_name, icons.add_missing_icons_defaults(icon_data, type_name == "technology"), pictures)
end

---@class DeferrableIconData
---@field name string
---@field type_name string
---@field icon_data data.IconData[]
---@field pictures? data.SpriteVariations
---@class DeferrableIconDatum
---@field name string
---@field type_name string
---@field icon_datum data.IconData
---@field pictures? data.SpriteVariations

---The misspelling in this public function name is part of the existing API.
function icons.store_icon_for_deferred_assigment_in_stage(store, stage, entry)
	assert(store and stage and entry, "Для отложенного назначения значка нужны хранилище, этап и описание.")
	assert(entry.name and entry.name ~= "" and entry.type_name and entry.type_name ~= "", "Не указано имя или тип прототипа.")
	local technology = entry.type_name == "technology"
	local snapshot = { name = entry.name, type_name = entry.type_name, pictures = util.copy(entry.pictures) }
	if entry.icon_datum then
		snapshot.icon_datum = normalize(entry.icon_datum, technology)
	else
		assert(entry.icon_data and entry.icon_data[1], "Требуется непустой массив 'icon_data' или поле 'icon_datum'.")
		snapshot.icon_data = icons.add_missing_icons_defaults(entry.icon_data, technology)
	end
	local queue = store[stage] or {}
	store[stage] = queue
	queue[#queue + 1] = snapshot
end

function icons.assign_deferrable_icon(entry)
	local layers = entry.icon_datum and { entry.icon_datum } or entry.icon_data
	if layers then icons.assign_icons_to_prototype_and_related_prototypes(entry.name, entry.type_name, layers, entry.pictures) end
end

function icons.assign_icons_deferred_to_stage(store, stage)
	local queue = store[stage]
	if queue then for _, entry in ipairs(queue) do icons.assign_deferrable_icon(entry) end end
end

-- Only the private, one-shot queue can transfer its normalized snapshots.
-- The public store above stays replayable and never aliases live prototypes.
function icons.consume_stage(store, stage)
	local queue = store[stage]
	if not queue then return end
	store[stage] = nil
	for _, entry in ipairs(queue) do
		local layers = entry.icon_data or { entry.icon_datum }
		assign_prepared(entry.name, entry.type_name, layers, entry.pictures)
	end
end

---Overlay order follows argument order, including optional nil slots.
function icons.combine_icons(is_technology_icon, ...)
	local result = {}
	for i = 1, select("#", ...) do
		local input = select(i, ...)
		if input and input.icon then
			result[#result + 1] = normalize(input, is_technology_icon)
		elseif input then
			append_layers(result, input, is_technology_icon)
		end
	end
	return result
end

-- Transform detached layers in place: scale the existing offset first, then
-- add the destination shift. Omitting shift is equivalent to adding {0, 0}.
local function transform(layers, scale, shift, tint, first)
	if not scale and not shift and not tint then return layers end
	for i = first or 1, #layers do
		local layer = layers[i]
		if scale then
			layer.scale = layer.scale * scale
			layer.shift = util.mul_shift(layer.shift, scale)
		end
		if shift then layer.shift = util.add_shift(layer.shift or { 0, 0 }, shift) end
		if tint then layer.tint = util.copy(tint) end
	end
	return layers
end

function icons.transform_icon(icon_data, scale, shift, tint, is_technology_icon)
	return transform(icons.add_missing_icons_defaults(icon_data, is_technology_icon), scale, shift, tint)
end

function icons.scale_icon(icon_data, scalar, is_technology_icon)
	return icons.transform_icon(icon_data, scalar, nil, nil, is_technology_icon)
end

function icons.add_icons_from_prototype_to_icons_by_reference(icon_data, prototype, scale, shift, tint)
	assert(icon_data, "Недопустимый параметр: 'icon_data' не должен быть nil.")
	if not prototype then return util.copy(icon_data) end
	local result = icons.add_missing_icons_defaults(icon_data, prototype.type == "technology")
	local first = #result + 1
	append_prototype(result, prototype)
	return transform(result, scale, shift, tint, first)
end

function icons.add_icons_from_prototype_to_icon_by_reference(icon_datum, prototype, scale, shift, tint)
	assert(icon_datum and icon_datum.icon, "'icon_datum' должен содержать поле 'icon'.")
	return icons.add_icons_from_prototype_to_icons_by_reference({ icon_datum }, prototype, scale, shift, tint)
end

function icons.add_icons_from_prototype_to_icons_by_name(icon_data, name, type_name, scale, shift, tint)
	return icons.add_icons_from_prototype_to_icons_by_reference(icon_data, named(name, type_name), scale, shift, tint)
end

function icons.add_icons_from_prototype_to_icon_by_name(icon_datum, name, type_name, scale, shift, tint)
	return icons.add_icons_from_prototype_to_icon_by_reference(icon_datum, named(name, type_name), scale, shift, tint)
end

---@class IconTransforms
---@field scale? number
---@field shift? data.Vector
---@field tint? data.Color
---@field is_technology_icon? boolean
---@class IconDatumSource : IconTransforms
---@field icon_datum data.IconData
---@class IconDataSource : IconTransforms
---@field icon_data data.IconData[]
---@class PrototypeIconSource : IconTransforms
---@field name string
---@field type_name string
---@alias IconSource IconDatumSource|IconDataSource|PrototypeIconSource
---@alias IconSources IconSource[]

-- Append directly to the private result, never to the source stack. Only
-- the new range receives this source's transform, even for repeated donors.
local function append_source(result, source)
	if source.icon_data and source.icon_data[1] then return append_layers(result, source.icon_data, source.is_technology_icon) end
	if source.icon_datum then
		result[#result + 1] = normalize(source.icon_datum, source.is_technology_icon)
		return result
	end
	if not source.name or not source.type_name then return end
	local prototype = named(source.name, source.type_name)
	if prototype and prototype.type == "recipe" and not (prototype.icon or (prototype.icons and prototype.icons[1])) then
		prototype = icons.recipe_icon_product(prototype)
	end
	if prototype and (prototype.icon or (prototype.icons and prototype.icons[1])) then
		return append_prototype(result, prototype)
	end
end

local function compose_sources(result, sources, technology, first_is_base)
	assert(sources, "Недопустимый параметр: 'sources' не должен быть nil.")
	local missing = false
	for i, source in ipairs(sources) do
		local first = #result + 1
		if not append_source(result, source) then
			result[first] = blank(technology)
			missing = true
		end
		if i == 1 and first_is_base then
			transform(result, nil, nil, source.tint, first)
		else
			transform(result, source.scale, source.shift, source.tint, first)
		end
	end
	return result, missing
end

function icons.add_icons_from_sources_to_icons(icon_data, sources, is_technology_icon)
	return compose_sources(icons.add_missing_icons_defaults(icon_data, is_technology_icon), sources, is_technology_icon, false)
end

function icons.create_icons_from_sources(sources)
	assert(sources and sources[1], "Требуется хотя бы один источник значка.")
	return compose_sources({}, sources, false, true)
end

function icons.create_and_assign_combined_icons_from_sources_to_recipe(recipe_icon_source_map)
	for name, sources in pairs(recipe_icon_source_map) do
		local recipe = data.raw.recipe[name]
		if recipe and sources[1] then
			local layers, missing = icons.create_icons_from_sources(sources)
			-- A blank is useful for previews, not as the new live recipe icon.
			if not missing then recipe.icon, recipe.icon_size, recipe.icons = nil, nil, layers end
		end
	end
end

---@alias IconSymbol "area-drill"|"filter"|"shield"
---@alias IconLetter "F"|"H"|"L"|"M"|"S"
local symbols = { ["area-drill"] = true, filter = true, shield = true }
local letters = { F = true, H = true, L = true, M = true, S = true }
local function badge(path, tint)
	local file = "__reskins-library__/graphics/icons/" .. path .. ".png"
	return {
		{ icon = file, icon_size = 64, scale = 0.5 },
		{ icon = file, icon_size = 64, scale = 0.5, tint = util.get_color_with_alpha(tint, 0.75, true) },
	}
end

function icons.get_symbol(symbol, tint)
	assert(symbols[symbol], "Недопустимый параметр: 'symbol' должен быть одним из значений 'area-drill', 'filter' или 'shield'.")
	return badge("symbols/" .. symbol .. "-symbol", tint)
end

function icons.get_letter(letter, tint)
	assert(letters[letter], "Недопустимый параметр: 'letter' должен быть одним из значений 'F', 'H', 'L', 'M' или 'S'.")
	return badge("letters/letter-" .. letter:lower(), tint)
end

local function split_badges(icon_data, pattern)
	assert(icon_data, "Недопустимый параметр: 'icon_data' не должен быть nil.")
	local kept, removed = {}, {}
	for _, layer in ipairs(icon_data) do
		local target = reskins_layer(layer) and layer.icon:find(pattern) and removed or kept
		target[#target + 1] = clone_layer(layer)
	end
	return kept, removed[1] and removed or nil
end

function icons.remove_symbols_from_icons(icon_data)
	return split_badges(icon_data, "%-symbol%.png$")
end

function icons.remove_letters_from_icons(icon_data)
	return split_badges(icon_data, "/letter%-%a%.png$")
end

---@alias EquipmentCategory "defense"|"energy"|"offense"|"utility"
local equipment_colors = { offense = "#e62c2c", defense = "#3282d1", energy = "#32d167", utility = "#cccccc" }
function icons.get_equipment_icon_background(category)
	local color = equipment_colors[category]
	assert(color, "Недопустимый параметр: 'category' должен быть одним из значений 'defense', 'energy', 'offense' или 'utility'.")
	return {
		icon = "__reskins-library__/graphics/icons/backgrounds/equipment-background.png",
		icon_size = 64, scale = 0.5, tint = util.color(color),
	}
end

return icons

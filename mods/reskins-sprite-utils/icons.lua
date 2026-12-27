--- Sprite Utils: icon layers, composition, extraction and deferred assignment.
---@class Reskins.SpriteUtils.Icons
local icons = {}
local util = require("util")

-- Expected display sizes and the default *source* size are different things.
-- The space-location preset refers to starmap icons only.
local sizes = {
	["space-location"] = 512, technology = 256, achievement = 128,
	["item-group"] = 128, shortcut = 32, ["shortcut-small"] = 24,
}
local function expected(kind)
	if type(kind) == "string" and kind:match("%-achievement$") then return 128 end
	return sizes[kind] or defines.constant.default_icon_size
end

local function normal_kind(kind)
	if kind == "space-location" or kind == "planet" then return "default" end
	return kind
end

local function named(name, kind)
	assert(name and name ~= "", "Недопустимый параметр: 'name' не должен быть nil или пустой строкой.")
	assert(kind and kind ~= "", "Недопустимый параметр: 'type_name' не должен быть nil или пустой строкой.")
	local group = data.raw[kind]
	return group and group[name]
end

---@param icon_type? IconDefaultsType
---@return data.IconData
function icons.empty_icon(icon_type)
	return { icon = "__core__/graphics/empty.png", icon_size = 1, scale = expected(icon_type) / 2 }
end

function icons.clear_icon_from_prototype(prototype)
	if prototype then prototype.icon, prototype.icon_size, prototype.icons = nil, nil, nil end
end

function icons.clear_icon_from_named_prototype(name, type_name)
	icons.clear_icon_from_prototype(named(name, type_name))
end

---Validate a layer and resolve its dimensions without copying its other fields.
---@param icon_datum data.IconData
---@param defaults_type? IconDefaultsType
---@return number size, number scale
function icons.layer_dimensions(icon_datum, defaults_type)
	assert(type(icon_datum) == "table" and not icon_datum[1], "'icon_datum' должен иметь тип IconData, а не быть массивом.")
	local file = icon_datum.icon
	assert(type(file) == "string" and file:match("^__[^/]+__/.+%.[%w]+$"), "Недопустимый путь к значку: " .. tostring(file))
	local size = icon_datum.icon_size or defines.constant.default_icon_size
	assert(type(size) == "number" and size > 0 and size % 1 == 0, "'icon_size' должен быть положительным целым числом.")
	return size, icon_datum.scale or expected(defaults_type) / (2 * size)
end

---Return a detached layer, keeping explicit false values and optional GUI flags.
---@param icon_datum data.IconData
---@param defaults_type? IconDefaultsType
---@return data.IconData
function icons.add_missing_icon_defaults(icon_datum, defaults_type)
	local size, scale = icons.layer_dimensions(icon_datum, defaults_type)
	local layer = util.copy(icon_datum)
	layer.icon_size, layer.scale = size, scale
	return layer
end

---@param icon_data data.IconData[]
---@param defaults_type? IconDefaultsType
---@return data.IconData[]
function icons.add_missing_icons_defaults(icon_data, defaults_type)
	assert(icon_data, "Недопустимый параметр: 'icon_data' не должен быть nil.")
	local result = {}
	for i, layer in ipairs(icon_data) do result[i] = icons.add_missing_icon_defaults(layer, defaults_type) end
	return result
end

local function create(kind, file, size, scale, shift, tint)
	return icons.add_missing_icon_defaults({ icon = file, icon_size = size, scale = scale, shift = shift, tint = tint }, kind)
end

function icons.create_icon(icon, icon_size, scale, shift, tint)
	return create("default", icon, icon_size, scale, shift, tint)
end

function icons.create_technology_icon(icon, icon_size, scale, shift, tint)
	return create("technology", icon, icon_size, scale, shift, tint)
end

local function extract(prototype, field, kind)
	if not prototype then return nil end
	local layers = prototype[field .. "s"]
	if layers and layers[1] then return icons.add_missing_icons_defaults(layers, kind) end
	local file = prototype[field]
	if file then return { create(kind, file, prototype[field .. "_size"]) } end
end

---Read explicit icons only. A recipe may inherit its icon; resolving its product
---is not equivalent to copying the recipe's own layers.
---@param prototype PrototypeWithIcons
---@return data.IconData[]
function icons.get_icon_from_prototype(prototype)
	assert(prototype, "Недопустимый параметр: 'prototype' не должен быть nil.")
	local result = extract(prototype, "icon", normal_kind(prototype.type))
	assert(result, "Для прототипа должно быть задано поле 'icon' или 'icons'.")
	return result
end

function icons.get_icon_from_named_prototype(name, type_name)
	local prototype = named(name, type_name)
	if prototype then return icons.get_icon_from_prototype(prototype) end
end

function icons.get_dark_background_icon_from_prototype(item_prototype)
	return extract(item_prototype, "dark_background_icon", "default")
end

function icons.get_dark_background_icon_from_named_prototype(name, type_name)
	return icons.get_dark_background_icon_from_prototype(named(name, type_name))
end

function icons.get_starmap_icon_from_prototype(space_location_prototype)
	return extract(space_location_prototype, "starmap_icon", "space-location")
end

function icons.get_starmap_icon_from_named_prototype(name, type_name)
	return icons.get_starmap_icon_from_prototype(named(name, type_name))
end

-- Only an existing copy of the old product icon can safely be replaced by
-- inheritance. In particular, main_product = "" requires an explicit icon.
local function inherit_product_icon(product)
	local recipe = data.raw.recipe[product.name]
	if not recipe or not (recipe.icon or recipe.icons) then return end
	local results = recipe.results
	if not results or not results[1] then return end
	local main = recipe.main_product or (#results == 1 and results[1].name)
	if main ~= product.name then return end
	local kind = product.type == "fluid" and "fluid" or "item"
	for _, result in ipairs(results) do
		if result.name == main and (result.type or "item") == kind then
			if recipe.icons and product.icons and table.compare(recipe.icons, product.icons) then
				icons.clear_icon_from_prototype(recipe)
			elseif not recipe.icons and not product.icons and recipe.icon and recipe.icon == product.icon
				and (recipe.icon_size or 64) == (product.icon_size or 64) then
				icons.clear_icon_from_prototype(recipe)
			end
			return
		end
	end
end

local function visit_refs(value, visit)
	if type(value) == "string" then
		visit(value)
	elseif type(value) == "table" then
		if value.name then visit(value.name) else
			for _, entry in ipairs(value) do visit_refs(entry, visit) end
		end
	end
end

---Assign independent layer tables to the target, its item and its death effects.
---Missing pictures retain existing variations. Pass false to explicitly use the new icon on the ground.
function icons.assign_icons_to_prototype_and_related_prototypes(name, type_name, icon_data, pictures)
	assert(name and name ~= "", "Недопустимый параметр: 'name' не должен быть nil или пустой строкой.")
	local layers = icons.add_missing_icons_defaults(icon_data, normal_kind(type_name))
	assert(layers[1], "Массив слоёв значка не должен быть пустым.")
	local group = data.raw[type_name]
	local prototype = group and group[name]
	local seen, used = {}, false
	local function assign(target)
		if not target or seen[target] then return end
		seen[target] = true
		local item = defines.prototypes.item[target.type]
		if item or target.type == "fluid" then inherit_product_icon(target) end
		target.icon, target.icon_size = nil, nil
		target.icons = used and util.copy(layers) or layers
		used = true
		if item and pictures ~= nil then target.pictures = pictures and util.copy(pictures) or nil end
	end
	assign(prototype)
	if type_name == "recipe" or type_name == "technology" or type_name == "fluid" then return end
	assign(data.raw.item[name])
	assign(data.raw["item-with-entity-data"][name])
	if not prototype or defines.prototypes.item[type_name] or type_name == "corpse" or type_name == "explosion" then return end
	local function explosion(id) assign(data.raw.explosion[id]) end
	local function corpse(id) assign(data.raw.corpse[id]) end
	explosion(name .. "-explosion")
	explosion("ar-" .. name .. "-explosion")
	corpse(name .. "-remnants")
	corpse("ar-" .. name .. "-remnants")
	visit_refs(prototype.dying_explosion, explosion)
	visit_refs(prototype.corpse, corpse)
end

---@param entry DeferrableIconData|DeferrableIconDatum
function icons.assign_deferrable_icon(entry)
	local layers = entry.icon_datum and { entry.icon_datum } or entry.icon_data
	if layers then icons.assign_icons_to_prototype_and_related_prototypes(entry.name, entry.type_name, layers, entry.pictures) end
end

---@alias Reskins.SpriteUtils.DeferredIconStore table<Reskins.SpriteUtils.Defines.Stage, (DeferrableIconData|DeferrableIconDatum)[]>
---Queue a snapshot: callers can reuse the same descriptor for the next tier.
function icons.store_icon_for_deferred_assignment_in_stage(store, stage, entry)
	assert(store and stage and entry, "Для отложенного назначения значка нужны хранилище, этап и описание.")
	assert(entry.name and entry.name ~= "" and entry.type_name and entry.type_name ~= "", "Не указано имя или тип прототипа.")
	local kind = normal_kind(entry.type_name)
	local snapshot = { name = entry.name, type_name = entry.type_name, pictures = util.copy(entry.pictures) }
	if entry.icon_datum then
		snapshot.icon_datum = icons.add_missing_icon_defaults(entry.icon_datum, kind)
	else
		assert(entry.icon_data and entry.icon_data[1], "Требуется непустой массив 'icon_data' или поле 'icon_datum'.")
		snapshot.icon_data = icons.add_missing_icons_defaults(entry.icon_data, kind)
	end
	local queue = store[stage] or {}
	store[stage] = queue
	queue[#queue + 1] = snapshot
end

function icons.assign_icons_deferred_to_stage(store, stage)
	local queue = store[stage]
	if queue then for _, entry in ipairs(queue) do icons.assign_deferrable_icon(entry) end end
end

---Combine layers in argument order, allowing omitted optional overlays.
function icons.compose_icons(defaults_type, ...)
	local result = {}
	for i = 1, select("#", ...) do
		local input = select(i, ...)
		if input and input.icon then
			result[#result + 1] = icons.add_missing_icon_defaults(input, defaults_type)
		elseif input then
			for _, layer in ipairs(input) do result[#result + 1] = icons.add_missing_icon_defaults(layer, defaults_type) end
		end
	end
	return result
end

-- Transform only detached layers. Scale existing offsets even without an
-- additional shift; translation is applied afterwards in destination pixels.
local function transform(layers, scale, shift, tint)
	if not scale and not shift and not tint then return layers end
	for _, layer in ipairs(layers) do
		if scale then
			layer.scale = layer.scale * scale
			layer.shift = util.mul_shift(layer.shift, scale)
		end
		if shift then layer.shift = util.add_shift(layer.shift or { 0, 0 }, shift) end
		if tint then layer.tint = util.copy(tint) end
	end
	return layers
end

function icons.transform_icon(icon_data, scale, shift, tint, defaults_type)
	return transform(icons.add_missing_icons_defaults(icon_data, defaults_type), scale, shift, tint)
end

function icons.scale_icon(icon_data, scalar, defaults_type)
	return icons.transform_icon(icon_data, scalar, nil, nil, defaults_type)
end

local function append(target, layers)
	for _, layer in ipairs(layers) do target[#target + 1] = layer end
end

function icons.add_icons_from_prototype_to_icons(icon_data, prototype, scale, shift, tint)
	assert(icon_data, "Недопустимый параметр: 'icon_data' не должен быть nil.")
	if not prototype then return util.copy(icon_data) end
	local result = icons.add_missing_icons_defaults(icon_data, normal_kind(prototype.type))
	append(result, transform(icons.get_icon_from_prototype(prototype), scale, shift, tint))
	return result
end

function icons.add_icons_from_prototype_to_icon(icon_datum, prototype, scale, shift, tint)
	assert(icon_datum and icon_datum.icon, "'icon_datum' должен содержать поле 'icon'.")
	return icons.add_icons_from_prototype_to_icons({ icon_datum }, prototype, scale, shift, tint)
end

function icons.add_icons_from_prototype_to_icons_by_name(icon_data, name, type_name, scale, shift, tint)
	return icons.add_icons_from_prototype_to_icons(icon_data, named(name, type_name), scale, shift, tint)
end

function icons.add_icons_from_prototype_to_icon_by_name(icon_datum, name, type_name, scale, shift, tint)
	return icons.add_icons_from_prototype_to_icon(icon_datum, named(name, type_name), scale, shift, tint)
end

local function from_source(source, default)
	local kind = source.defaults_type or normal_kind(source.type_name) or default
	if source.icon_data and source.icon_data[1] then return icons.add_missing_icons_defaults(source.icon_data, kind) end
	if source.icon_datum then return { icons.add_missing_icon_defaults(source.icon_datum, kind) } end
	-- The public getter requires explicit artwork. A named composition may
	-- also refer to an optional prototype or a recipe with inherited art.
	if source.name and source.type_name then
		return extract(named(source.name, source.type_name), "icon", normal_kind(source.type_name))
	end
end

local function compose_sources(result, sources, default, first_is_base)
	assert(sources, "Недопустимый параметр: 'sources' не должен быть nil.")
	local missing = false
	for i, source in ipairs(sources) do
		local layers = from_source(source, default)
		if not layers then
			layers = { icons.empty_icon(default) }
			missing = true
		end
		if i == 1 and first_is_base then
			transform(layers, nil, nil, source.tint)
		else
			transform(layers, source.scale, source.shift, source.tint)
		end
		append(result, layers)
	end
	return result, missing
end

function icons.add_icons_from_sources_to_icons(icon_data, sources, defaults_type)
	return compose_sources(icons.add_missing_icons_defaults(icon_data, defaults_type), sources, defaults_type, false)
end

function icons.create_icons_from_sources(sources)
	assert(sources and sources[1], "Требуется хотя бы один источник значка.")
	return compose_sources({}, sources, nil, true)
end

function icons.create_and_assign_composed_icons_from_sources_to_recipe(recipe_icon_source_map)
	for name, sources in pairs(recipe_icon_source_map) do
		local recipe = data.raw.recipe[name]
		if recipe and sources[1] then
			local layers, missing = icons.create_icons_from_sources(sources)
			-- Composition already returned detached, normalized layers. Keep
			-- previous art or product inheritance if any source was absent.
			if not missing then recipe.icon, recipe.icon_size, recipe.icons = nil, nil, layers end
		end
	end
end

return icons

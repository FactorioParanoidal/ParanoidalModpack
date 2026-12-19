-- Icons and reversible UC-A2 exchanges. Input and output never share product
-- tables: the fork scales purchases and sales independently in final fixes.
local lib = yi.lib
local atomics = lib.recipe.atomics or {}
local crushing = lib.recipe.crushing or {}
lib.recipe.atomics, lib.recipe.crushing = atomics, crushing

local function source(name, kind)
	if not kind then kind = lib.item.get_type(name) end
	if kind == "item" and not (data.raw.item and data.raw.item[name]) then
		kind = lib.item.get_type(name)
		if kind == "fluid" then return end
	end
	return data.raw[kind] and data.raw[kind][name]
end

local function layers(proto, fallback_size)
	if not proto then return end
	if proto.icons and #proto.icons > 0 then return table.deepcopy(proto.icons) end
	if not proto.icon then return end
	local size = proto.icon_size or fallback_size or 64
	return {{icon = proto.icon, icon_size = size, scale = 32 / size}}
end

local function icon(name, direction, size, kind)
	local result = layers(source(name, kind), size)
	if not result then return end
	local arrow = direction == "up" and "up-arrow" or "down-arrow"
	result[#result + 1] = {icon = "__Yuoki__/graphics/icons/atomics/atomics-" .. arrow .. ".png",
		icon_size = 128, scale = 0.25}
	return result
end

function atomics.item_down(name, size) return icon(name, "down", size, "item") end
function atomics.item_up(name, size) return icon(name, "up", size, "item") end
function atomics.fluid_down(name, size) return icon(name, "down", size, "fluid") end
function atomics.fluid_up(name, size) return icon(name, "up", size, "fluid") end

local item_groups = {ore = {2, 11}, ["ore-space-age"] = {3, 12}, ["ore-int"] = {4, 13}}
local fluid_groups = {fluid = {7, 14}, ["fluid-space-age"] = {8, 14}, ["fluid-int"] = {9, 15}}
local function exchange(kind, name, size, amount, price, group, sell_only)
	local function material() return {type = kind, name = name, amount = amount or 20} end
	local function currency() return {type = "item", name = "y-unicomp-a2", amount = price or 1} end
	local function make(id, key, subgroup, direction, input, output)
		return {
			type = "recipe", name = id,
			localised_name = {"recipe-name." .. key, {kind .. "-name." .. name}},
			order = "a", energy_required = 2, enabled = true,
			ingredients = {input}, results = {output}, main_product = output.name,
			subgroup = "j-y-atomics-" .. subgroup, categories = {"yuoki-atomics"},
			icons = icon(name, direction, size, kind), auto_recycle = false, allow_quality = false,
		}
	end
	local sell = make("y-ac-" .. name .. "2uc", "y-ac", group[1], "down", material(), currency())
	local buy
	if not sell_only then
		buy = make("y-ac-uc2" .. name, "y-ac-uc2", group[2], "up", currency(), material())
	end
	data:extend({sell, buy})
	-- The first pass collects data.lua prototypes in bulk. Only register late
	-- exchanges here, without taking two full snapshots of the foreign recipes.
	local owned = YUOKI_PARANOIDAL and YUOKI_PARANOIDAL.owned_recipes
	if owned then
		owned[sell.name] = true
		if buy then owned[buy.name] = true end
	end
	return sell, buy
end

function atomics.recipes_make_item(name, size, amount, price, subgroup, sell_only)
	return exchange("item", name, size, amount, price, item_groups[subgroup] or item_groups["ore-int"], sell_only)
end

function atomics.recipes_make_fluid(name, size, amount, price, subgroup, sell_only)
	return exchange("fluid", name, size, amount, price, fluid_groups[subgroup] or fluid_groups["fluid-int"], sell_only)
end

function atomics.update_d_icon(source_type, source_name, target_type, target_name, direction)
	local target = data.raw[target_type] and data.raw[target_type][target_name]
	if not target then return end
	local icons = icon(source_name, direction, nil, source_type)
	if icons then
		target.icons = icons
		target.icon, target.icon_size, target.icon_mipmaps = nil, nil, nil
	end
end

function atomics.update_auto_icon(source_name, target_name, direction)
	local kind
	if data.raw.item[target_name] then kind = "item"
	elseif data.raw.fluid[target_name] then kind = "fluid"
	elseif data.raw.recipe[target_name] then kind = "recipe"
	else kind = lib.item.get_type(target_name) end
	if kind then return atomics.update_d_icon(nil, source_name, kind, target_name, direction) end
	log("yi.lib: Could not find target " .. tostring(target_name))
end

-- Slot scales are relative to a raw 64 px sprite. Transform every layer's
-- own scale AND shift from the 32 px recipe coordinate system into its slot.
local function grid(slots)
	local result = {}
	for _, slot in ipairs(slots) do
		local part = layers(source(slot[1]), slot[2])
		if part then
			local factor = 2 * slot[5]
			for _, layer in ipairs(part) do
				local offset = layer.shift or {}
				layer.scale = (layer.scale or 32 / (layer.icon_size or 64)) * factor
				layer.shift = {slot[3] + (offset.x or offset[1] or 0) * factor,
					slot[4] + (offset.y or offset[2] or 0) * factor}
				result[#result + 1] = layer
			end
		end
	end
	return result
end

function crushing.asteroid_1_plus_1(bg, size, main, main_size)
	return grid({{bg, size, -8, -8, 0.2}, {main, main_size, 0, 0, 0.35}})
end

function crushing.asteroid_2_plus_1(a, sa, b, sb, main, main_size)
	return grid({{a, sa, -8, -8, 0.2}, {a, sa, 8, -8, 0.2}, {b, sb, -8, 8, 0.2},
		{b, sb, 8, 8, 0.2}, {main, main_size, 0, 0, 0.35}})
end

function crushing.asteroid_3_plus_1(a, sa, b, sb, c, sc, main, main_size)
	return grid({{a, sa, -8, -8, 0.2}, {b, sb, 8, -8, 0.2}, {c, sc, 0, 8, 0.2},
		{main, main_size, 0, 0, 0.35}})
end

crushing.asteroid_2 = crushing.asteroid_2_plus_1

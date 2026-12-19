-- Data-stage item/recipe helpers. Keep the public Yi API independent of Bob's optional library.
-- Multiple functions used with permission from boblibrary per Bobmeister Nov 7 2024
-- https://discord.com/channels/351216213327609858/497860215010754560/1304116352017109013
local item, recipe, errors = yi.lib.item, yi.lib.recipe, yi.lib.error
local raw = data.raw

local function item_kind(name)
	if raw.item and raw.item[name] then return "item" end
	for kind in pairs(defines.prototypes.item) do
		if raw[kind] and raw[kind][name] then return kind end
	end
end

function item.get_type(name)
	if type(name) ~= "string" then return end
	return item_kind(name) or (raw.fluid and raw.fluid[name] and "fluid")
end

local function basic(kind)
	if kind then return kind == "fluid" and "fluid" or "item" end
end

function item.get_basic_type_simple(name)
	return basic(item.get_type(name)) or "item"
end

function errors.recipe(name, label, description)
	if not raw.recipe[name] then log((description or label or "Recipe") .. " not found: " .. tostring(name)) end
end

function errors.item(name, label)
	if not item.get_type(name) then log((label or "Item") .. " not found: " .. tostring(name)) end
end

local function invalid(row, label)
	log("Invalid " .. label .. ": " .. tostring(type(row) == "table" and row.name or row))
end

function errors.ingredient(row, label) invalid(row, label or "ingredient") end
function errors.result(row, label) invalid(row, label or "result") end

-- Structural normalization also works before the referenced prototype is registered.
local function entry(input, product)
	if type(input) ~= "table" or type(input.name) ~= "string" then return end
	local kind = input.type or item.get_basic_type_simple(input.name)
	if kind ~= "item" and kind ~= "fluid" then return end
	local row = table.deepcopy(input)
	row.type = kind
	local amount, lo, hi = row.amount, row.amount_min, row.amount_max
	if amount ~= nil then
		if type(amount) ~= "number" or amount < 0 or lo or hi then return end
		if kind == "item" then row.amount = math.floor(amount) end
		if not product and row.amount == 0 then return end
	elseif product and type(lo) == "number" and type(hi) == "number" and lo >= 0 and lo <= hi then
		if kind == "item" then row.amount_min, row.amount_max = math.floor(lo), math.ceil(hi) end
	else
		return
	end
	if product and row.probability ~= nil then
		row.independent_probability = row.independent_probability or row.probability
		row.probability = nil
	end
	return row
end

function item.ingredient_simple(input)
	local row = entry(input, false)
	if not row then errors.ingredient(input) end
	return row
end

function item.result_simple(input)
	local row = entry(input, true)
	if not row then errors.result(input) end
	return row
end

function item.result(input)
	local row = item.result_simple(input)
	if not row then return end
	if row.type == "fluid" then
		if raw.fluid and raw.fluid[row.name] then return row end
	elseif item_kind(row.name) then
		return row
	end
	errors.result(row, row.type .. " product")
end

local function fixed(row)
	return row and row.amount and (row.independent_probability or 1) == 1
		and not row.shared_probability and (row.extra_count_fraction or 0) == 0
end

-- Both arguments are private copies. Never fold two random rolls or change
-- which material, fluidbox, quality or temperature receives an exclusion.
local function combine(a, b)
	if not fixed(a) or not fixed(b) or a.type ~= b.type or a.name ~= b.name then return end
	local total = a.amount + b.amount
	if a.type == "item" and total > 65535 then return end
	local stats_a, stats_b = a.ignored_by_stats, b.ignored_by_stats
	local prod_a, prod_b = a.ignored_by_productivity, b.ignored_by_productivity
	if (stats_a or 0) > a.amount or (stats_b or 0) > b.amount
		or (prod_a or 0) > a.amount or (prod_b or 0) > b.amount then return end
	a.amount, b.amount = nil, nil
	a.ignored_by_stats, b.ignored_by_stats = nil, nil
	a.ignored_by_productivity, b.ignored_by_productivity = nil, nil
	if not table.compare(a, b) then return end
	a.amount = total
	if stats_a or stats_b then a.ignored_by_stats = (stats_a or 0) + (stats_b or 0) end
	if prod_a or prod_b then
		a.ignored_by_productivity = (prod_a or stats_a or 0) + (prod_b or stats_b or 0)
	end
	return a
end

function item.combine(left, right)
	return combine(item.result(left), item.result(right))
end

local function append(list, row)
	if fixed(row) then
		for i, old in ipairs(list) do
			if old.name == row.name and (old.type or "item") == row.type then
				local merged = combine(entry(old, true), table.deepcopy(row))
				if merged then list[i] = merged; return true end
			end
		end
	end
	list[#list + 1] = row
	return true
end

function item.add(list, input)
	local row = item.result(input)
	if row and type(list) == "table" then return append(list, row) end
	return false
end

function item.remove(list, name)
	if type(list) ~= "table" or type(name) ~= "string" then return false end
	local removed = false
	for i = #list, 1, -1 do
		if list[i].name == name then table.remove(list, i); removed = true end
	end
	return removed
end

local function convert(amount, target)
	if target == "fluid" then return amount * 10 end
	return math.ceil(amount / 10)
end

local function replace_ingredient(proto, old, new, kind)
	local list = proto.ingredients
	if not list then return false end
	local found, existing
	for i, row in ipairs(list) do
		if row.name == old then
			-- A name-only request cannot resolve two source namespaces or ports.
			if found then return false end
			found = i
		elseif row.name == new and (row.type or "item") == kind then
			if existing then return false end
			existing = i
		end
	end
	if not found then return false end
	local row = item.ingredient_simple(list[found])
	if not row then return false end
	if row.type ~= kind then
		local stats = row.ignored_by_stats
		row = {type = kind, amount = convert(row.amount, kind), ignored_by_stats = stats and convert(stats, kind)}
	end
	row.name = new
	if kind == "item" and row.amount > 65535 then return false end
	if existing then
		row = combine(entry(list[existing], false), row)
		if not row then return false end
	end
	local updated = {}
	for i, input in ipairs(list) do
		if i == (existing or found) then updated[#updated + 1] = row
		elseif i ~= found then updated[#updated + 1] = input end
	end
	proto.ingredients = updated
	return true
end

function recipe.replace_ingredient(name, old, new)
	local proto, kind = raw.recipe[name], basic(item.get_type(new))
	if not proto then errors.recipe(name); return false end
	if not kind or type(old) ~= "string" or old == new then return false end
	return replace_ingredient(proto, old, new, kind)
end

function recipe.replace_ingredient_in_all(old, new)
	local kind = basic(item.get_type(new))
	if not kind or type(old) ~= "string" or old == new then return end
	for _, proto in pairs(raw.recipe) do replace_ingredient(proto, old, new, kind) end
end

function recipe.add_result(name, input)
	local proto = raw.recipe[name]
	if not proto then errors.recipe(name); return false end
	local row = item.result(input)
	if not row then return false end
	proto.results = proto.results or {}
	return append(proto.results, row)
end

function recipe.remove_result(name, target)
	local proto = raw.recipe[name]
	if not proto or not item.remove(proto.results, target) then return false end
	if proto.main_product == target then proto.main_product = nil end
	return true
end

function recipe.replace_result(name, old, new, amount)
	local proto, kind = raw.recipe[name], basic(item.get_type(new))
	if not proto or not kind or type(old) ~= "string" or old == new then return false end
	local index
	for i, row in ipairs(proto.results or {}) do
		if row.name == old then
			if index then return false end -- preserve distinct rolls rather than guessing an allocation
			index = i
		end
	end
	if not index then return false end
	local row = item.result_simple(proto.results[index])
	if not row then return false end
	if row.type ~= kind then
		if row.extra_count_fraction and row.extra_count_fraction ~= 0 then return false end
		local converted = {type = kind, independent_probability = row.independent_probability,
			shared_probability = row.shared_probability, show_details_in_recipe_tooltip = row.show_details_in_recipe_tooltip}
		for _, key in ipairs({"amount", "amount_min", "amount_max", "ignored_by_stats", "ignored_by_productivity"}) do
			if row[key] then converted[key] = convert(row[key], kind) end
		end
		row = converted
	end
	row.name = new
	if amount ~= nil then
		if row.amount_min then return false end
		row.amount = amount
	end
	row = item.result(row)
	if not row then return false end
	local results = {}
	for i, product in ipairs(proto.results) do results[i] = i == index and row or product end
	proto.results = results
	if proto.main_product == old then proto.main_product = new end
	return true
end

function item.hide(name)
	local kind = item.get_type(name)
	if not kind then errors.item(name); return end
	local proto = raw[kind][name]
	proto.hidden = true
	return proto
end

function item.bulk_retire(replacements)
	local retired = {}
	for name, replacement in pairs(replacements) do
		local proto = item.hide(name)
		if proto then
			proto.hidden_in_factoriopedia, proto.subgroup = true, "other"
			retired[name] = basic(proto.type)
			local suffix = replacement == true and "" or " in favor of " .. tostring(replacement)
			log("Yi-Lib: Retired " .. name .. suffix)
		end
	end
	if not next(retired) then return end
	for _, proto in pairs(raw.recipe) do
		for _, product in ipairs(proto.results or {}) do
			if retired[product.name] == (product.type or "item") then
				proto.enabled, proto.hidden, proto.auto_recycle = false, true, false
				break
			end
		end
	end
end

function item.retire(name)
	if type(name) == "string" then item.bulk_retire({[name] = true}) end
end

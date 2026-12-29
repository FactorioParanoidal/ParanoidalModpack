-- Link Yuoki technologies to producers of their ingredients and crafting machines.
-- This derives unlock prerequisites, not a proof of bootstrap craftability.
local yuoki = YUOKI_PARANOIDAL.tech_names
local T = data.raw.technology

local function active(tech)
	return tech and not tech.hidden and tech.enabled ~= false
end

-- Only index products and machine categories actually requested by Yuoki unlocks.
-- Producers and placement items may belong to any mod.
local main_category = require("prototypes.paranoidal.lib").main_category
local wanted, categories, names = {}, {}, {}
for name in pairs(yuoki) do
	names[#names + 1] = name
	for _, effect in ipairs(T[name].effects) do
		local recipe = data.raw.recipe[effect.recipe]
		for _, ing in ipairs(recipe.ingredients or {}) do wanted[ing.name] = true end
		categories[main_category(recipe)] = true
	end
end
table.sort(names)

local handcraft, machine_categories, machine_items = {}, {}, {}
for _, character in pairs(data.raw.character or {}) do
	for _, c in pairs(character.crafting_categories or {}) do handcraft[c] = true end
end
for _, kind in ipairs({ "assembling-machine", "furnace", "rocket-silo" }) do
	for name, machine in pairs(data.raw[kind] or {}) do
		for _, c in pairs(machine.crafting_categories or {}) do
			if categories[c] and not handcraft[c] then
				machine_categories[name] = machine_categories[name] or {}
				machine_categories[name][c] = true
			end
		end
	end
end
for _, item in pairs(data.raw.item) do
	local places = machine_categories[item.place_result]
	if places then
		wanted[item.name] = true
		for c in pairs(places) do
			machine_items[c] = machine_items[c] or {}
			table.insert(machine_items[c], item.name)
		end
	end
end

-- Index only producers of requested products, in recipe order. A relevant recipe
-- gets one unlock list even when several of its products are needed.
local producers, unlocked_by = {}, {}
for name, recipe in pairs(data.raw.recipe) do
	if not recipe.hidden and recipe.results and main_category(recipe) ~= "recycling" and not name:find("^empty%-.+%-barrel$") then
		for _, r in pairs(recipe.results) do
			if wanted[r.name] then
				unlocked_by[name] = unlocked_by[name] or {}
				producers[r.name] = producers[r.name] or {}
				table.insert(producers[r.name], name)
			end
		end
	end
end
for name, tech in pairs(T) do
	if active(tech) then
		for _, e in pairs(tech.effects or {}) do
			local list = e.type == "unlock-recipe" and unlocked_by[e.recipe]
			if list then list[#list + 1] = name end
		end
	end
end

local start = {}
for _, kind in ipairs({ "resource", "tree", "simple-entity", "fish", "plant" }) do
	for _, e in pairs(data.raw[kind] or {}) do
		local m = e.minable or {}
		if m.result then
			start[m.result] = true
		end
		for _, r in pairs(m.results or {}) do
			start[r.name] = true
		end
	end
end
for _, tile in pairs(data.raw.tile or {}) do
	if tile.fluid then
		start[tile.fluid] = true
	end
end
start.steam = true -- boilers and heat exchangers, not recipes

local depth_cache, ancestors_cache = {}, {}
local function reset()
	depth_cache, ancestors_cache = {}, {}
end
local function depth(name, stack)
	if depth_cache[name] then
		return depth_cache[name]
	end
	stack = stack or {}
	if stack[name] then
		return 0
	end
	stack[name] = true
	local d = 0
	for _, p in pairs((T[name] or {}).prerequisites or {}) do
		d = math.max(d, depth(p, stack) + 1)
	end
	stack[name] = nil
	depth_cache[name] = d
	return d
end
local function ancestors(name)
	if ancestors_cache[name] then
		return ancestors_cache[name]
	end
	local seen, stack = {}, { name }
	while #stack > 0 do
		local n = table.remove(stack)
		for _, p in pairs((T[n] or {}).prerequisites or {}) do
			if not seen[p] then
				seen[p] = true
				stack[#stack + 1] = p
			end
		end
	end
	ancestors_cache[name] = seen
	return seen
end

-- technologies that make `thing` (an item/fluid name) available, or true if it is available from the start
-- Only prerequisites change during the passes, never producers or unlocks.
-- Callers read these sets or merge them into their own machine candidate set.
local source_sets = {}
local function sources(thing)
	if start[thing] then
		return true
	end
	if source_sets[thing] then return source_sets[thing] end
	local out = {}
	for _, recipe in pairs(producers[thing] or {}) do
		local unlocks = unlocked_by[recipe]
		-- An enabled recipe with an active unlock is not a starting source.
		if not unlocks[1] and data.raw.recipe[recipe].enabled ~= false then
			start[thing] = true
			return true
		end
		for _, tech in pairs(unlocks) do out[tech] = true end
	end
	if thing then source_sets[thing] = out end
	return out
end

local added, unresolved = {}, {}
local function require_one(tech_name, need, subject, recipe)
	if need == true then
		return false
	end
	local anc = ancestors(tech_name)
	local best, best_depth
	for cand in pairs(need) do
		if cand == tech_name or anc[cand] then
			return false
		end
		if not ancestors(cand)[tech_name] then -- would not create a cycle
			local d = depth(cand)
			if not best or d < best_depth or (d == best_depth and cand < best) then
				best, best_depth = cand, d
			end
		end
	end
	local label = recipe and (subject .. " in " .. recipe) or ("machine for " .. subject)
	if not best then
		unresolved[#unresolved + 1] = tech_name .. ": " .. label
		return false
	end
	table.insert(T[tech_name].prerequisites, best)
	added[#added + 1] = tech_name .. " <- " .. best .. " (" .. label .. ")"
	reset()
	return true
end

-- A whole category has the same candidate set for every recipe and every pass.
local machine_sources = {}
for category, items in pairs(machine_items) do
	local need = {}
	for _, item in ipairs(items) do
		local available = sources(item)
		if available == true then
			need = true
			break
		end
		for tech in pairs(available) do need[tech] = true end
	end
	machine_sources[category] = need
end

for pass = 1, 30 do
	local changed = false
	unresolved = {}
	for _, tech_name in ipairs(names) do
		for _, e in pairs(T[tech_name].effects) do
			local recipe = data.raw.recipe[e.recipe]
			for _, ing in pairs(recipe.ingredients or {}) do
				local need = sources(ing.name)
				if need ~= true and next(need) == nil then
					unresolved[#unresolved + 1] = tech_name .. ": no source for " .. ing.name .. " (" .. e.recipe .. ")"
				elseif require_one(tech_name, need, ing.name, e.recipe) then
					changed = true
				end
			end
			local category = main_category(recipe)
			if not handcraft[category] then
				local need = machine_sources[category]
				if not need or (need ~= true and next(need) == nil) then
					unresolved[#unresolved + 1] = tech_name .. ": no machine for category " .. category .. " (" .. e.recipe .. ")"
				elseif require_one(tech_name, need, category) then
					changed = true
				end
			end
		end
	end
	if not changed then
		break
	end
end

-- drop prerequisites implied by another prerequisite
for _, tech_name in ipairs(names) do
	local prereqs = T[tech_name].prerequisites
	local keep, seen = {}, {}
	for _, p in ipairs(prereqs) do
		local implied = false
		for _, q in ipairs(prereqs) do
			if q ~= p and ancestors(q)[p] then
				implied = true
				break
			end
		end
		if not implied and not seen[p] then
			seen[p] = true
			keep[#keep + 1] = p
		end
	end
	T[tech_name].prerequisites = keep
end
reset()

-- packs: union with the packs of the prerequisites (Yuoki technologies in depth order)
table.sort(names, function(a, b)
	local da, db = depth(a), depth(b)
	if da ~= db then
		return da < db
	end
	return a < b
end)
local pack_changes = {}
for _, tech_name in ipairs(names) do
	local unit = T[tech_name].unit
	local have = {}
	for _, ing in pairs(unit.ingredients) do
		have[ing[1] or ing.name] = true
	end
	for _, p in pairs(T[tech_name].prerequisites) do
		for _, ing in pairs(((T[p] or {}).unit or {}).ingredients or {}) do
			local pack = ing[1] or ing.name
			if not have[pack] then
				have[pack] = true
				table.insert(unit.ingredients, { pack, 1 })
				pack_changes[#pack_changes + 1] = tech_name .. " +" .. pack .. " (from " .. p .. ")"
			end
		end
	end
end

table.sort(added)
log("Yuoki (Paranoidal): derived prerequisites (" .. #added .. "): " .. table.concat(added, "; "))
log("Yuoki (Paranoidal): packs taken from prerequisites (" .. #pack_changes .. "): " .. table.concat(pack_changes, "; "))
if #unresolved > 0 then
	table.sort(unresolved)
	error("Yuoki (Paranoidal): недостижимые рецепты Yuoki:\n" .. table.concat(unresolved, "\n"))
end

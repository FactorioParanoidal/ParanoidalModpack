-- Floor tiles (from Clean Floor): every tile that removes decorations at all removes all of them.
-- Base and AAI stone path, concrete and refined concrete (0.15-0.25) are covered here too.
-- Not while Д-ОК cleans the floors (yield-to-droid.lua).
if require("yield-to-droid").automatic then
	for _, tile in pairs(data.raw.tile or {}) do
		if (tile.decorative_removal_probability or 0) > 0 then
			tile.decorative_removal_probability = 1
		end
	end
end

-- Map generation (from UnPollock): fewer decoratives and no decorative rocks.
local rate = settings.startup["unpollock-decorative-rate"].value
local rocks = settings.startup["unpollock-fake-rocks"].value
if rocks == "keep" then rocks = nil end
if not rocks and rate >= 1 then return end

-- Noise identifiers include '_' and ':'. A quoted name (e.g. var('rock-mask'))
-- must match as a whole; a bare subtraction is not part of an identifier.
local function has_any(s, matches)
	if type(s) ~= "string" then return false end
	local pos = 1
	while true do
		local first = s:find("[a-zA-Z_\"']", pos)
		if not first then return false end
		local ch = s:sub(first, first)
		local token
		if ch == '"' or ch == "'" then
			local last = s:find(ch, first + 1, true)
			if not last then return false end
			token, pos = s:sub(first + 1, last - 1), last + 1
		else
			local _, last = s:find("[a-zA-Z_][a-zA-Z0-9_:]*", first)
			token, pos = s:sub(first, last), last + 1
		end
		if matches(token) then return true end
	end
end

-- Visit exactly the same noise identifiers in definitions and in autoplace.
local empty = {}
local function uses(e, matches)
	if type(e) ~= "table" then return has_any(e, matches) end
	if has_any(e.expression or e.probability_expression, matches) then return true end
	for _, s in pairs(e.local_expressions or empty) do
		if has_any(s, matches) then return true end
	end
	for _, f in pairs(e.local_functions or empty) do
		if has_any(f.expression, matches) then return true end
	end
	return false
end

-- Tokenise each definition at most once. Only unresolved references to other
-- definitions need reverse edges; propagate a match through cycles just once.
local is_rock_name
if rate > 0 and rocks == "by-control" then
	local names = { ["control:rocks"] = true, ["control:rocks:frequency"] = true,
		["control:rocks:size"] = true, ["control:rocks:richness"] = true }
	local functions, expressions = data.raw["noise-function"] or empty, data.raw["noise-expression"] or empty
	local dependents, queue, current = {}, {}
	local function mark(name)
		if names[name] then return end
		names[name] = true
		queue[#queue + 1] = name
	end
	local function reference(token)
		if names[token] then return true end
		if functions[token] or expressions[token] then
			local users = dependents[token]
			if not users then users = {}; dependents[token] = users end
			users[current] = true
		end
	end
	for _, definitions in ipairs({functions, expressions}) do
		for name, def in pairs(definitions) do
			current = name
			if not names[name] and uses(def, reference) then mark(name) end
		end
	end
	local i = 1
	while i <= #queue do
		for name in pairs(dependents[queue[i]] or empty) do mark(name) end
		i = i + 1
	end
	is_rock_name = function(token) return names[token] end
end

local function is_rock(decorative, autoplace)
	if rocks == "by-control" then
		return autoplace.control == "rocks" or uses(autoplace, is_rock_name)
	elseif rocks == "by-order" then
		return (decorative.order or ""):find("[rock]", 1, true) ~= nil
			or (autoplace.order or ""):find("[rock]", 1, true) ~= nil
	elseif rocks == "by-name" then
		for word in decorative.name:gmatch("%w*rock%w*") do
			if word == "rock" or word == "rocks" then return true end
		end
	end
	return false
end

for _, decorative in pairs(data.raw["optimized-decorative"] or {}) do
	local autoplace = decorative.autoplace
	if autoplace and autoplace.probability_expression ~= nil then
		if rate <= 0 or (rocks and is_rock(decorative, autoplace)) then
			autoplace.probability_expression = "0"
		elseif rate < 1 then
			local probability = autoplace.probability_expression
			if type(probability) == "boolean" then probability = probability and 1 or 0 end
			autoplace.probability_expression = "(" .. probability .. ")*" .. rate
		end
	end
end

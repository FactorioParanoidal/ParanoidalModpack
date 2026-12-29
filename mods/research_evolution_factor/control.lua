-- Research raises the evolution of enemy forces (Factorio 2.1 API).
--
-- Every finished level of a counted technology of the "player" force adds an exponent
--   units * pack_cost * 0.00001 * linear_factor + constant_factor * 0.01 * share
-- units: research units of that level as the game charges them (with the map technology price
-- multiplier); pack_cost: sum of amount * science_packet_cost over the unit ingredients;
-- share: params.constant_share of the technology name.
-- Evolution after an exponent x: 1 - (1 - evolution) * exp(-x), on every surface, for every
-- enemy (AI controllable) force. Research by script/command counts the same as by labs.
--
-- Every level counts once per save: storage.counted[name] is the last counted level. A reversed
-- (unresearched) technology keeps its record, so researching it again adds nothing.
--
-- storage.schema: SCHEMA marks a save with this accounting. A save without it (made with the
-- version that did not count science packs) gets its evolution recalculated once, from the
-- researched technologies only: evolution = 1 - exp(-sum of all counted exponents).
--
-- Refund: a technology that is ignored now but has counted levels (storage.counted) gets its exponent x
-- taken back: evolution = max(0, 1 - (1 - evolution) * exp(x)) on every surface for every enemy force,
-- storage.total - x, and its record is removed (counted again if it stops being ignored). Runs on every
-- configuration change and once when storage.ignore_revision differs from params.ignore_revision. The
-- exponent uses the current cost and price multiplier, not the one at research time.
local params = require("parameters")

local SCHEMA = 2
local RESEARCH_FORCE = "player"

local ignore_qol = settings.startup["research-evolution-factor-ignore-qol"].value
local ignore_infinite = settings.startup["research-evolution-factor-ignore-inf"].value

-- A count_formula technology with more than params.max_finite_levels levels is treated as infinite
-- (same rule as evolution-label.lua); an infinite max_level is 4294967295 at runtime.
local function infinite(proto)
	return proto.research_unit_count_formula ~= nil and proto.max_level - proto.level + 1 > params.max_finite_levels
end

local function ignored(proto, name)
	return proto.hidden
		or params.ignored_name(name)
		or (ignore_qol and string.sub(name, 1, 4) == "qol-")
		or (ignore_infinite and infinite(proto))
end

-- 2.0 ResearchIngredient is {name = ..., amount = ...}.
local function pack_cost(tech)
	local sum = 0
	for _, ingredient in pairs(tech.research_unit_ingredients) do
		sum = sum + ingredient.amount * (params.science_packet_cost[ingredient.name] or 1)
	end
	return sum
end

-- A formula's current unfinished level already includes the map multiplier.
local function formula_count(tech, proto, formula, level)
	if level == tech.level and not tech.researched then
		return tech.research_unit_count
	end
	local ok, count = pcall(helpers.evaluate_expression, formula, { L = level, l = level })
	if not ok or type(count) ~= "number" then
		return tech.research_unit_count
	end
	local multiplier = 1
	if not proto.ignore_tech_cost_multiplier then
		multiplier = game.difficulty_settings.technology_price_multiplier
	end
	return math.max(1, math.floor(math.floor(count) * multiplier))
end

-- Only the unit count varies across levels. Accumulate into the caller's sum
-- so refunds and path estimates keep their original floating-point order.
local function add_levels(sum, tech, proto, first, last)
	if first > last then return sum end
	local constant = params.constant_factor * 0.01 * params.constant_share(tech.name)
	local cost = pack_cost(tech)
	local formula = cost > 0 and proto.research_unit_count_formula
	if formula then
		for level = first, last do
			local units = formula_count(tech, proto, formula, level)
			local exponent = constant + units * cost * 0.00001 * params.linear_factor
			sum = sum + exponent
		end
	else
		local exponent = constant
		if cost > 0 then
			exponent = exponent + tech.research_unit_count * cost * 0.00001 * params.linear_factor
		end
		for level = first, last do sum = sum + exponent end
	end
	return sum
end

-- Highest finished level (prototype level - 1 when none).
local function finished_level(tech, proto)
	-- The ten-level cutoff is a filtering convention, not a change to
	-- completion: the last level of a long finite series still counts.
	if tech.researched and proto.max_level < 4294967295 then
		return proto.max_level
	end
	return math.max(tech.level, proto.level) - 1
end

-- Last level already counted (storage.counted may be missing in an old save before its migration).
local function counted_level(proto, name)
	-- prototype levels start at 0 for names like "logistics-0"
	local first = proto.level
	local counted = storage.counted and storage.counted[name]
	if counted == nil then
		return first - 1
	end
	return math.max(counted, first - 1)
end

-- Exponent of the finished, not yet counted levels; marks them counted.
local function take_new_levels(tech, proto)
	local name = tech.name
	local first = counted_level(proto, name) + 1
	local last = finished_level(tech, proto)
	local sum = add_levels(0, tech, proto, first, last)
	if last >= first then
		storage.counted[name] = last
	end
	return sum
end

local function counted_prototype(tech)
	if not tech.valid or tech.force.name ~= RESEARCH_FORCE then return end
	local proto = tech.prototype
	if not ignored(proto, tech.name) then return proto end
end

local function enemy_forces()
	local list = {}
	for _, force in pairs(game.forces) do
		if force.ai_controllable or force.name == "enemy" then
			list[#list + 1] = force
		end
	end
	return list
end

-- evolution = 1 - (1 - evolution) * exp(-exponent) on the given surfaces (all when nil).
local function apply(exponent, surfaces)
	if exponent <= 0 then
		return
	end
	local factor = math.exp(-exponent)
	for _, force in pairs(enemy_forces()) do
		for _, surface in pairs(surfaces or game.surfaces) do
			force.set_evolution_factor(1 - (1 - force.get_evolution_factor(surface)) * factor, surface)
		end
	end
end

local function raise(exponent)
	storage.total = storage.total + exponent
	apply(exponent)
end

local function percent_text(value)
	return string.format("%.2f", value * 100)
end

-- Takes back the evolution counted for technologies that are ignored now (see the header).
local function refund()
	storage.ignore_revision = params.ignore_revision
	local force = game.forces[RESEARCH_FORCE]
	if not force or not storage.counted then
		return
	end
	local sum = 0
	local names = {}
	local technologies = force.technologies
	for name, last in pairs(storage.counted) do
		local tech = technologies[name]
		local proto = tech and tech.prototype
		if proto and ignored(proto, tech.name) then
			sum = add_levels(sum, tech, proto, proto.level, last)
			names[#names + 1] = name
		end
	end
	for _, name in ipairs(names) do
		storage.counted[name] = nil
	end
	if sum <= 0 then
		return
	end
	local enemy = game.forces["enemy"]
	local surface = game.surfaces[1]
	local before = enemy and surface and enemy.get_evolution_factor(surface)
	-- With a saturated factor the inverse has no information left. Avoid
	-- 0 * infinity for a large refund; any representable positive distance
	-- from 1 already reaches the lower clamp before exp(64).
	local factor = math.exp(math.min(sum, 64))
	for _, enemy_force in pairs(enemy_forces()) do
		for _, each in pairs(game.surfaces) do
			local current = enemy_force.get_evolution_factor(each)
			if current < 1 then
				enemy_force.set_evolution_factor(math.max(0, 1 - (1 - current) * factor), each)
			end
		end
	end
	storage.total = math.max(0, storage.total - sum)
	table.sort(names)
	log(string.format("research_evolution_factor: refund exponent %.6f for %d ignored technologies: %s",
		sum, #names, table.concat(names, ", ")))
	if before then
		game.print({ "research-evolution-factor-refund", percent_text(before),
			percent_text(enemy.get_evolution_factor(surface)), #names })
	end
end

-- Counts every finished level not counted yet (all technologies of the research force).
local function sweep()
	local force = game.forces[RESEARCH_FORCE]
	local sum = 0
	if force then
		for _, tech in pairs(force.technologies) do
			local proto = counted_prototype(tech)
			if proto then
				sum = sum + take_new_levels(tech, proto)
			end
		end
	end
	return sum
end

-- Old save: evolution from scratch, from the researched technologies only.
local function recalculate()
	storage.counted = {}
	storage.total = sweep()
	local evolution = 1 - math.exp(-storage.total)
	for _, force in pairs(enemy_forces()) do
		for _, surface in pairs(game.surfaces) do
			force.set_evolution_factor(evolution, surface)
		end
	end
	storage.schema = SCHEMA
	storage.ignore_revision = params.ignore_revision -- ignored technologies were not counted
	storage.infinite_research_units = nil -- record of version 1.1.5 and older
	log(string.format("research_evolution_factor: evolution recalculated from research: %.6f (exponent %.6f)",
		evolution, storage.total))
end

local function migrate_if_needed()
	if storage.schema ~= SCHEMA then
		recalculate()
		return true -- applied the full exponent to all present surfaces
	elseif storage.ignore_revision ~= params.ignore_revision then
		refund()
	end
	return false
end

local function on_first_tick()
	script.on_event(defines.events.on_tick, nil)
	migrate_if_needed()
end

script.on_init(function()
	storage.counted = {}
	storage.total = 0
	storage.schema = SCHEMA
	storage.ignore_revision = params.ignore_revision
	raise(sweep())
end)

script.on_load(function()
	-- An old save whose mods did not change gets no on_configuration_changed: migrate on the first tick.
	if storage.schema ~= SCHEMA or storage.ignore_revision ~= params.ignore_revision then
		script.on_event(defines.events.on_tick, on_first_tick)
	end
end)

script.on_configuration_changed(function()
	if storage.schema ~= SCHEMA then
		recalculate()
	else
		-- technologies ignored since the last load (settings, prototypes or this mod's lists)
		refund()
		-- technologies researched by migrations or added already researched
		raise(sweep())
	end
end)

script.on_event(defines.events.on_research_finished, function(event)
	migrate_if_needed()
	local tech = event.research
	local proto = counted_prototype(tech)
	if proto then
		raise(take_new_levels(tech, proto))
	end
end)

-- A merge may complete levels without an individual finished event. The
-- counted level makes a second notification for the same level harmless.
script.on_event(defines.events.on_forces_merged, function(event)
	if event.destination.name == RESEARCH_FORCE and not migrate_if_needed() then raise(sweep()) end
end)

-- A new surface starts with the evolution gained from research.
script.on_event(defines.events.on_surface_created, function(event)
	if migrate_if_needed() then return end
	local surface = game.surfaces[event.surface_index]
	if surface then
		apply(storage.total, { surface })
	end
end)

-- Paranoidal: estimate for other mods (paranoidal-tech-tree path panel). Returns the summed
-- exponent of the listed technologies' levels that would still raise evolution (finite
-- technologies: all remaining levels; infinite ones: the current level). Evolution after them is
-- 1 - (1 - current) * exp(-sum). Read-only.
remote.add_interface("research_evolution_factor", {
	path_increment = function(force_name, names)
		local force = game.forces[force_name]
		local sum = 0
		if not force or force.name ~= RESEARCH_FORCE or type(names) ~= "table" then
			return sum
		end
		local technologies = force.technologies
		for _, name in pairs(names) do
			local tech = technologies[name]
			local proto = tech and not tech.researched and tech.prototype
			if proto and not ignored(proto, tech.name) then
				local first = math.max(tech.level, counted_level(proto, tech.name) + 1)
				local last = infinite(proto) and tech.level or proto.max_level
				sum = add_levels(sum, tech, proto, first, last)
			end
		end
		return sum
	end,
})

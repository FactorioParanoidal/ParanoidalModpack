--[[ RSO Reforged (Resource Spawner Overhaul, Paranoidal fork) — control stage.

Resources and enemy bases are placed by the map generator from the noise expressions of
prototypes/noise.lua. This file reads the same expressions (LuaSurface.calculate_tile_properties)
to know the field sites and adds what the map generator cannot:

* when the chunk holding the centre of a field is generated: an old mine ruin
  (AbandonedRuins-paranoidal) by a rich far field, the sites of rich veins and guard bases for
  the achievement counters;
* geological survey forecasts (Ore Radar) with the grade of the field;
* new veins under depleted ore, charting of new fields, regeneration commands.
]]--

local util = require("util")
local C = require("config")
local loadResourceConfig = require("resourceconfigs.mainconfig")

local floor = math.floor
local ceil = math.ceil
local abs = math.abs
local cos = math.cos
local sin = math.sin
local sqrt = math.sqrt
local pi = math.pi
local max = math.max
local min = math.min
local distance = util.distance

local DEBUG = C.debug_enabled

local CHUNK_SIZE = 32
local NEGATIVE_MODIFICATOR = 9973
local REGION_TILE_SIZE = CHUNK_SIZE * settings.startup["rso-region-size"].value
local RUINS = "AbandonedRuins-paranoidal"
local ERASER = "Delete-Chunk-Tool-reforged"
local RUIN_HALF = {small = 4, medium = 8, large = 16}
local FORECAST_CELLS = 5 -- forecasts look this many cells around the radar
-- Sites are read in blocks of BLOCK x BLOCK cells: every calculate_tile_properties call compiles
-- a noise program (about 17 ms whatever is asked), the number of positions costs little.
local BLOCK = 12
local GUARD_RADIUS = C.enemy_radius_max + 8 -- around the centre of a guarded field

-- planets with RSO expressions: {prefix, region, resources = {index -> name}, enemies = {names}}
local MODEL = prototypes.mod_data["rso-reforged"].data
local PLANETS = MODEL.planets
local survey = require("survey")
local ledger = require("runtime.ledger")
local report = require("runtime.report")
local journal = require("runtime.journal")
local orders = require("runtime.orders")
local access = require("runtime.access")
local expedition = require("runtime.expedition")
local sections = require("runtime.sections")
local measure = require("runtime.measure")
local watch_panel = require("runtime.watch_panel")
local plans = require("runtime.plans")

local function debug(str)
	log(str)
end

local function setting(name)
	return settings.global[name].value
end

--[[ HELPERS ]]--

local function normalize(n) -- keep numbers at 32 bits
	return floor(n) % 0xffffffff
end

local function rng_for_reg_pos(surfaceIndex, pos)
	local x = pos.x
	local y = pos.y
	local rng = game.create_random_generator()

	if x == 0 then x = 0.5 end
	if y == 0 then y = 0.5 end
	if x < 0 then x = abs(x) + NEGATIVE_MODIFICATOR end
	if y < 0 then y = abs(y) + NEGATIVE_MODIFICATOR end

	rng.re_seed(normalize(x * 65536))
	local valX = rng(65536)
	rng.re_seed(normalize(y * 32768))
	local valY = rng(32768)

	rng.re_seed(normalize(valX * valY * storage.surfaces[surfaceIndex].seed))
	return rng
end

-- Flat key of an integer position (|x|, |y| < 2^21).
local function tile_key(x, y)
	return (x + 2097152) * 4194304 + (y + 2097152)
end

local function chunk_key(x, y)
	return tile_key(floor(x / CHUNK_SIZE), floor(y / CHUNK_SIZE))
end

local function isInStartingArea(surfaceIndex, tileX, tileY)
	local surfaceData = storage.surfaces[surfaceIndex]
	if surfaceData and surfaceData.startingAreas then
		local size = surfaceData.starting_area_size
		for _, data in pairs(surfaceData.startingAreas) do
			local adjustedX = (tileX - data.x) / REGION_TILE_SIZE
			local adjustedY = (tileY - data.y) / REGION_TILE_SIZE
			if (adjustedX * adjustedX + adjustedY * adjustedY) <= size * size then
				return true
			end
		end
	end
	return false
end

-- distance in regions from the nearest starting area
local function distanceFromStartingAreas(surfaceData, regionX, regionY)
	local minDistance = nil
	local region = {x = regionX, y = regionY}
	for _, data in pairs(surfaceData.startingAreas) do
		local dist = distance({x = data.x / REGION_TILE_SIZE, y = data.y / REGION_TILE_SIZE}, region)
		minDistance = minDistance and min(minDistance, dist) or dist
	end
	return minDistance or distance({x = 0, y = 0}, region)
end

-- counters of the Reforged mechanics (remote "stats")
local function count(name)
	storage.stats = storage.stats or {}
	storage.stats[name] = (storage.stats[name] or 0) + 1
end

local CONFIG_ENV = {
	has = function(name)
		local prototype = prototypes.entity[name]
		return prototype ~= nil and prototype.autoplace_specification ~= nil
	end,
	mods = script.active_mods,
	setting = function(name) return settings.startup[name].value end,
}

local function isIgnoredSurface(surface)
	return storage.ignoreSurfaceNames and storage.ignoreSurfaceNames[surface.name]
end

local function planet_info(surface)
	local planet = surface.planet
	return planet and not isIgnoredSurface(surface) and PLANETS[planet.name] or nil
end

local function player_info(surface)
	if not (surface and surface.valid and planet_info(surface) and access.allowed(surface)) then return end
	return planet_info(surface)
end

-- size of a cell of the field grid on the surface (the "RSO fields" frequency of its map settings)
local function cell_size(surface, info)
	local surfaceData = storage.surfaces[surface.index]
	if not surfaceData.cell then
		local name = info.prefix .. "G"
		surfaceData.cell = surface.calculate_tile_properties({name}, {{0, 0}})[name][1]
	end
	return surfaceData.cell
end

--[[ FIELD SITES ]]--

-- Sites of the noise generator, cached per cell: storage.cells[surface index][cell key] =
-- {x, y, name, liquid, radius, estimate, grade, vein, core, guard, partner};
-- storage.blocks[surface index][block key] = true once a block is read. The values are those of
-- the expressions, the same on every peer.
local SITE_PROPERTIES = {"kind", "valid", "liq", "rad", "estimate", "grade", "veinon", "coretiles", "multi", "partner",
	"e_guard", "form", "ci", "cj"}

local function query_cells(surface, info, G, cells, first_i, first_j)
	local p = info.prefix
	-- Keep ci outermost and cj innermost. The zero-based offset identifies
	-- the requested cell even when its centre belongs to a different owner.
	local positions = {}
	for ci = first_i, first_i + BLOCK - 1 do
		local x = (ci + 0.5) * G
		for cj = first_j, first_j + BLOCK - 1 do
			positions[#positions + 1] = {x, (cj + 0.5) * G}
		end
	end
	local fields = {p .. "cell_on", p .. "cell_x", p .. "cell_y"}
	local r = surface.calculate_tile_properties(fields, positions)
	local active, xs, ys = r[fields[1]], r[fields[2]], r[fields[3]]
	local on, centres = {}, {}
	for i = 1, #positions do
		if active[i] > 0 then
			on[#on + 1] = i - 1
			centres[#centres + 1] = {xs[i], ys[i]}
		end
	end
	if #on == 0 then return end
	local props = {}
	for i, name in ipairs(SITE_PROPERTIES) do props[i] = p .. name end
	local result = surface.calculate_tile_properties(props, centres)
	local d = {}
	for i, name in ipairs(SITE_PROPERTIES) do d[name] = result[props[i]] end
	local function v(name, i)
		local values = d[name]
		return values and values[i] or 0
	end
	for i, offset in ipairs(on) do
		local name = info.resources[floor(v("kind", i) + 0.5)]
		if v("valid", i) > 0 and name then
			local ore = v("liq", i) == 0
			local ci = d.ci and d.ci[i]
			local cj = d.cj and d.cj[i]
			cells[tile_key(first_i + floor(offset / BLOCK), first_j + offset % BLOCK)] = {
				-- A missing owner property must not turn into a claim on 0:0.
				owner = ci and cj and (floor(ci + 0.5) .. ":" .. floor(cj + 0.5)) or nil,
				x = centres[i][1], y = centres[i][2], name = name, liquid = not ore, radius = v("rad", i),
				estimate = v("estimate", i), grade = v("grade", i), vein = ore and v("veinon", i) > 0,
				core = ore and v("coretiles", i) >= C.infinite_core_tiles, guard = v("e_guard", i) > 0,
				partner = v("multi", i) > 0 and info.resources[floor(v("partner", i) + 0.5)] or nil,
				form = info.forms and info.forms[floor(v("form", i) + 0.5)] or nil,
			}
		end
	end
end

local function block_of(c)
	return floor((c + BLOCK / 2) / BLOCK)
end

-- Both consumers only iterate this result. Do not allocate a list for an empty chunk.
local NO_SITES = {}
local function sites_in(surface, info, G, ci1, cj1, ci2, cj2)
	if not storage.cells then storage.cells = {} end
	if not storage.blocks then storage.blocks = {} end
	local index = surface.index
	local cells, blocks = storage.cells[index], storage.blocks[index]
	if not cells then cells = {}; storage.cells[index] = cells end
	if not blocks then blocks = {}; storage.blocks[index] = blocks end
	for bi = block_of(ci1), block_of(ci2) do
		for bj = block_of(cj1), block_of(cj2) do
			local key = tile_key(bi, bj)
			if not blocks[key] then
				blocks[key] = true
				query_cells(surface, info, G, cells, bi * BLOCK - BLOCK / 2, bj * BLOCK - BLOCK / 2)
			end
		end
	end
	local out
	for ci = ci1, ci2 do
		for cj = cj1, cj2 do
			local site = cells[tile_key(ci, cj)]
			if site then
				out = out or {}
				out[#out + 1] = site
			end
		end
	end
	return out or NO_SITES
end

-- Sites of rich veins and guard bases, for the per-force counters read by achievements (remote
-- "force_stats"): storage.sites[surface index][chunk key] = list of {kind, x, y, found = {force index}}
local function add_site(surface, kind, x, y, resource, partner, owner)
	storage.sites = storage.sites or {}
	local sites = storage.sites[surface.index] or {}
	storage.sites[surface.index] = sites
	local key = chunk_key(x, y)
	sites[key] = sites[key] or {}
	table.insert(sites[key], {kind = kind, x = x, y = y, resource = resource, partner = partner, owner = owner, found = {}})
end

local function credit(force, stat)
	storage.forceStats = storage.forceStats or {}
	local stats = storage.forceStats[force.index] or {}
	storage.forceStats[force.index] = stats
	stats[stat] = (stats[stat] or 0) + 1
end

-- the chunk holding the centre of a field is generated: counters of a rich vein and of a guard
-- base, a mine ruin by a rich far field. A regeneration (command) adds nothing again.
local function field_extras(surface, surfaceData, site)
	if storage.regenerating then return end
	if site.vein then
		count("veins")
		add_site(surface, "vein", site.x, site.y, site.name, site.partner)
	end
	if site.guard then
		count("guards")
		add_site(surface, "guard", site.x, site.y, nil, nil, site.owner)
	end
	if not (site.vein or site.core) then return end

	local mineChance = setting("rso-mine-ruin-chance")
	local iface = remote.interfaces[RUINS]
	local dist = distanceFromStartingAreas(surfaceData, site.x / REGION_TILE_SIZE, site.y / REGION_TILE_SIZE)
	if mineChance <= 0 or not (iface and iface.spawn_mine) or dist < C.mine_min_distance then return end
	local rng = rng_for_reg_pos(surface.index, {x = site.x, y = site.y})
	if rng() >= mineChance then return end
	local size = site.core and "large" or (rng() < 0.5 and "medium" or "small")
	local half = RUIN_HALF[size]
	local gap = site.radius * 1.4 + half + 3
	local angle = rng() * 2 * pi
	local x, y = floor(site.x + cos(angle) * gap), floor(site.y + sin(angle) * gap)
	-- only on generated ground
	for _, corner in ipairs({{x - half, y - half}, {x + half, y - half}, {x - half, y + half}, {x + half, y + half}}) do
		if not surface.is_chunk_generated({floor(corner[1] / CHUNK_SIZE), floor(corner[2] / CHUNK_SIZE)}) then
			return
		end
	end
	if DEBUG then debug("Mine ruin " .. size .. " by the field at " .. site.x .. "," .. site.y) end
	if expedition.spawn(surface, site, x, y, size, half, iface) then count("mines") end
end

local function generate_chunk(surface, c_x, c_y)
	local surfaceData = storage.surfaces[surface.index]
	local info = surfaceData and planet_info(surface)
	if not info then return end
	-- a chunk deleted with Delete-Chunk-Tool-reforged and generated again: its fields were counted
	-- already and get no new mine ruin
	local eraser = remote.interfaces[ERASER]
	local regenerated = eraser and eraser.is_regenerated and remote.call(ERASER, "is_regenerated",
		surface.index, {x = floor(c_x / CHUNK_SIZE), y = floor(c_y / CHUNK_SIZE)})
	if not surface.valid or storage.surfaces[surface.index] ~= surfaceData then return end
	if not regenerated then
		local G = cell_size(surface, info)
		for _, site in ipairs(sites_in(surface, info, G, floor(c_x / G), floor(c_y / G),
			floor((c_x + CHUNK_SIZE - 1) / G), floor((c_y + CHUNK_SIZE - 1) / G))) do
			if site.x >= c_x and site.y >= c_y and site.x < c_x + CHUNK_SIZE and site.y < c_y + CHUNK_SIZE then
				field_extras(surface, surfaceData, site)
				if not surface.valid or storage.surfaces[surface.index] ~= surfaceData then return end
			end
		end
	end

	if setting("rso-reveal-spawned-resources") then
		local area = {{c_x, c_y}, {c_x + CHUNK_SIZE, c_y + CHUNK_SIZE}}
		if surface.count_entities_filtered{area = area, type = "resource", limit = 1} > 0 then
			for _, force in pairs(game.forces) do
				force.chart(surface, area)
				if not surface.valid or storage.surfaces[surface.index] ~= surfaceData then return end
			end
		end
	end
end

--[[ REGENERATION ]]--

-- resource prototypes placed by RSO on the surface (with their infinite variants)
local function resource_names(info)
	local names = {}
	for _, name in ipairs(info.resources) do
		names[#names + 1] = name
		local core = survey.core(info, name)
		if core then names[#names + 1] = core end
	end
	return names
end

-- clears RSO resources and enemy bases (not with noEnemies) outside the starting areas; the map
-- generator places them again unless clearOnly
local function regenerateSurface(surface, clearOnly, noEnemies)
	local surfaceData = storage.surfaces[surface.index]
	local info = surfaceData and planet_info(surface)
	if not info then return end
	local resources = resource_names(info)
	local enemies = noEnemies and {} or info.enemies
	local names = {}
	for _, name in ipairs(resources) do names[#names + 1] = name end
	for _, name in ipairs(enemies) do names[#names + 1] = name end
	if #names == 0 then return end
	sections.invalidate(surface.index)
	measure.invalidate(surface.index, "command")
	ledger.invalidate(surface.index, "command")
	local claims = survey.command_claims(surface, info, clearOnly)
	local G = claims and cell_size(surface, info)
	local function watched_chunk(x, y)
		if not claims then return false end
		-- A tile has just the four possible owner cells from i0,j0 in prototypes/noise.lua.
		for i = floor(x / G - 0.5), floor((x + CHUNK_SIZE) / G - 0.5) + 1 do
			for j = floor(y / G - 0.5), floor((y + CHUNK_SIZE) / G - 0.5) + 1 do
				if claims[i .. ":" .. j] then return true end
			end
		end
	end
	local function resources_in(area, x, y, remove)
		local watched = watched_chunk(x, y)
		if not watched and not remove then return end
		local positions, changes = {}, {}
		for _, entity in pairs(surface.find_entities_filtered{area = area, name = resources}) do
			local p = entity.position
			if p.x >= x and p.x < x + CHUNK_SIZE and p.y >= y and p.y < y + CHUNK_SIZE then
				local name, positive = entity.name, entity.amount > 0
				local removed = remove and not isInStartingArea(surface.index, p.x, p.y) and entity.destroy()
				if watched and positive then
					positions[#positions + 1] = p; changes[#changes + 1] = {name = name, removed = removed}
				end
			end
		end
		if watched then survey.command_observations(claims, surface, info, {x / CHUNK_SIZE, y / CHUNK_SIZE}, positions, changes) end
	end
	-- Native regeneration is chunk-wide. Never regenerate a chunk intersecting a
	-- protected disk: even absent entities inside it could be placed again.
	local function touches_start(x, y)
		local radius = REGION_TILE_SIZE * surfaceData.starting_area_size
		for _, start in pairs(surfaceData.startingAreas) do
			local dx = max(0, x - start.x, start.x - x - CHUNK_SIZE)
			local dy = max(0, y - start.y, start.y - y - CHUNK_SIZE)
			if dx * dx + dy * dy <= radius * radius then return true end
		end
		return false
	end
	local chunks = {}
	for chunk in surface.get_chunks() do
		local x, y = chunk.x * CHUNK_SIZE, chunk.y * CHUNK_SIZE
		if clearOnly or not touches_start(x, y) then
			if not clearOnly then chunks[#chunks + 1] = {chunk.x, chunk.y} end
			local area = {{x, y}, {x + CHUNK_SIZE, y + CHUNK_SIZE}}
			if #resources > 0 then
				resources_in(area, x, y, true)
			end
			-- RSO autoplaces bases, not mobile units. A unit's force does not identify its owner.
			if #enemies > 0 then
				for _, entity in pairs(surface.find_entities_filtered{area = area, name = enemies, force = "enemy"}) do
					local p = entity.position
					if p.x >= x and p.x < x + CHUNK_SIZE and p.y >= y and p.y < y + CHUNK_SIZE
						and not isInStartingArea(surface.index, p.x, p.y) then entity.destroy() end
				end
			end
		end
	end
	if not clearOnly and #chunks > 0 then
		surface.regenerate_entity(names, chunks)
		storage.regenerating = true
		for _, chunk in ipairs(chunks) do
			local x, y = chunk[1] * CHUNK_SIZE, chunk[2] * CHUNK_SIZE
			if claims and #resources > 0 then resources_in({{x,y},{x+CHUNK_SIZE,y+CHUNK_SIZE}}, x, y, false) end
			generate_chunk(surface, x, y)
		end
		storage.regenerating = nil
	end
	survey.finish_command(claims, clearOnly)
	log(clearOnly and "RSO: clear done on " .. surface.name or "RSO: regeneration done on " .. surface.name)
end

local function regenerate_everything(clearOnly, noEnemies)
	for index in pairs(storage.surfaces) do
		local surface = game.surfaces[index]
		if surface then
			regenerateSurface(surface, clearOnly, noEnemies)
		end
	end
end

--[[ DIAGNOSTICS ]]--

local function IsIgnoreResource(prototype)
	local name = prototype.name
	if string.find(name, "underground-", 1, true) or string.find(name, "infinite-", 1, true) then
		return true
	end
	local autoplace = prototype.autoplace_specification
	return autoplace == nil or autoplace.tile_restriction ~= nil
end

-- tells the player about resources with autoplace that RSO has no config for (they are not spawned)
local function checkForUnusedResources(player)
	if script.active_mods["space-age"] then return end
	local info = planet_info(player.surface)
	if not info then return end
	local used = {}
	for _, name in ipairs(info.resources) do used[name] = true end
	for name, prototype in pairs(prototypes.get_entity_filtered{{filter = "type", type = "resource"}}) do
		if not used[name] and not MODEL.ignored[name] and not IsIgnoreResource(prototype) then
			player.print("Ресурс " .. name .. " не настроен в RSO. Он не будет сгенерирован!")
		end
	end
end

--[[ LIFECYCLE ]]--

-- surface data: map seed, starting areas, resource configs (new veins), cached cell size
local function updateSurfaceConfig(surface)
	local old = storage.surfaces[surface.index] or {}
	local map_gen = surface.map_gen_settings
	local startingAreas = old.startingAreas
	if not startingAreas then
		startingAreas = {}
		for _, startingPoint in pairs(map_gen.starting_points or {}) do
			table.insert(startingAreas, {x = startingPoint.x, y = startingPoint.y})
		end
	end
	local planet = surface.planet
	local config = planet and loadResourceConfig(CONFIG_ENV)[planet.name] or {}
	local stamp = access.model(planet_info(surface), map_gen, config)
	if old.model and old.model ~= stamp then
		sections.invalidate(surface.index)
		measure.invalidate(surface.index, "model")
		ledger.invalidate(surface.index, "model")
	end
	storage.surfaces[surface.index] = {
		seed = map_gen.seed,
		startingAreas = startingAreas,
		starting_area_size = C.starting_area_size * (map_gen.starting_area or 1),
		config = config, model = stamp,
	}
end

local function updateConfig()
	storage.surfaces = storage.surfaces or {}
	for _, surface in pairs(game.surfaces) do
		updateSurfaceConfig(surface)
	end
	for index in pairs(storage.surfaces) do
		if not game.get_surface(index) then storage.surfaces[index] = nil end
	end
	-- data of older versions (scripted resources and enemy bases)
	storage.regions, storage.useBobEntity, storage.mapSeedOverride, storage.disableStartingArea = nil, nil, nil, nil
	storage.skipEnemies = nil
	-- the cell grid follows startup settings (region size, resource chance): sites are read again
	storage.cells, storage.blocks = nil, nil
	log("RSO: Updated resource configurations")
end

local function localGenerateChunk(event)
	generate_chunk(event.surface, event.area.left_top.x, event.area.left_top.y)
end

local function registerChunkHandler()
	measure.on_load()
	expedition.subscribe()
	if not storage.disableEventHandler then
		script.on_event(defines.events.on_chunk_generated, localGenerateChunk)
	end
end

script.on_init(function()
	updateConfig()
	registerChunkHandler()
end)

script.on_load(registerChunkHandler)

script.on_event(defines.events.on_player_created, function(event)
	local player = game.get_player(event.player_index)
	if not storage.surfaces[player.surface.index] then
		updateSurfaceConfig(player.surface)
	end
	checkForUnusedResources(player)
end)

script.on_event(defines.events.on_surface_created, function(event)
	updateSurfaceConfig(game.surfaces[event.surface_index])
end)

--[[ GEOLOGICAL SURVEY ]]--

-- storage.forecasts[surface index][chunk key][force index] = map label (LuaRenderObject); the chunk
-- key is tile_key of the chunk's top left tile

local function forecast_marks(surface_index)
	storage.forecasts = storage.forecasts or {}
	local marks = storage.forecasts[surface_index]
	if not marks then
		marks = {}
		storage.forecasts[surface_index] = marks
	end
	return marks
end

local function clear_forecasts(surface_index)
	expedition.clear(surface_index)
	measure.clear(surface_index)
	journal.clear_surface(surface_index)
	survey.clear(surface_index)
	local marks = storage.forecasts and storage.forecasts[surface_index]
	if not marks then return end
	for _, forces in pairs(marks) do
		for _, label in pairs(forces) do
			if label.valid then label.destroy() end
		end
	end
	storage.forecasts[surface_index] = nil
end

local function retire_forces(retired)
	for index in pairs(storage.forceStats or {}) do
		if retired(index) then storage.forceStats[index] = nil end
	end
	for _, chunks in pairs(storage.sites or {}) do
		for _, sites in pairs(chunks) do
			for _, site in ipairs(sites) do
				for index in pairs(site.found or {}) do
					if retired(index) then site.found[index] = nil end
				end
			end
		end
	end
	for surface_index, marks in pairs(storage.forecasts or {}) do
		for key, forces in pairs(marks) do
			for index, label in pairs(forces) do
				if retired(index) or not label.valid then
					if label.valid then label.destroy() end
					forces[index] = nil
				end
			end
			if next(forces) == nil then marks[key] = nil end
		end
		if next(marks) == nil then storage.forecasts[surface_index] = nil end
	end
	journal.retire(retired)
	measure.clear(nil, retired)
	survey.forget_forces(retired)
end

local function forget_force(index)
	retire_forces(function(owner) return owner == index end)
end

script.on_configuration_changed(function()
	expedition.subscribe()
	updateConfig()
	measure.reconcile(true)
	-- One existence lookup per force key across the synchronous cleanup of old records.
	local forces, missing = game.forces, {}
	retire_forces(function(index)
		local gone = missing[index]
		if gone == nil then
			gone = not forces[index]
			missing[index] = gone
		end
		return gone
	end)
end)

-- sites_in is ordered by ci, then cj. A strict comparison retains both the
-- legacy tie break and the first matching owner within each requested group.
local function forecast(surface_index, force_index, position, surveyed, order)
	local surface = game.get_surface(surface_index)
	local force = game.forces[force_index]
	local info = player_info(surface)
	if not (info and storage.surfaces[surface.index] and force and force.valid and type(position) == "table"
		and type(position.x) == "number" and type(position.y) == "number"
		and abs(position.x) <= 1000000 and abs(position.y) <= 1000000) then
		return nil
	end
	-- The remote API may have been called with names rather than indices.
	surface_index, force_index = surface.index, force.index
	local marks = forecast_marks(surface_index)
	local G = cell_size(surface, info)
	if not (G and G > 0 and G < math.huge) then return nil end
	local map = surface.map_gen_settings
	local limit_x = map.width and map.width > 0 and map.width / 2 or 1000000
	local limit_y = map.height and map.height > 0 and map.height / 2 or 1000000
	local ci, cj = floor(position.x / G), floor(position.y / G)
	local best, bestD, bestKey, bestRank
	for _, site in ipairs(sites_in(surface, info, G, ci - FORECAST_CELLS, cj - FORECAST_CELLS, ci + FORECAST_CELLS, cj + FORECAST_CELLS)) do
		local cx, cy = floor(site.x / CHUNK_SIZE), floor(site.y / CHUNK_SIZE)
		local key = tile_key(cx * CHUNK_SIZE, cy * CHUNK_SIZE)
		local d = (site.x - position.x)^2 + (site.y - position.y)^2
		local forces = marks[key]
		local label = forces and forces[force_index]
		if label and not label.valid then
			forces[force_index] = nil
			if next(forces) == nil then marks[key] = nil end
			label = nil
		end
		local rank = order and orders.rank(order, position, site) or 0
		if site.x >= -limit_x and site.x < limit_x and site.y >= -limit_y and site.y < limit_y
			and (not bestD or rank < bestRank or (rank == bestRank and d < bestD))
			and not label and not force.is_chunk_charted(surface, {cx, cy}) then
			best, bestD, bestKey, bestRank = site, d, key, rank
		end
	end
	if not best then return nil end

	local x, y = floor(best.x), floor(best.y)
	local icon = "[img=entity/" .. best.name .. "]" .. (best.partner and "[img=entity/" .. best.partner .. "]" or "")
	local _, colour = report.grade(best)
	local text = report.description(best)
	local label = rendering.draw_text{
		text = {"", icon, " ", text},
		surface = surface, target = {x, y}, color = colour, forces = {force},
		render_mode = "chart", scale = 1.5, scale_with_zoom = true, use_rich_text = true,
		alignment = "center", vertical_alignment = "middle",
	}
	marks[bestKey] = marks[bestKey] or {}
	marks[bestKey][force_index] = label
	local id = surveyed and survey.remember(surface, force_index, best, bestKey, info, position)
	if not id then ledger.issue(surface_index, force_index, nil, best, position, "legacy") end
	count("forecasts")
	local outcome = orders.outcome(order, bestRank)
	local message = {"", {"rso-message.forecast", icon, report.gps(surface, best), text}, " · ", report.needs(best)}
	if order then message[#message + 1] = {"", " · ", {"rso-log.result-" .. outcome}} end
	force.print(message)
	return {x = x, y = y}, outcome
end

orders.setup(player_info, forecast)
journal.panel("section", sections)
journal.panel("readings", watch_panel)
journal.panel("branch", plans)
journal.forget_player = measure.forget_player
measure.setup(player_info)
expedition.setup(player_info, journal)
journal.setup(player_info)

-- a forecast disappears when its chunk is charted by the force: the field is on the map then;
-- a rich vein in the chunk counts as found by the force
script.on_event(defines.events.on_chunk_charted, function(event)
	local force = event.force
	local marks = storage.forecasts and storage.forecasts[event.surface_index]
	if marks then
		local key = tile_key(event.position.x * CHUNK_SIZE, event.position.y * CHUNK_SIZE)
		local forces = marks[key]
		local label = forces and forces[force.index]
		if label then
			if label.valid then label.destroy() end
			forces[force.index] = nil
			if next(forces) == nil then marks[key] = nil end
		end
	end
	local surface = game.get_surface(event.surface_index)
	if surface then survey.chart(event, surface, planet_info(surface)) end
	-- A survey callback can retire the force or surface synchronously.
	if not (force.valid and surface and surface.valid) then return end
	local sites = storage.sites and storage.sites[event.surface_index]
	local list = sites and sites[tile_key(event.position.x, event.position.y)]
	if list then
		for _, site in ipairs(list) do
			if site.kind == "vein" and not site.cleared and not site.found[force.index] then
				site.found[force.index] = true
				credit(force, "veins")
			end
		end
	end
end)

-- the last nest of a guard base killed by a force clears the site for it
script.on_event(defines.events.on_entity_died, function(event)
	local entity = event.entity
	local sites = storage.sites and storage.sites[entity.surface.index]
	if not sites then return end
	local p = entity.position
	local cx, cy = floor(p.x / CHUNK_SIZE), floor(p.y / CHUNK_SIZE)
	local reach = ceil(GUARD_RADIUS / CHUNK_SIZE)
	for dx = -reach, reach do
		for dy = -reach, reach do
			local key = tile_key(cx + dx, cy + dy)
			local list = sites[key]
			if list then
				for i = #list, 1, -1 do
					local site = list[i]
					if site.kind == "guard" and (site.x - p.x)^2 + (site.y - p.y)^2 <= GUARD_RADIUS^2
						and entity.surface.count_entities_filtered{position = {site.x, site.y}, radius = GUARD_RADIUS,
							type = "unit-spawner", force = entity.force, limit = 2} <= 1 then
						table.remove(list, i)
						local force = event.force
						if force and force.valid and #force.players > 0 then
							credit(force, "guards")
							expedition.cleared(entity.surface.index, force.index, site)
						end
					end
				end
				if #list == 0 then sites[key] = nil end
			end
		end
	end
end, {{filter = "type", type = "unit-spawner"}})

--[[ NEW VEINS UNDER DEPLETED FIELDS ]]--

-- a small field of name around pos on free ground; returns the placed box or nil
local function spawn_vein(surface, name, pos, size, richness, min_amount, rng)
	local radius = size / 2
	local reach = ceil(radius)
	local density = richness * 7.5 * size ^ 0.6 * 3 / (pi * radius * radius)
	local spots = {}
	local total = 0
	for dx = -reach, reach do
		for dy = -reach, reach do
			local d = sqrt(dx * dx + dy * dy) / radius
			if d <= 0.8 + 0.4 * rng() then
				total = total + 1
				local position = {pos.x + dx, pos.y + dy}
				if surface.can_place_entity{name = name, position = position} then
					spots[#spots + 1] = {position, max(0, 1 - d)}
				end
			end
		end
	end
	if #spots == 0 or #spots < 0.1 * total then return nil end
	local box = {1e9, 1e9, -1e9, -1e9}
	local neutral, owner = game.forces.neutral, storage.surfaces[surface.index]
	for _, spot in ipairs(spots) do
		local position = spot[1]
		local created = surface.create_entity{name = name, position = position, force = neutral,
			amount = floor(min_amount + density * spot[2]), raise_built = true}
		if not surface.valid or storage.surfaces[surface.index] ~= owner then return nil end
		if created and created.valid and created.surface == surface then
			local p = created.position
			box[1], box[2] = min(box[1], p.x), min(box[2], p.y)
			box[3], box[4] = max(box[3], p.x), max(box[4], p.y)
		end
	end
	if box[1] > box[3] then return nil end
	surface.destroy_decoratives{area = {{box[1] - 2, box[2] - 2}, {box[3] + 3, box[4] + 3}}}
	return box
end

script.on_event(defines.events.on_resource_depleted, function(event)
	local chance = setting("rso-depletion-vein-chance")
	local entity = event.entity
	if chance <= 0 or not (entity and entity.valid) then return end
	local surface = entity.surface
	local surfaceData = storage.surfaces[surface.index]
	local info = surfaceData and planet_info(surface)
	local name = entity.name
	if not (info and info.managed[name]) then return end
	local cfg = surfaceData.config and surfaceData.config[name]
	if not (cfg and cfg.type == "resource-ore") then return end

	if setting("rso-depletion-mode") == "trace" then
		measure.trace(surface, info, name, entity.position)
		return
	end
	storage.depletionRng = storage.depletionRng or game.create_random_generator(surfaceData.seed % 4294967296)
	local rng = storage.depletionRng
	if rng() >= chance then return end

	local p = entity.position
	local angle = rng() * pi * 2
	local d = C.depletion_vein_distance[1] + rng() * (C.depletion_vein_distance[2] - C.depletion_vein_distance[1])
	local pos = {x = floor(p.x + cos(angle) * d) + 0.5, y = floor(p.y + sin(angle) * d) + 0.5}
	local dist = distanceFromStartingAreas(surfaceData, pos.x / REGION_TILE_SIZE, pos.y / REGION_TILE_SIZE)
	local richness = cfg.richness * settings.startup["rso-global-richness-mult"].value
		* max(dist, 0.1) ^ settings.startup["rso-distance-exponent"].value * C.depletion_vein_richness
	local size = rng(C.depletion_vein_size[1], C.depletion_vein_size[2])
	local box = spawn_vein(surface, name, pos, size, richness, cfg.min_amount or C.min_amount, rng)
	if not box then return end

	measure.new_vein(surface.index, box)
	count("depletion_veins")
	local chunk = {floor(pos.x / CHUNK_SIZE), floor(pos.y / CHUNK_SIZE)}
	local gps = string.format("[gps=%d,%d,%s]", floor(pos.x), floor(pos.y), surface.name)
	for _, force in pairs(game.forces) do
		if #force.players > 0 and force.is_chunk_charted(surface, chunk) then
			force.chart(surface, {{box[1] - 0.5, box[2] - 0.5}, {box[3] + 0.5, box[4] + 0.5}})
			if not surface.valid or storage.surfaces[surface.index] ~= surfaceData then return end
			if force.valid then force.print({"rso-message.new-vein", "[img=entity/" .. name .. "]", gps}) end
		end
	end
end)

script.on_event(defines.events.on_chunk_deleted, function(event)
	local keys = {}
	for _, pos in ipairs(event.positions) do
		keys[pos.x .. ":" .. pos.y] = true
		expedition.deleted(event.surface_index, pos)
	end
	sections.invalidate(event.surface_index, keys)
	measure.deleted(event.surface_index, keys)
end)

script.on_event(defines.events.on_surface_deleted, function(event)
	expedition.clear(event.surface_index)
	measure.clear(event.surface_index)
	journal.clear_surface(event.surface_index)
	survey.clear(event.surface_index)
	storage.surfaces[event.surface_index] = nil
	if storage.forecasts then storage.forecasts[event.surface_index] = nil end
	if storage.sites then storage.sites[event.surface_index] = nil end
	if storage.cells then storage.cells[event.surface_index] = nil end
	if storage.blocks then storage.blocks[event.surface_index] = nil end
end)

script.on_event(defines.events.on_surface_cleared, function(event)
	clear_forecasts(event.surface_index)
	storage.surfaces[event.surface_index] = nil
	local surface = game.get_surface(event.surface_index)
	if surface then updateSurfaceConfig(surface) end
	if storage.sites then storage.sites[event.surface_index] = nil end
	if storage.cells then storage.cells[event.surface_index] = nil end
	if storage.blocks then storage.blocks[event.surface_index] = nil end
end)

script.on_event(defines.events.on_forces_merged, function(event)
	-- Keep the destination's own credits/claims; source-only history isn't inherited.
	-- If another callback already created a force at this index, its creation cleaned the old rows.
	if not game.forces[event.source_index] then forget_force(event.source_index) end
end)

script.on_event(defines.events.on_force_created, function(event)
	forget_force(event.force.index)
end)

--[[ COMMANDS ]]--

-- the commands rewrite the whole map: admins (or the server console) only
local function allowed(command)
	local player = command.player_index and game.get_player(command.player_index)
	if player and not player.admin then
		player.print("RSO: использовать /" .. command.name .. " могут только администраторы.")
		return false
	end
	return true
end

local function skipEnemiesParameter(parameters)
	return parameters ~= nil and parameters.parameter == "noenemies"
end

local function regenerateCommand(parameters)
	if parameters and not allowed(parameters) then return end
	regenerate_everything(false, skipEnemiesParameter(parameters))
end

local function clearCommand(parameters)
	if parameters and not allowed(parameters) then return end
	regenerate_everything(true, skipEnemiesParameter(parameters))
end

local function regenerateSurfaceCommand(parameters)
	if not allowed(parameters) then return end
	local player = parameters.player_index and game.get_player(parameters.player_index)
	if not player then
		log("RSO: surface regenerate command used without player")
		return
	end
	if not planet_info(player.surface) then
		player.print("RSO не генерирует ресурсы на поверхности " .. player.surface.name)
		return
	end
	regenerateSurface(player.surface, false, skipEnemiesParameter(parameters))
	player.print("Поверхность " .. player.surface.name .. " перегенерирована")
end

commands.add_command("rso-regenerate", "", regenerateCommand)
commands.add_command("rso-clear", "", clearCommand)
commands.add_command("rso-regenerate-surface", "", regenerateSurfaceCommand)

--[[ REMOTE INTERFACE ]]--

remote.add_interface("RSO", {
	-- remote.call("RSO", "regenerate")
	regenerate = function()
		regenerateCommand(nil)
	end,

	clear = function()
		clearCommand(nil)
	end,

	-- remote.call("RSO", "ignoreSurface", "name-of-surface"): no forecasts and field extras there
	-- (resources and bases follow the map generator settings of the surface)
	ignoreSurface = function(surfaceName)
		if type(surfaceName) ~= "string" then
			log("RSO ignoreSurface interface: surfaceName should be a string")
			return
		end
		storage.ignoreSurfaceNames = storage.ignoreSurfaceNames or {}
		storage.ignoreSurfaceNames[surfaceName] = true
		local surface = game.get_surface(surfaceName)
		if surface then clear_forecasts(surface.index) end
	end,

	regenConfig = function()
		for index in pairs(storage.surfaces) do
			local surface = game.surfaces[index]
			if surface then
				updateSurfaceConfig(surface)
				if storage.cells then storage.cells[index] = nil end
				if storage.blocks then storage.blocks[index] = nil end
			end
		end
	end,

	disableChunkHandler = function()
		if not storage.disableEventHandler then
			script.on_event(defines.events.on_chunk_generated, nil)
		end
		storage.disableEventHandler = true
	end,

	generateChunk = function(event)
		localGenerateChunk(event)
	end,

	-- forgets the cached sites of the surface (they are read again)
	resetGeneration = function(surface)
		if surface == nil then
			return
		end
		updateSurfaceConfig(surface)
		if storage.cells then storage.cells[surface.index] = nil end
		if storage.blocks then storage.blocks[surface.index] = nil end
	end,

	isInStartingArea = function(surfaceIndex, tileX, tileY)
		return isInStartingArea(surfaceIndex, tileX, tileY)
	end,

	-- Geological survey (Ore Radar): marks for the force on its map the nearest field the force has
	-- not charted yet, with its grade. Returns the marked position or nil.
	-- remote.call("RSO", "forecast", surface_index, force_index, {x = 0, y = 0})
	forecast = function(surface, force, position) return (forecast(surface, force, position, false)) end,
	survey_forecast = function(surface, force, position) return (forecast(surface, force, position, true)) end,
	get_survey_discovered_event = survey.get_event,
	survey_order_v1 = orders.execute,
	radar_panel_v1 = orders.panel,
	open_journal_v1 = journal.open,
	field_summary_v1 = measure.summary,

	-- counters of the Reforged mechanics: veins, guards, mines, depletion_veins, forecasts
	stats = function()
		return storage.stats or {}
	end,

	-- per force: {[force index] = {veins = rich veins found (charted), guards = guard bases cleared}}
	force_stats = function()
		return storage.forceStats or {}
	end,
})

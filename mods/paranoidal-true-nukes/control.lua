local mushroomFunctions = require("MushroomCloudInBuilt.control")

local water = require("scripts.water-system")
local blast_system = require("scripts.blast-system")
local thermal_system = require("scripts.thermal-system")
local crater_system = require("scripts.crater-system")
local fireball_system = require("scripts.fireball-system")
local detonation_jobs = require("scripts.detonation-jobs")
local building_system = require("scripts.building-system")
local achievement_system = require("scripts.achievement-system")

local createBlastSoundsAndFlash = mushroomFunctions[1]
local function init_storage()
  storage.nuclearTests = storage.nuclearTests or {}       -- a map of force-index to maps from atomic-test-pack to count...
  storage.thermalBlasts = storage.thermalBlasts or {}				-- a simple array, with elements: {surface_index, position, force, thermal_max_r, initialDamage, fireball_r, x, y}, each as a key of the map
  storage.blastWaves = storage.blastWaves or {}					-- a simple array, with elements:
  --{r = currrent explosion radius, pos = centre position, pow = initial blast multiplier (usually initial r*r)
  -- , max = maximum radius, s = surface index, fire = leave fires (true for thermobarics, false for nukes), damage_init = starting damage, speed = how far to jump every round, fire_rad = the radius to which the fire wave is solid
  -- , blast_min_damage = amount of extra damage to add all the time, itt = the number of itterations done, doItts = whether to time slice the blast, ittframe = keeps track of frame count for time slicing
  -- , force = force of the cause of the explosion - allows allocating kills correctly, cause = allows allocating kills to the originator})

  storage.nukeBuildings = storage.nukeBuildings or {} 				-- array of the LuaEntities for any nukeBuildings
  storage.optimisedNukes = storage.optimisedNukes or {} 				-- has keys:
  --position, surface_index, crater_internal_r, crater_external_r, fireball_r, fire_outer_r, blast_max_r, tree_fire_max_r, thermal_max_r, check_craters
  --used for doing chunk-by-chunk loading of detonation results

  storage.cratersFast = storage.cratersFast or {} 				-- map: cratersFast[surface index][xposition][yposition] = the highest water height in that area (x, y in units of 10)
  storage.cratersFastData = storage.cratersFastData or {}				-- map: cratersFastData[surface index] =
  -- {synch =  1-4 making deep water travel slower, xCount = number of x chunks on this surface, xCountSoFar = number of x chunks done so far this round, xDone = all x values done so far this round}
  storage.cratersFastItterationCount = storage.cratersFastItterationCount or 0	-- the counter of ticks for circling x chunks - counts up to 53


  storage.cratersSlow = storage.cratersSlow or {} 				-- array of {t = time waiting - 20s units, x = xin units of 32, y = y in units of 32, surface = the surface index}
  storage.chunkJobs = storage.chunkJobs or {}         -- queued chunk work of large detonations (9.0.0)
  storage.TN_lightEffects = storage.TN_lightEffects or {}
end
script.on_init(init_storage)
script.on_configuration_changed(init_storage)

-- Work belongs to the old terrain, not just its surface index. A lab reset
-- clears that terrain without deleting the surface; retire work before either operation.
script.on_event({defines.events.on_pre_surface_deleted, defines.events.on_pre_surface_cleared}, function(event)
  local index = event.surface_index
  for id, wave in pairs(storage.blastWaves or {}) do
    if wave.s == index then storage.blastWaves[id] = nil end
  end
  for id, wave in pairs(storage.thermalBlasts or {}) do
    if wave.surface_index == index then storage.thermalBlasts[id] = nil end
  end
  for id, job in pairs(storage.chunkJobs or {}) do
    if job.data.surface_index == index then storage.chunkJobs[id] = nil end
  end
  for id, job in pairs(storage.detonationJobs or {}) do
    if job.surface_index == index then storage.detonationJobs[id] = nil end
  end
  local lazy = storage.optimisedNukes or {}
  for i = #lazy, 1, -1 do
    if lazy[i].surface_index == index then table.remove(lazy, i) end
  end
  water.retire_surface(index)
end)

local corpseMap = {}
corpseMap["biter-spawner"] = "biter-spawner-corpse"
corpseMap["spitter-spawner"] = "spitter-spawner-corpse"

corpseMap["small-biter"] = "small-biter-corpse"
corpseMap["medium-biter"] = "medium-biter-corpse"
corpseMap["big-biter"] = "big-biter-corpse"
corpseMap["behemoth-biter"] = "behemoth-biter-corpse"

corpseMap["small-spitter"] = "small-spitter-corpse"
corpseMap["medium-spitter"] = "medium-spitter-corpse"
corpseMap["big-spitter"] = "big-spitter-corpse"
corpseMap["behemoth-spitter"] = "behemoth-spitter-corpse"

corpseMap["small-worm-turret"] = "small-worm-corpse"
corpseMap["medium-worm-turret"] = "medium-worm-corpse"
corpseMap["big-worm-turret"] = "big-worm-corpse"
corpseMap["behemoth-worm-turret"] = "behemoth-worm-corpse"

--not sure this saves THAT much, particularly considering the complexity...Disabled temporarily...
--corpseMap["solar-panel"] = "solar-panel-remnants"
--corpseMap["accumulator"] = "accumulator-remnants"
--corpseMap["transport-belt"] = "transport-belt-remnants"
--corpseMap["fast-transport-belt"] = "fast-transport-belt-remnants"
--corpseMap["express-transport-belt"] = "express-transport-belt-remnants"
--corpseMap["stone-wall"] = "wall-remnants"



local function new_blast_id()
  local id = (storage.blastNextId or 0) + 1
  while storage.blastWaves[id] or storage.chunkJobs[id] do id = id + 1 end
  storage.blastNextId = id
  return id
end

-- A generated rectangle can intersect a circle even when no corner does.
local function nearest_sq(x, y, p)
  local dx, dy = math.max(0, x-p.x, p.x-x-32), math.max(0, y-p.y, p.y-y-32)
  return dx*dx + dy*dy
end

local function terrain_reach(data)
  return math.max(data.crater_external_r, data.fireball_r) * 1.1 + 4
end

-- Records are shared with jobs. Index them locally by surface, not by millions
-- of potentially ungenerated chunks. A saved game rebuilds this index lazily.
local by_surface, indexed_list, indexed_count, indexed_tail
local function lazy_records(index)
  local list = storage.optimisedNukes
  if not list then return end
  if indexed_list ~= list or indexed_count ~= #list or indexed_tail ~= list[#list] then
    by_surface = {}
    for _, data in ipairs(list) do
      local bucket = by_surface[data.surface_index] or {}
      by_surface[data.surface_index] = bucket
      bucket[#bucket + 1] = data
    end
    indexed_list, indexed_count, indexed_tail = list, #list, list[#list]
  end
  return by_surface[index]
end

local function expire_records(tick)
  local list = storage.optimisedNukes
  if not (list and list[1]) then return end
  local keep = 0
  for _, data in ipairs(list) do
    if not data.expires or data.expires >= tick then
      keep = keep + 1
      list[keep] = data
    end
  end
  for i = #list, keep + 1, -1 do list[i] = nil end
end

-- Large detonations: their generated chunks are queued and handled a few per tick (9.0.0; True Nukes
-- did every generated chunk of the surface in the detonation tick). Budget per tick, checked after each
-- chunk: deaths in the fireball (about 0.2 ms each with the build's mods: 32 chunks of a dense base took
-- 1.1 s), entities hit by the heat and blast, chunks with crater tiles (about 6 ms each), chunks.
local CHUNK_JOB_DEATH_BUDGET = 300
local CHUNK_JOB_HIT_BUDGET = 1500
local CHUNK_JOB_CRATER_BUDGET = 6
local CHUNK_JOB_MAX_CHUNKS = 32
local optimisedChunkLoadHandler -- defined below

local function run_chunk_jobs()
  local queue = storage.chunkJobs
  local id, job = next(queue)
  while job and not game.surfaces[job.data.surface_index] do
    queue[id] = nil
    id, job = next(queue)
  end
  if not id then return end
  local killed, hit, craters, chunks = 0, 0, 0, 0
  while job.i <= #job.chunks and killed < CHUNK_JOB_DEATH_BUDGET and hit < CHUNK_JOB_HIT_BUDGET
    and craters < CHUNK_JOB_CRATER_BUDGET and chunks < CHUNK_JOB_MAX_CHUNKS do
    local c = job.chunks[job.i]
    job.i = job.i + 1
    chunks = chunks + 1
    local surface = game.surfaces[job.data.surface_index]
    local retired = job.retired and job.retired[c.x]
    if surface and not (retired and retired[c.y]) and surface.is_chunk_generated(c) then
      local x, y = c.x * 32, c.y * 32
      c.area = c.area or {left_top={x=x, y=y}, right_bottom={x=x+32, y=y+32}}
      local f, k, cr = optimisedChunkLoadHandler(c, job.data, true)
      hit, killed = hit + f, killed + k
      if cr then craters = craters + 1 end
    end
    job.chunks[job.i-1] = false -- keep the saved cursor dense, release the coordinate
  end
  if job.i > #job.chunks then
    storage.chunkJobs[id] = nil
    local force, surface = job.data.force, game.surfaces[job.data.surface_index]
    if surface and force and type(force) ~= "string" and force.valid and (job.building_count or 0) >= 1000
      and surface.count_entities_filtered{force = force, type = {"furnace", "assembling-machine"}, limit = 20} < 20 then
      achievement_system.nukedEverything(force)
    end
  end
end

local function tickHandler(event)
  if event.tick % 600 == 0 then expire_records(event.tick) end
  local lights = storage.TN_lightEffects
  if lights and next(lights) then
    mushroomFunctions[2](event)
  end
  if(storage.blastWaves ==nil) then
    storage.blastWaves = {}
  end
  if(storage.nukeBuildings ==nil) then
    storage.nukeBuildings = {}
  end
  if(storage.thermalBlasts ==nil) then
    storage.thermalBlasts = {}
  end
  if(next(storage.blastWaves) ~= nil) then
    for i,blast in pairs(storage.blastWaves) do
      if game.surfaces[blast.s] then
        blast_system.move_blast(i,blast,0, corpseMap)
      else
        storage.blastWaves[i] = nil
      end
    end
    --  else
    --    Profiler.Stop(false, "")
  end
  if next(storage.chunkJobs) then
    run_chunk_jobs()
  end
  detonation_jobs.tick(corpseMap)
  if next(storage.thermalBlasts) then
    thermal_system.atomic_thermal_blast_move_along(corpseMap)
  end
  water.fastFill(event)

  building_system.checkBuildings()
end
script.on_event(defines.events.on_tick, tickHandler);







local function find_event_position(event)
  if(event.target_position)then
    return event.target_position;
  elseif event.target_entity and event.target_entity.valid then
    return event.target_entity.position;
  elseif(event.source_position)then
    return event.source_position;
  elseif event.source_entity and event.source_entity.valid then
    return event.source_entity.position
  else
    return nil;
  end
end

-- A newly generated chunk owns its terrain. A deleted chunk also loses all
-- outstanding fire placements from its old generation, even after regrowth.
local function retire_chunk(job, p, deleted)
  local retired = job.retired or {}
  job.retired = retired
  local column = retired[p.x] or {}
  retired[p.x] = column
  column[p.y] = deleted or column[p.y] or "terrain"
end

--chunkLoaderStruct: surface_index, blastIndex, blastId, force, source, position, crater_internal_r, crater_external_r, fireball_r, blast_max_r, init_blast, blast_min_damage, thermal_max_r, init_thermal
-- Returns the entities hit by the heat and blast, the entities killed in the fireball and whether crater
-- tiles were changed (the budget of run_chunk_jobs).
optimisedChunkLoadHandler = function(chunkPosAndArea, chunkLoaderStruct, killPlanes)
  local found, killed, crater = 0, 0, false
  local x = chunkPosAndArea.x*32
  local y = chunkPosAndArea.y*32
  local originPos = chunkLoaderStruct.position
  local surface_index = chunkLoaderStruct.surface_index
  local minR = math.sqrt(nearest_sq(x, y, originPos))
  local terrain = terrain_reach(chunkLoaderStruct)
  local blastIndex = chunkLoaderStruct.blastIndex
  local blastId = chunkLoaderStruct.blastId
  if minR <= math.max(terrain, chunkLoaderStruct.blast_max_r, chunkLoaderStruct.thermal_max_r) then
    local cause, force = chunkLoaderStruct.source, chunkLoaderStruct.force
    local live = storage.blastWaves and storage.blastWaves[blastIndex]
    if live and live.blastId ~= blastId then live = nil end
    local blastR = chunkLoaderStruct.blast_max_r
    if live then blastR = math.min(blastR, live.r) end

    if chunkLoaderStruct.thermobaric then
      -- No atomic fireball, heat or crater on this path.
      if minR <= blastR then
        found = blast_system.chunk_loaded(chunkLoaderStruct, surface_index, originPos, chunkPosAndArea, x, y,
          false, blastR*blastR, force, cause, corpseMap, live)
      end
      return found, 0, false
    end
    local job_id = chunkLoaderStruct.detonation_job
    local pending = job_id and storage.detonationJobs and storage.detonationJobs[job_id]
    if pending and minR <= terrain then retire_chunk(pending, chunkPosAndArea, false) end

    -- The range settings may put both waves entirely inside the fireball.
    if minR <= chunkLoaderStruct.fireball_r then
      killed = fireball_system.partial_fireball(surface_index, chunkLoaderStruct, chunkPosAndArea, originPos, x, y, killPlanes, force, cause, corpseMap) or 0
    end

    -- thermal
    if minR <= chunkLoaderStruct.thermal_max_r and chunkLoaderStruct.thermal_max_r > chunkLoaderStruct.fireball_r then
      found = found + (thermal_system.chunk_loaded(chunkLoaderStruct, surface_index, originPos, x, y, chunkPosAndArea, killPlanes, force, cause, corpseMap) or 0)
    end

    -- Already generated chunks (killPlanes=true) have a live pressure wave.
    -- Only newly generated terrain needs the part of it that has already passed.
    if not killPlanes and minR <= blastR then
      found = found + blast_system.chunk_loaded(chunkLoaderStruct, surface_index, originPos, chunkPosAndArea, x, y,
        false, blastR*blastR, force, cause, corpseMap, live)
    end
    if minR > terrain or not settings.global["actually-generate-crater"].value then return found, killed, false end
    local farX, farY = math.abs(x+16-originPos.x)+16, math.abs(y+16-originPos.y)+16
    local maxR = math.sqrt(farX*farX + farY*farY)
    local ang1 = math.atan2(y-originPos.y, x-originPos.x)
    local ang2 = math.atan2(y-originPos.y, x+32-originPos.x)
    local ang3 = math.atan2(y+32-originPos.y, x-originPos.x)
    local ang4 = math.atan2(y+32-originPos.y, x+32-originPos.x)
    if((ang1<-1.5 or ang2<-1.5 or ang3<-1.5 or ang4<-1.5) and (ang1>1.5 or ang2>1.5 or ang3>1.5 or ang4>1.5))then
      if(ang1<0) then
        ang1 = ang1+6.283185307
      end
      if(ang2<0) then
        ang2 = ang2+6.283185307
      end
      if(ang3<0) then
        ang3 = ang3+6.283185307
      end
      if(ang4<0) then
        ang4 = ang4+6.283185307
      end
    end
    local crater_system_to_use = crater_system
    if(settings.global["actually-generate-crater"].value) then
      -- crater
      if((minR<chunkLoaderStruct.fireball_r*1.1+4) and (maxR>chunkLoaderStruct.crater_external_r-4) ) then
        crater = crater_system_to_use.chunk_loaded_outer(surface_index, chunkPosAndArea, chunkLoaderStruct, originPos, x, y, ang1, ang2, ang3, ang4, minR, maxR) or false
      end

      if(minR<chunkLoaderStruct.crater_external_r*1.1+4) then
        crater_system_to_use.chunk_loaded(surface_index, chunkPosAndArea, chunkLoaderStruct, originPos, x, y, ang1, ang2, ang3, ang4, minR, maxR)
        crater = true
      end
    end
    if crater then water.check_fill(surface_index, chunkPosAndArea, x, y) end
  end
  return found, killed, crater
end



-- Quality of the charge (Paranoidal 9.0.0, user decision 2026-11-15): linear in the step of the quality up to
-- the highest quality of the game (steps = the positive qualities ordered by level, as the quality caps of
-- ic-more-qualities): heat and blast damage up to x2, heat and blast radius up to x1.25 (the fireball and crater
-- stay: every fireball tile costs time in the detonation), fallout and pollution down to x0.5. Normal and
-- defective qualities (level 0) change nothing.
local NO_BOOST = {damage = 1, radius = 1, fallout = 1, pollution = 1}
local quality_step, quality_steps
local function quality_boost(quality)
  if not quality or quality == "normal" then return NO_BOOST end
  if not quality_step then
    local list = {}
    for name, p in pairs(prototypes.quality) do
      if not p.hidden and p.level > 0 then list[#list + 1] = {name = name, level = p.level} end
    end
    table.sort(list, function(a, b) if a.level ~= b.level then return a.level < b.level end return a.name < b.name end)
    quality_step, quality_steps = {}, math.max(1, #list)
    for i, q in ipairs(list) do quality_step[q.name] = i end
  end
  local step = quality_step[quality]
  if not step then return NO_BOOST end
  local t = step / quality_steps
  return {damage = 1 + t, radius = 1 + 0.25 * t, fallout = 1 - 0.5 * t, pollution = 1 - 0.5 * t}
end

-- Fallout: the radiation cloud projectiles that the prototypes used to throw (moved from the prototypes
-- to keep the amount adjustable), 40% of True Nukes' count: 100 overlapping clouds in a 50-tile circle
-- added damage and work, not coverage.
local FALLOUT_SHARE = 0.4
local function create_fallout(surface, position, effect_id, boost, force)
  local md = prototypes.mod_data["paranoidal-true-nukes-fallout"]
  local specs = md and md.data[effect_id]
  if not specs then return end
  for _, spec in pairs(specs) do
    local n = spec.count
    if n > 1 then n = math.max(1, math.floor(n * FALLOUT_SHARE * boost.fallout + 0.5)) end
    for _ = 1, n do
      local angle = math.random() * 2 * math.pi
      local dist = spec.radius * math.sqrt(math.random())
      surface.create_entity{name = spec.projectile, position = position, force = force,
        target = {position.x + dist * math.cos(angle), position.y + dist * math.sin(angle)}, speed = 0.0001}
    end
  end
end

local function charge_force(source)
  if source and source.valid then return source.force end
  return "neutral"
end

local function count_factories(surface, force)
  if type(force) == "string" then return 0 end
  return surface.count_entities_filtered{force = force, type = {"furnace", "assembling-machine"}, limit = 1000}
end

local function atomic_weapon_hit_optimised(surface_index, source, position, crater_internal_r, crater_external_r, fireball_r, fire_outer_r, blast_max_r, small_fire_max_r, thermal_max_r, load_r, visable_r, polution, flame_proportion, create_small_fires, check_craters, boost)
  boost = boost or NO_BOOST
  local surface = game.surfaces[surface_index]
  if(settings.global["nukes-cause-pollution"].value) then
    surface.pollute(position, polution * boost.pollution)
  end
  local force = charge_force(source)
  local cause = source
  blast_max_r, thermal_max_r = blast_max_r * boost.radius, thermal_max_r * boost.radius
  local damage = 5000.0 * boost.damage
  local buildingCount = count_factories(surface, force)

  local blastId = new_blast_id()
  storage.blastWaves[blastId] = {r = fireball_r, pos = position, blastId=blastId, pow = fireball_r*fireball_r, max = blast_max_r, s = surface_index, fire = false, damage_init = damage, speed = 8, fire_rad = 0, blast_min_damage = 0, itt = 1, doItts = true, ittframe = 1, force = force, cause = cause}
  local chunkData = {surface_index=surface_index, blastIndex=blastId, blastId=blastId, force=force, source=cause, position=position, crater_internal_r=crater_internal_r,
    crater_external_r=crater_external_r, fireball_r=fireball_r, blast_max_r=blast_max_r, init_blast=damage, blast_min_damage=0, thermal_max_r=thermal_max_r, init_thermal=damage}
  -- generated chunks within reach, nearest first; handled by run_chunk_jobs a budget per tick
  local reach = math.max(thermal_max_r, terrain_reach(chunkData))
  local chunks = {}
  local function enqueue(cx, cy)
    local d2 = nearest_sq(cx*32, cy*32, position)
    if d2 <= reach*reach and surface.is_chunk_generated({cx, cy}) then
      chunks[#chunks+1] = {x=cx, y=cy, d2=d2}
    end
  end
  if reach <= 768 then
    for cx = math.floor((position.x-reach)/32), math.floor((position.x+reach)/32) do
      for cy = math.floor((position.y-reach)/32), math.floor((position.y+reach)/32) do enqueue(cx, cy) end
    end
  else
    -- Never iterate the enormous empty square around a gigaton charge.
    for chunk in surface.get_chunks() do enqueue(chunk.x, chunk.y) end
  end
  table.sort(chunks, function(a, b)
    if a.d2 ~= b.d2 then return a.d2 < b.d2 end
    if a.x ~= b.x then return a.x < b.x end
    return a.y < b.y
  end)
  storage.chunkJobs[blastId] = {data = chunkData, chunks = chunks, i = 1, building_count = buildingCount}
  table.insert(storage.optimisedNukes, chunkData)
end


local function atomic_weapon_hit(surface_index, source, position, crater_internal_r, crater_external_r, fireball_r, fire_outer_r, blast_max_r, small_fire_max_r, thermal_max_r, load_r, visable_r, polution, flame_proportion, create_small_fires, check_craters, boost)
  boost = boost or NO_BOOST
  local surface = game.surfaces[surface_index]
  if(settings.global["nukes-cause-pollution"].value) then
    surface.pollute(position, polution * boost.pollution)
  end
  local force = charge_force(source)
  local cause = source
  blast_max_r, thermal_max_r = blast_max_r * boost.radius, thermal_max_r * boost.radius
  local damage = 5000.0 * boost.damage

  -- 9.0.0: request the map asynchronously instead of force_generate_chunk_requests(), which generated
  -- up to ~4000 chunks (with every mod's on_chunk_generated handler) inside the detonation tick.
  -- Chunks generated later get the heat and blast from the lazy record registered below.
  surface.request_to_generate_chunks(position, math.ceil(load_r/32))
  for _,f in pairs(game.forces) do
    if #f.players > 0 then -- 9.0.0: enemy, neutral and other player-less forces were charted too
      f.chart(surface, {{position.x-visable_r,position.y-visable_r},{position.x+visable_r,position.y+visable_r}})
    end
  end

  -- fireball, crater and fires: detonation-jobs.lua (over several ticks for large fireballs)
  local detonation_job = detonation_jobs.create({surface_index = surface_index, position = position, crater_internal_r = crater_internal_r,
    crater_external_r = crater_external_r, fireball_r = fireball_r, fire_outer_r = fire_outer_r, small_fire_max_r = small_fire_max_r,
    flame_proportion = flame_proportion, create_small_fires = create_small_fires, force = force, cause = cause,
    building_count = count_factories(surface, force)}, corpseMap)

  local thermal_id = thermal_system.atomic_thermal_blast(surface_index, position, force, cause, thermal_max_r, damage, fireball_r, corpseMap)
  local blastId = new_blast_id()
  storage.blastWaves[blastId] = {r = fireball_r, pos = position, blastId = blastId, pow = fireball_r*fireball_r, max = blast_max_r, s = surface_index, fire = false, damage_init = damage, speed = 8, fire_rad = 0, blast_min_damage = 0, itt = 1, doItts = true, ittframe = 1, force = force, cause = cause}
  -- chunks inside the heat/blast radius that are generated in the next minutes get the effect then
  table.insert(storage.optimisedNukes, {surface_index=surface_index, blastIndex=blastId, blastId=blastId, force=force, source=cause, position=position, crater_internal_r=crater_internal_r,
    crater_external_r=crater_external_r, fireball_r=fireball_r, blast_max_r=blast_max_r, init_blast=damage, blast_min_damage=0, thermal_max_r=thermal_max_r, init_thermal=damage,
    thermal_id = thermal_id, detonation_job = detonation_job, expires = game.tick + 36000})
end


-- Ordinary thermobaric rounds reach at most 150 tiles. Avoid retaining ten
-- minutes of artillery fire over already generated terrain. Large remote
-- radii use the normal lazy path without an unbounded square scan.
local function needs_catch_up(surface, position, radius)
  if radius > 150 then return true end
  for cx = math.floor((position.x-radius)/32), math.floor((position.x+radius)/32) do
    for cy = math.floor((position.y-radius)/32), math.floor((position.y+radius)/32) do
      if nearest_sq(cx*32, cy*32, position) <= radius*radius and not surface.is_chunk_generated({cx, cy}) then
        return true
      end
    end
  end
  return false
end

local function thermobaric_weapon_hit(surface_index, source, position, explosion_r, blast_max_r, fire_r, load_r, visable_r, boost)
  boost = boost or NO_BOOST
  local surface = game.surfaces[surface_index]
  local force = charge_force(source) -- 9.0.0: "neutral" without a source, as the atomic charges (was "enemy")
  local cause = source
  surface.request_to_generate_chunks(position, math.ceil(load_r/32)) -- asynchronous (9.0.0)
  for _,f in pairs(game.forces) do
    if #f.players > 0 then -- 9.0.0: enemy, neutral and other player-less forces were charted too
      f.chart(surface, {{position.x-visable_r,position.y-visable_r},{position.x+visable_r,position.y+visable_r}})
    end
  end
  blast_system.ignite_center(surface, position, explosion_r)
  local blastId = new_blast_id()
  local wave = {r = explosion_r, pos = position, blastId = blastId, pow = explosion_r*explosion_r, max = blast_max_r * boost.radius, s = surface_index, fire = true, damage_init = 600.0 * boost.damage, speed = 1, fire_rad = fire_r, blast_min_damage = 30, itt = 1, doItts = false, ittframe = 1, force = force, cause = cause}
  storage.blastWaves[blastId] = wave
  if needs_catch_up(surface, position, wave.max) then
    table.insert(storage.optimisedNukes, {surface_index=surface_index, blastIndex=blastId, blastId=blastId,
      force=force, source=cause, position=position, thermobaric=true, fireball_r=explosion_r, fire_rad=fire_r,
      blast_max_r=wave.max, init_blast=wave.damage_init, blast_min_damage=wave.blast_min_damage,
      crater_external_r=0, thermal_max_r=0, expires=game.tick+36000})
  end
end



-- calculate polution as 1*tonnage + 1000*uranium input + 100*californium input + 10000*tritium input
-- polution is capped at 500000
--local function atomic_weapon_hit(surface_index, source_entity, position, crater_internal_r, crater_external_r, fireball_r, fire_outer_r, blast_max_r, tree_fire_max_r, thermal_max_r, load_r, visable_r, polution, flame_proportion, create_small_fires, check_craters)
script.on_event(defines.events.on_script_trigger_effect, function(event)
  local prefix = event.effect_id:sub(1, 18)
  if event.effect_id == "Mega-nuke built" then
    building_system.track(event.source_entity)
    building_system.track(event.target_entity)
    return
  end
  if prefix ~= "Atomic Weapon hit " and prefix ~= "Thermobaric Weapon" then return end
  local mult = 25 / settings.global["general-nuke-range-scaledown"].value
  local thermal_mult = 30 / settings.global["general-nuke-range-scaledown"].value
  local position = find_event_position(event)
  if not position or not game.surfaces[event.surface_index] then return end

  local source = event.source_entity
  local boost = quality_boost(event.quality)
  if string.sub(event.effect_id, 1, 18) == "Atomic Weapon hit " or string.sub(event.effect_id, 1, 18) == "Thermobaric Weapon" then
    -- last detonation, for support and the autotests (overwritten each time)
    storage.lastDetonation = {effect_id = event.effect_id, quality = event.quality, damage = boost.damage, tick = event.tick}
  end

  if(event.effect_id=="Thermobaric Weapon hit small-") then
    thermobaric_weapon_hit(event.surface_index, source, position, 1, 15, 10, 10, 10, boost);
  elseif(event.effect_id=="Thermobaric Weapon hit small") then
    thermobaric_weapon_hit(event.surface_index, source, position, 3, 30, 20, 30, 15, boost);
  elseif(event.effect_id=="Thermobaric Weapon hit small+") then
    thermobaric_weapon_hit(event.surface_index, source, position, 4, 45, 30, 45, 25, boost);
  elseif(event.effect_id=="Thermobaric Weapon hit medium-") then
    thermobaric_weapon_hit(event.surface_index, source, position, 5, 60, 40, 60, 35, boost);
  elseif(event.effect_id=="Thermobaric Weapon hit medium") then
    thermobaric_weapon_hit(event.surface_index, source, position, 6, 80, 50, 80, 50, boost);
  elseif(event.effect_id=="Thermobaric Weapon hit large") then
    thermobaric_weapon_hit(event.surface_index, source, position, 9, 120, 100, 120, 100, boost);
  elseif(event.effect_id=="Atomic Weapon hit 0.1t") then
    atomic_weapon_hit(event.surface_index, source, position, 0, 1, 1, 3, mult*1, 15, thermal_mult*1, 15, 15, 300.1, 8, true, true, boost);
    createBlastSoundsAndFlash(position, game.surfaces[event.surface_index], 60, 100, 200, 700, 10, 0.06);
  elseif(event.effect_id=="Atomic Weapon hit 0.5t") then
    atomic_weapon_hit(event.surface_index, source, position, 0, 3, 3, 5, mult*3, 25, thermal_mult*3, 30, 20, 700.5, 4, true, true, boost);
    createBlastSoundsAndFlash(position, game.surfaces[event.surface_index], 80, 150, 300, 1000, 20, 0.12);
  elseif(event.effect_id=="Atomic Weapon hit 2t") then
    atomic_weapon_hit(event.surface_index, source, position, 0, 5, 5, 15, mult*5, 50, thermal_mult*5, 100, 50, 1302, 3, true, true, boost);
    createBlastSoundsAndFlash(position, game.surfaces[event.surface_index], 100, 250, 500, 2000, 40, 0.25);
  elseif(event.effect_id=="Atomic Weapon hit 4t") then
    atomic_weapon_hit(event.surface_index, source, position, 1, 6, 7, 20, mult*7, 120, thermal_mult*7, 180, 80, 4004, 2, true, true, boost);
    createBlastSoundsAndFlash(position, game.surfaces[event.surface_index], 120, 300, 900, 4000, 70, 0.4);
  elseif(event.effect_id=="Atomic Weapon hit 8t") then
    atomic_weapon_hit(event.surface_index, source, position, 3, 8, 14, 25, mult*14, 200, thermal_mult*14, 180, 100, 9008, 1, true, true, boost);
    createBlastSoundsAndFlash(position, game.surfaces[event.surface_index], 150, 400, 1250, 10000, 100, 0.6);
  elseif(event.effect_id=="Atomic Weapon hit 20t") then
    atomic_weapon_hit(event.surface_index, source, position, 5, 10, 20, 30, mult*20, 320, thermal_mult*20, 180, 150, 30020, 0.5, true, true, boost);
    createBlastSoundsAndFlash(position, game.surfaces[event.surface_index], 250, 600, 1800, 15000, 160, 1);
  elseif(event.effect_id=="Atomic Weapon hit 500t") then
    atomic_weapon_hit(event.surface_index, source, position, 10, 20, 40, 35, mult*40, 400, thermal_mult*40, 400, 300, 75500, 0.25*settings.global["large-nuke-fire-scaledown"].value, true, true, boost);
    createBlastSoundsAndFlash(position, game.surfaces[event.surface_index], 400, 800, 2500, 25000, 300, 2);
  elseif(event.effect_id=="Atomic Weapon hit 1kt") then
    atomic_weapon_hit(event.surface_index, source, position, 20, 40, 80, 75, mult*80/settings.global["large-nuke-range-scaledown"].value, 800, thermal_mult*80/settings.global["large-nuke-range-scaledown"].value, 800, 300, 101000, 0.25*settings.global["large-nuke-fire-scaledown"].value, true, true, boost);
    createBlastSoundsAndFlash(position, game.surfaces[event.surface_index], 600, 1200, 8000, 60000, 600, 4);
  elseif(event.effect_id=="Atomic Weapon hit 15kt") then
    atomic_weapon_hit(event.surface_index, source, position, 50, 100, 200, 150, mult*200/settings.global["huge-nuke-range-scaledown"].value, 1000, thermal_mult*200/settings.global["huge-nuke-range-scaledown"].value, 1000, 500, 315000, 0.125*settings.global["huge-nuke-fire-scaledown"].value, false, true, boost);
    createBlastSoundsAndFlash(position, game.surfaces[event.surface_index], 1500, 3000, 20000, 100000, 1500, 8);
  elseif(event.effect_id=="Atomic Weapon hit 100kt") then
    local blastD = mult*500/settings.global["really-huge-nuke-range-scaledown"].value;
    if not settings.global["optimise-100kt"].value then
      atomic_weapon_hit(event.surface_index, source, position, 90, 180, 500, 400, blastD, 2500, thermal_mult*500/settings.global["really-huge-nuke-range-scaledown"].value, 1500, 1000, 450000, 0, false, false, boost);
    else
      atomic_weapon_hit_optimised(event.surface_index, source, position, 90, 180, 500, 400, blastD, 2500, thermal_mult*500/settings.global["really-huge-nuke-range-scaledown"].value, 1500, 1000, 450000, 0, false, false, boost);
    end
    createBlastSoundsAndFlash(position, game.surfaces[event.surface_index], 2700, 5400, 36000, 200000, 2700, 16);
  elseif(event.effect_id=="Atomic Weapon hit 1Mt") then
    atomic_weapon_hit_optimised(event.surface_index, source, position, 190, 390, 1200, 1000, mult*1200/settings.global["really-huge-nuke-range-scaledown"].value, 5000, thermal_mult*1200/settings.global["really-huge-nuke-range-scaledown"].value, 3200, 2000, 500000, 0, false, false, boost);
    createBlastSoundsAndFlash(position, game.surfaces[event.surface_index], 6000, 10000, 60000, 400000, 5000, 32);
  elseif(event.effect_id=="Atomic Weapon hit 5Mt") then
    atomic_weapon_hit_optimised(event.surface_index, source, position, 330, 660, 2400, 2000, mult*2400/settings.global["really-huge-nuke-range-scaledown"].value, 10000, thermal_mult*2400/settings.global["really-huge-nuke-range-scaledown"].value, 3200, 2000, 500000, 0, false, false, boost);
    createBlastSoundsAndFlash(position, game.surfaces[event.surface_index], 12000, 20000, 120000, 800000, 10000, 64);
  elseif(event.effect_id=="Atomic Weapon hit 10Mt") then
    atomic_weapon_hit_optimised(event.surface_index, source, position, 420, 830, 3150, 4000, mult*3150/settings.global["really-huge-nuke-range-scaledown"].value, 15000, thermal_mult*3150/settings.global["really-huge-nuke-range-scaledown"].value, 3200, 2000, 500000, 0, false, false, boost);
    createBlastSoundsAndFlash(position, game.surfaces[event.surface_index], 18000, 30000, 180000, 1200000, 15000, 96);
  elseif(event.effect_id=="Atomic Weapon hit 50Mt") then
    atomic_weapon_hit_optimised(event.surface_index, source, position, 710, 1420, 6000, 8000, mult*6000/settings.global["really-huge-nuke-range-scaledown"].value, 30000, thermal_mult*6000/settings.global["really-huge-nuke-range-scaledown"].value, 3200, 2000, 500000, 0, false, false, boost);
    createBlastSoundsAndFlash(position, game.surfaces[event.surface_index], 36000, 60000, 360000, 2400000, 30000, 192);
  elseif(event.effect_id=="Atomic Weapon hit 100Mt") then
    atomic_weapon_hit_optimised(event.surface_index, source, position, 900, 1800, 8000, 12000, mult*8000/settings.global["really-huge-nuke-range-scaledown"].value, 40000, thermal_mult*8000/settings.global["really-huge-nuke-range-scaledown"].value, 3200, 2000, 500000, 0, false, false, boost);
    createBlastSoundsAndFlash(position, game.surfaces[event.surface_index], 48000, 80000, 480000, 3200000, 40000, 256);
  elseif(event.effect_id=="Atomic Weapon hit 1Gt") then
    atomic_weapon_hit_optimised(event.surface_index, source, position, 1800, 3600, 16000, 24000, mult*16000/settings.global["really-huge-nuke-range-scaledown"].value, 80000, thermal_mult*16000/settings.global["really-huge-nuke-range-scaledown"].value, 3200, 2000, 500000, 0, false, false, boost);
    createBlastSoundsAndFlash(position, game.surfaces[event.surface_index], 96000, 160000, 960000, 6400000, 80000, 512);
  end

  if string.sub(event.effect_id, 1, 18) == "Atomic Weapon hit " and position then
    create_fallout(game.surfaces[event.surface_index], position, event.effect_id, boost, charge_force(source))
  end
end)



script.on_nth_tick(1207, water.slowFill)

script.on_event(defines.events.on_entity_cloned, function(event)
  building_system.track(event.destination)
end, {{filter="name", name="nuclear-test-site"}, {filter="name", name="fusion-test-site"}})

script.on_event(defines.events.on_chunk_deleted, function(event)
  -- If the chunk is regenerated before its old queue slot, only the new
  -- on_chunk_generated callback may apply the historical detonation there.
  water.retire_chunks(event.surface_index, event.positions)
  local function retire(job, data, reach)
    for _, p in ipairs(event.positions) do
      if nearest_sq(p.x*32, p.y*32, data.position) <= reach*reach then retire_chunk(job, p, true) end
    end
  end
  for _, job in pairs(storage.chunkJobs or {}) do
    if job.data.surface_index == event.surface_index then
      retire(job, job.data, math.max(job.data.thermal_max_r, terrain_reach(job.data)))
    end
  end
  for _, job in pairs(storage.detonationJobs or {}) do
    if job.surface_index == event.surface_index then
      retire(job, job, math.max(terrain_reach(job), job.fire_outer_r, job.create_small_fires and job.small_fire_max_r or 0))
    end
  end
end)

script.on_event(defines.events.on_chunk_generated, function(event)
  local list = lazy_records(event.surface.index)
  if not list then return end
  local chunk = {x=event.position.x, y=event.position.y, area=event.area}
  for i = #list, 1, -1 do
    local data = list[i]
    if not data.expires or data.expires >= event.tick then optimisedChunkLoadHandler(chunk, data, false) end
  end
end)


local function clearAllCraters(surface)
  local l = {};
  for _,t in pairs(surface.find_tiles_filtered({name={"nuclear-deep", "nuclear-deep-shallow-fill", "nuclear-deep-fill"}})) do
    table.insert(l, {position=t.position, name = "deepwater"});
  end
  for _,t in pairs(surface.find_tiles_filtered({name={"nuclear-crater", "nuclear-crater-shallow-fill"}})) do
    table.insert(l, {position=t.position, name = "water"});
  end
  for _,t in pairs(surface.find_tiles_filtered({name={"nuclear-shallow"}})) do
    table.insert(l, {position=t.position, name = "water-shallow"});
  end
  surface.set_tiles(l);
end

local function getGlobal()
  return storage -- 1.1 "global"; the 2.x port still returned the nil global
end
local function setGlobal(newglobal)
  for k in pairs(storage) do storage[k] = nil end
  for k, v in pairs(newglobal) do storage[k] = v end
  -- A snapshot from before chunk jobs lacks tables read on the next tick.
  init_storage()
end
-- count of a detonation (item name) set off in test sites by a force; used by paranoidal-achievements
local function getDetonationCount(force_index, detonation_name)
  local f = storage.nuclearTests and storage.nuclearTests[force_index]
  return f and f[detonation_name] or 0
end
remote.add_interface("True-Nukes Scripts", {
  getDetonationCount = getDetonationCount,
  thermobaricWeaponHit = thermobaric_weapon_hit,
  atomicWeaponHit = atomic_weapon_hit,
  createBlastSoundsAndFlash = createBlastSoundsAndFlash,
  clearAllCraters = clearAllCraters,
  getGlobal = getGlobal,
  setGlobal = setGlobal,
});

-- Reforged Paranoidal: heavy tactics of the Rampant AI (map setting rampantFixed--heavyBehavior, on by default).
--
-- Heavier than AIBrain because they cost an extra engine query per rescanned player chunk, a train scan every
-- 10 seconds, or keep unit groups waiting for minutes:
--  * pincer: two squads go to staging points on both sides of a weak spot, wait for each other and strike together;
--  * ambush: a squad waits outside turret cover on a chunk the player or trains pass often (presence heat map);
--  * sabotage: a small squad attacks poles, pipes and belts outside turret cover.
-- Older heavy scripts (underground attacks, enrage, bridgeheads) are switched by the same setting at their call sites.

if heavyTacticsG then
    return heavyTacticsG
end
local heavyTactics = {}
local task = require("SquadTask")
local operations = require("FrontOperations")
local roles = require('FrontRoles')

local constants = require("Constants")
local aiBrain = require("AIBrain")
local mapUtils = require("MapUtils")

local BASE_DETECTION_PHEROMONE = constants.BASE_DETECTION_PHEROMONE
local MAX_DETECTION = constants.MAX_BASE_DETECTION_PHEROMONES_IN_CHUNK
local CHUNK_SIZE = constants.CHUNK_SIZE

local getChunkByPosition = mapUtils.getChunkByPosition

local mRandom = math.random
local mFloor = math.floor
local mMin = math.min
local mSqrt = math.sqrt

local TACTICS = aiBrain.TACTICS
local reservoirOffer = aiBrain.reservoirOffer
local reservoirFind = aiBrain.reservoirFind
local reservoirRemove = aiBrain.reservoirRemove
local hasTurretsAround = aiBrain.hasTurretsAround

local INFRA_SIZE = 12
local HEAT_TOP_SIZE = 12
local HEAT_HALF_LIFE = 20 * 3600
local AMBUSH_RANGE = 24 * CHUNK_SIZE
local SABOTAGE_RANGE = 26 * CHUNK_SIZE
local PINCER_RADIUS = 128
local TRAINS_PER_SCAN = 40
local HEAT_PRUNE_PER_SCAN = 200

aiBrain.heavy = heavyTactics

----------------------------------------------------------------------------------------------------------------------
-- infrastructure outside turret cover (from chunkUtils.scorePlayerBuildings)

-- Rails and lamps are not candidates. Poles still count here; protection is a separate setting.
local INFRA_TYPES = {"electric-pole", "pipe", "pipe-to-ground", "transport-belt", "underground-belt", "splitter",
                     "pump", "offshore-pump"}
local infraQuery
local function getInfraQuery(universe)
    if (not infraQuery) or (infraQuery.area ~= universe.area) or (infraQuery.force ~= universe.activePlayerForces) then
        infraQuery = {area = universe.area, force = universe.activePlayerForces, type = INFRA_TYPES, limit = 60}
    end
    return infraQuery
end

local function outOfCover(chunk, turrets, share)
    return (turrets == 0) and (chunk[BASE_DETECTION_PHEROMONE] < MAX_DETECTION * share)
end

-- called while universe.area still holds the scanned chunk
function heavyTactics.onPlayerChunkScored(map, ai, chunk, turrets, tick, empty)
    if not empty and outOfCover(chunk, turrets, 0.85) then
        local count = map.surface.count_entities_filtered(getInfraQuery(map.universe))
        if count >= 4 then
            reservoirOffer(ai.infra, INFRA_SIZE, chunk, count, tick, 0, false)
            return
        end
    end
    local i = reservoirFind(ai.infra, chunk)
    if i then
        reservoirRemove(ai.infra, i)
    end
end

----------------------------------------------------------------------------------------------------------------------
-- presence heat map (players every 16 ticks, moving trains every 10 seconds)

local function decayed(value, since, tick)
    return value * 0.5 ^ ((tick - since) / HEAT_HALF_LIFE)
end

function heavyTactics.recordPresence(map, chunk, tick, amount)
    local ai = aiBrain.getMapAI(map)
    local heat = ai.heat
    local record = heat[chunk]
    if record then
        record.v = decayed(record.v, record.t, tick) + amount
        record.t = tick
    else
        record = {v = amount, t = tick}
        heat[chunk] = record
    end
    if record.v >= 3 then
        if chunk[BASE_DETECTION_PHEROMONE] < MAX_DETECTION * 0.8 and not hasTurretsAround(map, chunk) then
            reservoirOffer(ai.heatTop, HEAT_TOP_SIZE, chunk, record.v, tick, 0, false)
        else
            local i = reservoirFind(ai.heatTop, chunk)
            if i then
                reservoirRemove(ai.heatTop, i)
            end
        end
    end
end

local railEvidence = require("RailEvidence")
local colonyRail = require("ColonyRail")
local TRAIN_VISITS_PER_SCAN = 80
-- Same scope as the former periodic query. The engine has no train iterator
-- or limit; once per map this preserves continuously moving pre-existing trains.
local trainSeedFilter = {surface = nil, is_moving = true}

local function getTrainIndex(map)
    local index = map.trainHeatIndex
    if not index then
        index = {ids = {}, slots = {}, trains = {}, cursor = 1}
        map.trainHeatIndex = index
    end
    return index
end

local function insertTrain(index, train)
    local id = train.id
    if not index.slots[id] then
        local slot = #index.ids + 1
        index.ids[slot], index.slots[id] = id, slot
    end
    index.trains[id] = train
end

local function removeTrain(index, id)
    local slot = id and index.slots[id]
    if not slot then return end
    railEvidence.drop(index, id)
    local count = #index.ids
    local last = index.ids[count]
    index.ids[slot], index.slots[last] = last, slot
    index.ids[count], index.slots[id], index.trains[id] = nil, nil, nil
end

function heavyTactics.observeTrain(universe, event)
    if not (universe and aiBrain.heavyActive(universe)) then return end
    local train = event.train
    if not train then
        local vehicle = event.entity
        if vehicle and vehicle.valid and (vehicle.type == "locomotive" or vehicle.type == "cargo-wagon"
                or vehicle.type == "fluid-wagon" or vehicle.type == "artillery-wagon") then
            train = vehicle.train
        end
    end
    local stock = train and train.valid and train.front_stock
    if not (stock and stock.valid) then return end
    local map = universe.maps[stock.surface.index]
    if not map then return end
    local index = getTrainIndex(map)
    removeTrain(index, event.old_train_id_1)
    removeTrain(index, event.old_train_id_2)
    insertTrain(index, train)
    if event.old_train_id_1 or event.old_train_id_2 then
        index.railRequireMove = index.railRequireMove or {}
        index.railRequireMove[train.id] = true
    end
    if universe.colonySurface and event.old_state and universe.colonySurface==map.surface.index
        and train.state==defines.train_state.wait_station then
        colonyRail.arrived(map,train,stock,event.tick)
    end
end

local function seedTrains(map, index, maySnapshot)
    local started = false
    if not index.seeded and maySnapshot then
        started = true
        index.seeded = true
        trainSeedFilter.surface = map.surface
        index.seed = game.train_manager.get_trains(trainSeedFilter)
        index.seedNext, index.seedCount = 1, #index.seed
        trainSeedFilter.surface = nil
    end
    if not index.seed then return started end
    local last = mMin(index.seedCount, index.seedNext + TRAIN_VISITS_PER_SCAN - 1)
    for i = index.seedNext, last do
        local train = index.seed[i]
        if train and train.valid then insertTrain(index, train) end
        index.seed[i] = nil
    end
    index.seedNext = last + 1
    if last >= index.seedCount then index.seed, index.seedNext, index.seedCount = nil, nil, nil end
    return started
end

local function scanTrains(map, tick, maySnapshot)
    local index = getTrainIndex(map)
    local started = seedTrains(map, index, maySnapshot)
    local ids = index.ids
    local seen = {}
    local sampled = 0
    for _ = 1, mMin(#ids, TRAIN_VISITS_PER_SCAN) do
        local pos = index.cursor
        if pos > #ids then pos = 1 end
        local id = ids[pos]
        if not id then break end
        local train = index.trains[id]
        local stock = train and train.valid and train.front_stock
        if not (stock and stock.valid and stock.surface == map.surface) then
            removeTrain(index, id)
            index.cursor = pos -- check the moved entry at this slot next
        else
            index.cursor = pos + 1
            if train.speed ~= 0 and not seen[id] then
                seen[id] = true
                local chunk = getChunkByPosition(map, stock.position)
                if railEvidence.visit(map, index, id, stock.force.name, chunk, tick) then
                    heavyTactics.recordPresence(map, chunk, tick, 4)
                end
                sampled = sampled + 1
                if sampled >= TRAINS_PER_SCAN then break end
            end
        end
    end
    return started
end

-- drops cold entries, HEAT_PRUNE_PER_SCAN per call; the traversal resumes on the next call
local function pruneHeat(map, ai, tick)
    local heat = ai.heat
    -- Keep the next live key, never the just-deleted one. An old saved cursor
    -- can cost one extra visit on resume, but cannot skip the rest of the map.
    local chunk = ai.heatPruneKey
    if not (chunk and heat[chunk]) then chunk = next(heat) end
    for _ = 1, HEAT_PRUNE_PER_SCAN do
        if not chunk then break end
        local record = heat[chunk]
        local following = next(heat, chunk)
        if (decayed(record.v, record.t, tick) < 0.5) or (not aiBrain.chunkIsLive(map, chunk)) then
            heat[chunk] = nil
        end
        chunk = following
    end
    ai.heatPruneKey = chunk
end

-- on_tick every 600 ticks
function heavyTactics.periodic(universe, tick)
    if not aiBrain.heavyActive(universe) then
        return
    end
    local maySnapshot = true -- do not materialize multiple legacy fleets in one update
    for _, map in pairs(universe.maps) do
        local ai = map and map.ai
        if ai and (not map.suspended) and map.surface and map.surface.valid then
            if scanTrains(map, tick, maySnapshot) then maySnapshot = false end
            pruneHeat(map, ai, tick)
            if map.campaign then operations.clean(map,tick) end
            for id, wave in pairs(ai.waves) do
                if wave.untilTick + 3600 < tick then
                    ai.waves[id] = nil
                end
            end
        end
    end
end

----------------------------------------------------------------------------------------------------------------------
-- targets

local function pickAmbushSite(map, ai, x, y, tick)
    return aiBrain.pickFromReservoir(map, ai.heatTop, x, y, AMBUSH_RANGE, function(entry, d)
        local v = decayed(entry.score, entry.tick, tick)
        if v < 3 or hasTurretsAround(map, entry.chunk) then
            return nil
        end
        return v / (1 + d / 480) * (0.8 + mRandom() * 0.4)
    end)
end

local function pickInfraTarget(map, ai, x, y)
    return aiBrain.pickFromReservoir(map, ai.infra, x, y, SABOTAGE_RANGE, function(entry, d)
        if hasTurretsAround(map, entry.chunk) then
            return nil
        end
        return entry.score / (1 + d / 400) * (0.75 + mRandom() * 0.5)
    end)
end

-- Both rendezvous need known land. Look only at the two intended tiles,
-- not an expanding terrain search. This is not a guarantee of a path.
local function pincerSites(map,chunk,target)
    local vx,vy=target.x-chunk.x,target.y-chunk.y
    local length=mSqrt(vx*vx+vy*vy)
    if length<3*CHUNK_SIZE then return end -- two 40-tile rally circles would overlap
    local scale=mMin(PINCER_RADIUS,length*0.5)/length
    vx,vy=vx*scale,vy*scale
    local x,y=target.x+16-vx,target.y+16-vy
    local sites={{x=x-vy,y=y+vx},{x=x+vy,y=y-vx}}
    for i=1,2 do
        local p=sites[i]
        local c=getChunkByPosition(map,p)
        if c==-1 or not c.terrainPass or c.terrainPass==constants.CHUNK_IMPASSABLE
            or (map.chunkToPlayerTurrets[c] or 0)>0 then return end
        p.stageSite,p.revision=c,c.passRevision
    end
    return sites
end

function heavyTactics.addTacticCandidates(map, ai, chunk, tick, expectedWave, reserve, addCandidate, count, weak)
    local ox = chunk.x + 16
    local oy = chunk.y + 16
    if reserve and (expectedWave >= TACTICS.pincer.minWave) and weak and pincerSites(map,chunk,weak.chunk) then
        count = addCandidate(count, "pincer", 0)
    end
    if (#ai.heatTop > 0) and pickAmbushSite(map, ai, ox, oy, tick) then
        count = addCandidate(count, "ambush", 0)
    end
    if (#ai.infra > 0) and pickInfraTarget(map, ai, ox, oy) then
        count = addCandidate(count, "sabotage", 0)
    end
    return count
end

-- A train route can cool off and a former pipe corridor can be fortified.
-- Consult only the existing observations (at most twelve infrastructure slots).
function heavyTactics.rearLive(map,goal,tick)
    local c,ai=goal.rearSite,map.ai
    if not ai or goal.epoch~=map.universe.frontRevision or not aiBrain.chunkIsLive(map,c)
        or hasTurretsAround(map,c) then return false end
    if goal.kind=='ambush' then
        local h=ai.heat[c]
        return h and decayed(h.v,h.t,tick)>=3
    end
    return reservoirFind(ai.infra,c)~=nil
end

function heavyTactics.makeGoal(map, ai, squad, chunk, target, tick)
    local ox = chunk.x + 16
    local oy = chunk.y + 16
    if target == "ambush" then
        local entry = pickAmbushSite(map, ai, ox, oy, tick)
        if entry then
            return {x = entry.chunk.x + 16, y = entry.chunk.y + 16, kind = "ambush", reach = 24,
                    rearSite=entry.chunk,epoch=map.universe.frontRevision,
                    wait = 3 * 3600 + mFloor(mRandom() * 2 * 3600)}
        end
    elseif target == "infra" then
        local entry = pickInfraTarget(map, ai, ox, oy)
        if entry then
            return {x = entry.chunk.x + 16, y = entry.chunk.y + 16, kind = "strike", reach = 40,
                rearSite=entry.chunk,epoch=map.universe.frontRevision}
        end
    end
    return nil
end

----------------------------------------------------------------------------------------------------------------------
-- pincer waves

function heavyTactics.preparePincer(map, squads, chunk, tick, entry)
    local ai = aiBrain.getMapAI(map)
    local sites=#squads==2 and entry and pincerSites(map,chunk,entry.chunk)
    if not sites then
        for _,sq in ipairs(squads) do aiBrain.prepareSquad(map,sq,chunk,'assault',TACTICS.assault,nil,tick) end
        return
    end
    local tx,ty=entry.chunk.x+16,entry.chunk.y+16
    local id = ai.nextWaveId
    ai.nextWaveId = id + 1
    local wave = {id = id, x = tx, y = ty, members = {}, untilTick = tick + 4 * 3600,
        target = entry.chunk, epoch = map.universe.frontRevision}
    for i = 1, #squads do
        local squad,g=squads[i],sites[i]
        g.kind,g.reach,g.untilTick,g.wave='stage',40,wave.untilTick,id
        squad.waveId,squad.goal=id,g
        aiBrain.field.commitTarget(squad,entry.chunk)
        wave.members[squad.groupNumber] = false
    end
    ai.waves[id] = wave
    aiBrain.debugPrint(map, "Охват клещами: отрядов на подходе — " .. #squads .. "; цель [gps=" .. tx .. "," .. ty .. "," .. map.surface.name .. "]")
end

local function staging(map, squad, wave)
    local g=squad and squad.goal
    local c=g and g.stageSite
    return c and squad.waveId==wave.id and g.wave==wave.id and g.kind=='stage'
        and (squad.startSize or 0)>=TACTICS.pincer.stage1.minSize and squad.startSize-(squad.losses or 0)>=3
        and c.passRevision==g.revision and aiBrain.chunkIsLive(map,c) and (map.chunkToPlayerTurrets[c] or 0)==0
        and (not g.commandAttempt or g.commandAttempt==squad.commandAttempt)
        and not squad.flight and not squad.retreated and not squad.merged and task.owns(map, squad, squad.group)
        and squad.group.is_script_driven and squad.group.force.name == 'enemy'
        and (squad.orderEpoch or 0) == (map.orderEpoch or 0)
        and (squad.heavyEpoch or 0) == (map.universe.heavyEpoch or 0)
        and (squad.doctrineEpoch or 0) == (map.universe.doctrineEpoch or 0)
end

-- A departed arm cannot be replaced. Check before spending another movement
-- command, not only after reaching a rendezvous that may already be useless.
function heavyTactics.stagingPair(map, squad, tick)
    local ai = map.ai
    local wave = ai and ai.waves[squad.waveId]
    if not wave or wave.members[squad.groupNumber] == nil then return false end
    if tick < (wave.rallyUntil or wave.untilTick) and aiBrain.exposed(map, wave.target, wave.epoch) then
        local n = 0
        for number in pairs(wave.members) do
            if not staging(map, map.universe.groupNumberToSquad[number], wave) then break end
            n = n + 1
        end
        if n == 2 then return true end
    end
    ai.waves[wave.id] = nil
    return false
end

local function releaseWave(map, ai, wave, tick)
    local squads = map.universe.groupNumberToSquad
    for groupNumber in pairs(wave.members) do
        local squad = squads[groupNumber]
        if staging(map, squad, wave) then
            squad.waveId=nil
            squad.goal = {x = wave.x, y = wave.y, kind = "strike", reach = 40, untilTick = tick + 3 * 3600,
                weakSite = wave.target, epoch = wave.epoch}
        end
    end
    ai.waves[wave.id] = nil
    aiBrain.debugPrint(map, "Охват клещами: удар [gps=" .. wave.x .. "," .. wave.y .. "," .. map.surface.name .. "]")
end

-- Only read members when both arms are otherwise ready to launch. A
-- carrier represents its live payload, not the original recruitment roll.
local function groundReady(map,sq)
    local members,g=sq.group.members,sq.goal
    local strength=0
    for i=1,mMin(12,#members) do
        local e=members[i]
        if roles.member(sq,e,false) then
            local p=e.position
            if (p.x-g.x)^2+(p.y-g.y)^2<=64^2 then
                local pack=map.universe.compressedUnits[e.unit_number]
                strength=strength+(pack and pack.count or 1)
                if strength>=3 then return true end
            end
        end
    end
end

-- Called at the dispatch boundary after stagingPair. A holding group can
-- be drawn out of position by combat; its old ready bit is not a quorum.
function heavyTactics.onStageReached(map, squad, group, tick)
    local ai = map.ai
    local wave = ai and ai.waves[squad.waveId]
    if not wave or group ~= squad.group or wave.members[squad.groupNumber] == nil
        or not staging(map, squad, wave) or not aiBrain.heavyActive(map.universe) then
        return false
    end
    wave.members[squad.groupNumber] = true
    wave.rallyUntil = wave.rallyUntil or mMin(wave.untilTick, tick + 3600)
    local squads = map.universe.groupNumberToSquad
    local n = 0
    for groupNumber, ready in pairs(wave.members) do
        local other = squads[groupNumber]
        if ready and staging(map, other, wave) then
            local p, g = other.group.position, other.goal
            if (other==squad or task.waiting(other,g)) and (p.x-g.x)^2+(p.y-g.y)^2 <= g.reach^2 then
                n = n + 1
            else
                wave.members[groupNumber] = false
            end
        end
    end
    if n == 2 and tick < wave.rallyUntil then
        for number in pairs(wave.members) do
            if not groundReady(map,squads[number]) then ai.waves[wave.id]=nil; return false end
        end
        releaseWave(map, ai, wave, tick)
        return false
    end
    squad.goal.holding=true
    task.issue(map, squad, group, {type = defines.command.stop, ticks_to_wait = 120, distraction = defines.distraction.by_enemy}, tick, squad.goal)
    return true
end

function heavyTactics.onWaveSquadEnd(map, ai, squad)
    local wave = ai.waves[squad.waveId]
    if wave and wave.members[squad.groupNumber] ~= nil then ai.waves[wave.id] = nil end
end

heavyTacticsG = heavyTactics
return heavyTactics

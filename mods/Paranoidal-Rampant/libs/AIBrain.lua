-- Reforged Paranoidal: learning layer of the Rampant AI.
--
-- Cheap by design: everything here works on data Rampant already keeps per chunk (pheromones, player turret and
-- building counts) and on a few counters updated by events. No entity searches. Data lives in map.ai (created
-- on first use, so old saves need no migration) and in squad fields.
--
-- What it does:
--  * tactics: every attack squad gets a tactic (assault, flank, probe, feint, raider, sapper, counter-battery and,
--    with heavy models, pincer, ambush, sabotage). A tactic keeps a running value from the outcomes of its squads
--    (kills against losses); tactics are picked by softmax over these values plus faction/state priors, with some
--    exploration, so a tactic the player has learned to beat is dropped and others are tried;
--  * approach memory: losses and kills per approach sector of every 8x8 chunk region of nests; flanking squads go
--    to a waypoint in front of the least lethal / least defended sector first;
--  * targets: weak spots (valuable player chunks with few turrets around) and strongpoints (turret clusters) are
--    kept in small reservoirs updated when Rampant rescans a player chunk;
--  * state planner: an AI state whose squads keep failing is often replaced; a losing streak makes the AI rethink
--    (sooner state change, more exploration), a winning streak makes it press harder;
--  * mutations: nests shift towards factions that resist the damage type killing them.
--
-- Settings: universe.classicAI (rampantFixed--classicBehavior) turns all of it off; universe.heavyAI
-- (rampantFixed--heavyBehavior) enables the heavier tactics in HeavyTactics.lua.

if aiBrainG then
    return aiBrainG
end
local aiBrain = {}

local constants = require("Constants")
local mapUtils = require("MapUtils")
local chunkQueue = require("ChunkQueue")
local field = require("FieldTactics")
local fronts = require("FrontTargets")
aiBrain.field = field
aiBrain.colony = field.colony
aiBrain.life = require('ColonyLife')
aiBrain.intel = require('FrontIntel')
aiBrain.operations = require('FrontOperations')
local strategy = require('FrontStrategy')
aiBrain.roles = require('FrontRoles')
aiBrain.ordinaryOpportunity = require("MovementUtils").ordinaryOpportunity
local chunkPropertyUtils = require("ChunkPropertyUtils")

local BASE_DETECTION_PHEROMONE = constants.BASE_DETECTION_PHEROMONE
local MAX_DETECTION = constants.MAX_BASE_DETECTION_PHEROMONES_IN_CHUNK
local CHUNK_SIZE = constants.CHUNK_SIZE

local AI_STATE_AGGRESSIVE = constants.AI_STATE_AGGRESSIVE
local AI_STATE_RAIDING = constants.AI_STATE_RAIDING
local AI_STATE_SIEGE = constants.AI_STATE_SIEGE
local AI_STATE_ONSLAUGHT = constants.AI_STATE_ONSLAUGHT

local getChunkByXY = mapUtils.getChunkByXY
local getPlayerTurretCount = chunkPropertyUtils.getPlayerTurretCount
local getPathRating = chunkPropertyUtils.getPathRating

local mRandom = math.random
local mExp = math.exp
local mMin = math.min
local mMax = math.max
local mFloor = math.floor
local mAbs = math.abs
local mSqrt = math.sqrt

aiBrain.BEHAVIOR_VERSION = 6

-- optional modules register themselves here (HeavyTactics, FlyerAI)
aiBrain.heavy = nil
aiBrain.flyers = nil

----------------------------------------------------------------------------------------------------------------------
-- settings

-- a game started before these settings existed (mod files replaced while it runs) gets the defaults
local function globalSetting(name, default)
    local setting = settings.global[name]
    if setting == nil then
        return default
    end
    return setting.value
end

function aiBrain.refreshColonySettings(universe)
    -- Both switches are hidden and always on. A map saved with them off must
    -- not stay without the colony layer: do not read the stored values.
    field.colony.configure(universe, true, true)
end

function aiBrain.refreshSettings(universe)
    local oldClassic = universe.classicAI == true
    local oldHeavy = not oldClassic and universe.heavyAI ~= false
    universe.classicAI = globalSetting("rampantFixed--classicBehavior", false)
    universe.heavyAI = globalSetting("rampantFixed--heavyBehavior", true)
    local classic = universe.classicAI
    local heavy = not classic and universe.heavyAI
    aiBrain.refreshColonySettings(universe)
    if oldClassic ~= classic then
        universe.doctrineEpoch = (universe.doctrineEpoch or 0) + 1
        universe.frontRevision = (universe.frontRevision or 0) + 1
    end
    if oldHeavy ~= heavy then universe.heavyEpoch = (universe.heavyEpoch or 0) + 1 end
    if oldClassic ~= classic or oldHeavy ~= heavy then
        -- Settings events only. Do not scan a map or carry pending sorties
        -- across an interval when the doctrine was inactive.
        for _, map in pairs(universe.maps or {}) do
            if oldClassic ~= classic then
                if map.objectiveRaid then map.objectiveRaid.done = true end
                map.objectiveRaid, map.fieldBreach = nil, nil
                if map.ai then map.ai.followUps, map.ai.waves = {}, {} end
            elseif oldHeavy and map.ai then
                map.ai.waves = {}
            end
            if oldHeavy ~= heavy then map.trainHeatIndex = nil end
        end
    end
    -- runtime settings read on hot paths elsewhere
    universe.settlementsProbability = settings.global["rampantFixed--settlementsProbability"].value
    universe.allowDaytimePlayerHunting = settings.global["rampantFixed--allowDaytimePlayerHunting"].value
    universe.vengenceProbabilityPercent = settings.global["rampantFixed--vengenceProbabilityPercent"].value
    universe.aiBehaviorVersion = aiBrain.BEHAVIOR_VERSION
end

-- nil (before the first refresh) counts as the default: new behaviour on, heavy models on
local function brainActive(universe)
    return universe.classicAI ~= true
end
aiBrain.active = brainActive

local function heavyActive(universe)
    return (universe.heavyAI ~= false) and (universe.classicAI ~= true)
end
aiBrain.heavyActive = heavyActive

-- heavy scripts that existed before (underground attacks, enrage, bridgeheads) stay controlled by the heavy
-- setting also in classic mode
function aiBrain.heavyScriptsAllowed(universe)
    return universe.heavyAI ~= false
end

local chatNames = require("ChatNames")

local function debugPrint(map, text)
    if map.universe.printAIStateChanges then
        game.print(map.surface.name .. ": [ИИ] " .. text)
    end
end
aiBrain.debugPrint = debugPrint

----------------------------------------------------------------------------------------------------------------------
-- per map data

function aiBrain.getMapAI(map)
    local ai = map.ai
    if not ai then
        ai = {
            tactics = {},       -- [tactic] = {v = value 0..1, n = samples, t = last tick}
            states = {},        -- [AI state] = same
            flight = {},        -- [flight kind] = same
            regions = {},       -- [region key] = approach memory
            dmg = {},           -- [damage type] = enemy units killed by it
            dmgTotal = 0,
            weak = {},          -- weak spot reservoir
            strong = {},        -- strongpoint reservoir
            infra = {},         -- infrastructure reservoir (heavy)
            heat = {},          -- [chunk] = {v, t} player/train presence (heavy)
            heatTop = {},       -- hottest chunks (heavy)
            artillery = {},     -- recent artillery positions
            followUps = {},     -- delayed main strikes of probe/feint tactics
            waves = {},         -- pincer waves (heavy)
            nextWaveId = 1,
            failStreak = 0,
            winStreak = 0,
            exploreUntil = 0,
            pressUntil = 0,
            nextFlightTick = 0,
            escortUntil = 0,
            outcomes = 0,
            lastTactic = nil
        }
        map.ai = ai
    end
    return ai
end
local getMapAI = aiBrain.getMapAI

local function chunkIsLive(map, chunk)
    local xChunks = map[chunk.x]
    return xChunks and (xChunks[chunk.y] == chunk)
end
aiBrain.chunkIsLive = chunkIsLive

----------------------------------------------------------------------------------------------------------------------
-- geometry: 8 sectors around a point, 1 = north, clockwise (map y grows southwards)

local SECTOR_VECTORS = {
    {0, -1}, {0.7071, -0.7071}, {1, 0}, {0.7071, 0.7071},
    {0, 1}, {-0.7071, 0.7071}, {-1, 0}, {-0.7071, -0.7071}
}
aiBrain.SECTOR_VECTORS = SECTOR_VECTORS

local function sectorOf(dx, dy)
    local ax = mAbs(dx)
    local ay = mAbs(dy)
    if ax > 2.4142 * ay then
        return (dx > 0) and 3 or 7
    elseif ay > 2.4142 * ax then
        return (dy > 0) and 5 or 1
    elseif dx > 0 then
        return (dy > 0) and 4 or 2
    else
        return (dy > 0) and 6 or 8
    end
end
aiBrain.sectorOf = sectorOf

local function sectorDistance(a, b)
    local d = mAbs(a - b)
    if d > 4 then
        d = 8 - d
    end
    return d
end
aiBrain.sectorDistance = sectorDistance

local function distance(x1, y1, x2, y2)
    local dx = x1 - x2
    local dy = y1 - y2
    return mSqrt(dx * dx + dy * dy)
end
aiBrain.distance = distance

-- player turrets in the 3x3 chunks around a chunk
local function turretsAround(map, chunk)
    local x = chunk.x
    local y = chunk.y
    local counts = map.chunkToPlayerTurrets
    local total = 0
    for dx = -CHUNK_SIZE, CHUNK_SIZE, CHUNK_SIZE do
        local xChunks = map[x + dx]
        if xChunks then
            for dy = -CHUNK_SIZE, CHUNK_SIZE, CHUNK_SIZE do
                local c = xChunks[y + dy]
                if c then
                    total = total + (counts[c] or 0)
                end
            end
        end
    end
    return total
end
aiBrain.turretsAround = turretsAround

-- Counts from setPlayerTurretCount are positive or absent. Boolean users can
-- stop at the first defended chunk without totalling the remaining counts.
function aiBrain.hasTurretsAround(map, chunk)
    local x, y = chunk.x, chunk.y
    local counts = map.chunkToPlayerTurrets
    for dx = -CHUNK_SIZE, CHUNK_SIZE, CHUNK_SIZE do
        local column = map[x + dx]
        if column then
            for dy = -CHUNK_SIZE, CHUNK_SIZE, CHUNK_SIZE do
                if (counts[column[y + dy]] or 0) > 0 then return true end
            end
        end
    end
    return false
end

----------------------------------------------------------------------------------------------------------------------
-- running values

-- Each outcome moves its record towards the reward (recent outcomes weigh most) and lets the other records forget a
-- little: old verdicts fade towards neutral, so a tactic dropped long ago is tried again once the defence changes.
local FORGET_RATE = 0.03
local NEUTRAL_VALUE = 0.45

-- Use the same prior both to choose and to learn. Keep the actual battle
-- count for reports; an old sample must not regain its weight on the next hit.
local function estimate(record, tick)
    local age = tick - (record.t or 0)
    local weight = record.weight or mMin(8,record.n)
    if age <= 72000 then return record.v, weight end
    local confidence = mMax(0, (216000-age)/144000)
    return 0.5 + confidence*(record.v-0.5), weight*confidence
end

-- Groups in one engagement can finish interleaved with other fronts. Keep
-- only the last four independent votes (the strategy threshold). A vote's
-- remaining share lets us correct its mean without replaying later fights.
local function discountVotes(record,factor)
    local votes=record.votes
    if not votes then return end
    for i=1,#votes do votes[i].share=votes[i].share*factor end
end

local function updateValue(records, key, reward, tick, fight, origin)
    local record = records[key]
    if not record then
        record = {v = 0.5, n = 0, t = tick}
        records[key] = record
    end
    local votes=record.votes
    -- One battle by the time of contact, as in newBattle: a long retreat is not a second one.
    local at=fight and (fight.began or fight.tick) or tick
    if fight and votes then
        for i=#votes,1,-1 do
            local vote=votes[i]
            if math.abs(at-(vote.at or vote.tick))<1800 and vote.epoch==fight.epoch and vote.order==fight.order
                and (fight.x-vote.x)^2+(fight.y-vote.y)^2<=96^2 then
                local correction=(reward-vote.mean)/(vote.count+1)
                vote.mean,vote.count=vote.mean+correction,vote.count+1
                record.v,record.n=record.v+vote.share*correction,record.n+1
                return record,false
            end
        end
    end
    local prior, weight = estimate(record,tick)
    local alpha = mMax(0.25, 1 / (weight + 1))
    record.v = prior + alpha * (reward - prior)
    record.weight, record.n = mMin(8,weight+1), record.n+1
    record.t,record.origin=tick,origin
    if fight then
        votes=votes or {}
        if #votes==4 then table.remove(votes,1) end
        discountVotes(record,1-alpha)
        votes[#votes+1]={x=fight.x,y=fight.y,epoch=fight.epoch,order=fight.order,tick=tick,at=at,share=alpha,mean=reward,count=1}
        record.votes=votes
    else
        record.votes=nil
    end
    for otherKey, other in pairs(records) do
        if otherKey ~= key then
            other.v = other.v + FORGET_RATE * (NEUTRAL_VALUE - other.v)
            discountVotes(other,1-FORGET_RATE)
        end
    end
    return record,true
end
aiBrain.updateValue = updateValue

local function valueOf(records, key, tick)
    local record = records[key]
    if not record then
        return 0.5, 0
    end
    return estimate(record,tick)
end
aiBrain.valueOf = valueOf

-- softmax pick over parallel arrays names/scores (count entries); returns the picked name
local function softmaxPick(names, scores, count, temperature, epsilon)
    if count == 0 then
        return nil
    end
    if count == 1 then
        return names[1]
    end
    if mRandom() < epsilon then
        return names[mRandom(count)]
    end
    local best = scores[1]
    for i = 2, count do
        if scores[i] > best then
            best = scores[i]
        end
    end
    local total = 0
    for i = 1, count do
        local w = mExp((scores[i] - best) / temperature)
        scores[i] = w
        total = total + w
    end
    local roll = mRandom() * total
    for i = 1, count do
        roll = roll - scores[i]
        if roll <= 0 then
            return names[i]
        end
    end
    return names[count]
end
aiBrain.softmaxPick = softmaxPick

-- A cheap proxy for damage, not a claim about a factory's actual downtime.
-- Raw kills still drive bridgeheads, reports, etc. An attributed mission
-- success earns full yield, but always pays the same casualty cost.
local killCredits = {
    container = 0.25, ["transport-belt"] = 0.25, ["underground-belt"] = 0.25,
    lamp = 0.25, pipe = 0.25, ["pipe-to-ground"] = 0.25, ["electric-pole"] = 0.25,
    ["assembling-machine"] = 2, ["mining-drill"] = 2, ["train-stop"] = 2,
    lab = 3, roboport = 3, generator = 3, reactor = 5, ["rocket-silo"] = 6
}
local function squadReward(kills, losses, size, credit, objective, assigned)
    local lossRatio = mMin(1, losses / mMax(1, size))
    if kills > 0 then
        local yield = objective and 1 or mMin(assigned and 0.5 or 1, (credit or kills) / (3 + size * 0.1))
        return 0.55 * yield + 0.45 * (1 - lossRatio), lossRatio, yield
    end
    return 0.25 * (1 - lossRatio), lossRatio, 0
end
aiBrain.squadReward = squadReward

----------------------------------------------------------------------------------------------------------------------
-- approach memory per 8x8 chunk region of nests

local REGION_SIZE, REGION_LIMIT = 256, 256
local FRESH, FORGET, WALL = 7200, 36000, 36000
local EMPTY_REGION = {n={0,0,0,0,0,0,0,0}}

local function regionKey(x, y)
    return (mFloor(x / REGION_SIZE) + 50000) * 100000 + (mFloor(y / REGION_SIZE) + 50000)
end

-- Bounded history. Import old, unindexed saves on demand, never enumerate
-- the map at load. Empty approach searches need no permanent entry.
local function getRegion(ai, x, y, readOnly)
    local key = regionKey(x, y)
    if not ai.regionSlots then
        if next(ai.regions) then
            ai.oldRegions,ai.oldUntil,ai.regions=ai.regions,game.tick+FORGET,{}
        end
        ai.regionSlots,ai.regionNext={},1
    end
    if ai.oldRegions and game.tick>=ai.oldUntil then ai.oldRegions,ai.oldUntil=nil,nil end
    local region=ai.regions[key]
    if region then return region,key end
    if ai.oldRegions then
        region=ai.oldRegions[key]
        ai.oldRegions[key]=nil
        if region then region.legacyUntil=ai.oldUntil end
    end
    if readOnly and not region then return EMPTY_REGION,key end
    local slot=ai.regionNext
    local old=ai.regionSlots[slot]
    if old then ai.regions[old]=nil end
    ai.regionSlots[slot],ai.regionNext=key,slot%REGION_LIMIT+1
    if not region then
        region = {
            launchFrame = true,
            cx = mFloor(x / REGION_SIZE) * REGION_SIZE + REGION_SIZE * 0.5,
            cy = mFloor(y / REGION_SIZE) * REGION_SIZE + REGION_SIZE * 0.5,
            l = {0, 0, 0, 0, 0, 0, 0, 0},   -- lethality: share of the squad lost
            y = {0, 0, 0, 0, 0, 0, 0, 0},   -- yield: kills relative to the squad
            n = {0, 0, 0, 0, 0, 0, 0, 0},   -- samples
            dist = nil                      -- typical distance from the nests to the fighting
        }
    elseif not region.launchFrame then
        -- Old samples have a known regional reference point but no individual
        -- launch points. Use them only in that frame, as a weak prior.
        region.regionalPrior = {l = region.l, y = region.y, n = region.n, untilTick=ai.oldUntil}
        region.l, region.y, region.n = {0,0,0,0,0,0,0,0}, {0,0,0,0,0,0,0,0}, {0,0,0,0,0,0,0,0}
        region.launchFrame = true
    end
    ai.regions[key]=region
    return region, key
end
aiBrain.getRegion = getRegion

-- Time, not the number of fights on the other side of the map, erodes a
-- bearing. Keep old undated samples as a weak prior, not a permanent ban.
local function confidence(region, sector, tick, epoch)
    local t = region.seen and region.seen[sector]
    if not t then return tick<(region.legacyUntil or 0) and 0.25 or 0 end
    if region.epoch ~= epoch then return 0 end
    return mMin(1, mMax(0, (FORGET-(tick-t))/(FORGET-FRESH)))
end

-- Walls are remembered by the district: this launch region and the eight
-- around it. With p: any wall at that point; without: a confirmed one.
local function stalled(ai, key, tick, epoch, p)
    local function known(k)
        local r = ai.regions[k]
        local w = r and r.epoch == epoch and r.wall
        if w and not w.broken and tick-w.tick < WALL
            and ((p and (p.x-w.x)^2+(p.y-w.y)^2 <= 96^2) or (not p and w.repeated)) then return w end
    end
    local best = known(key)
    if best then return best end
    for dx=-1,1 do
        for dy=-1,1 do
            local w = known(key+dx*100000+dy)
            if w and (not best or w.tick > best.tick) then best = w end
        end
    end
    return best
end

-- The place where a whole wave disappeared is a question for the scouts of
-- the district, not only for the launch region. Two looks close it.
local function vanished(ai, key, tick, epoch)
    local best
    for dx=-1,1 do
        for dy=-1,1 do
            local r = ai.regions[key+dx*100000+dy]
            local v = r and r.lost
            if v and v.x and v.epoch==epoch and tick-v.tick<WALL and (v.asked or 0)<2
                and (not best or v.tick>best.tick) then best = v end
        end
    end
    return best
end

local function sectorScore(region, sector, chunk, tick, epoch)
    if region.n[sector] == 0 then
        local prior = region.regionalPrior
        if prior and tick<(prior.untilTick or 0) then
            local dx, dy = chunk.x + 16 - region.cx, chunk.y + 16 - region.cy
            if dx ~= 0 or dy ~= 0 then
                local old = sectorOf(dx, dy)
                if prior.n[old] > 0 then return 0.15 + 0.25 * (prior.y[old] - prior.l[old]) end
            end
        end
        return 0.15     -- optimistic: untested approaches are worth a look
    end
    return 0.15 + confidence(region, sector, tick, epoch) * (region.y[sector] - region.l[sector] - 0.15)
end

-- Only the first fight away from home describes this approach. A later
-- regroup, distant factory kill or retreat still affects the overall reward,
-- not the direction that led into the first fight. No entity is retained.
local emplacement={['ammo-turret']=true, ['electric-turret']=true, ['fluid-turret']=true, turret=true}
local function contact(squad, p, tick, credit, cause)
    if not squad.learn or not squad.originX or not squad.onTheWay or squad.flight or squad.retreated or squad.undergoundAttack then return end
    local a = squad.firstFight
    if not a then
        if (credit and credit<1) or (p.x-squad.originX)^2+(p.y-squad.originY)^2 <= 64^2 then return end
        a = {x=p.x, y=p.y, epoch=squad.map.universe.frontRevision, order=squad.map.orderEpoch,
            began=tick, size=mMax(1,squad.startSize or 1), lost=0, credit=0}
        squad.firstFight = a
    elseif (p.x-a.x)^2+(p.y-a.y)^2 > 96^2 then return end
    a.tick = tick
    if credit then a.credit = a.credit + credit; return end
    a.lost = a.lost + 1
    -- Attrition is a route cost. It is not by itself evidence for a wall:
    -- artillery, a passing player or an unattributed death cannot certify one.
    if cause and cause.valid and emplacement[cause.type] and cause.surface==squad.map.surface
        and squad.map.universe.activePlayerForceSet[cause.force.name] then
        local q=cause.position
        if (q.x-p.x)^2+(q.y-p.y)^2<=64^2 then a.fixed=(a.fixed or 0)+1 end
    end
end

local function updateRegion(region, squad, a, tick)
    local epoch = a.epoch
    if epoch ~= squad.map.universe.frontRevision or tick-a.tick >= FORGET then return end
    if region.epoch ~= epoch then
        region.epoch, region.wall, region.seen, region.regionalPrior = epoch, nil, nil, nil
        region.dist,region.last=nil,nil
        for i=1,8 do region.n[i] = 0 end
    end
    local sector = sectorOf(a.x-squad.originX, a.y-squad.originY)
    local seen = region.seen or {}
    if seen[sector] and seen[sector] > a.tick then return end
    local lossRatio, yield = mMin(1,a.lost/a.size), mMin(1,a.credit/(3+a.size*0.1))
    local n = mMin(8,region.n[sector])*confidence(region,sector,a.tick,epoch)
    local alpha = mMax(0.25, 1 / (n + 1))
    region.l[sector] = region.l[sector] + alpha * (lossRatio - region.l[sector])
    region.y[sector] = region.y[sector] + alpha * (yield - region.y[sector])
    region.n[sector] = mMin(8, n + 1)
    seen[sector], region.seen = a.tick, seen
    local d = distance(squad.originX, squad.originY, a.x, a.y)
    if d < 1600 and (not region.last or region.last <= a.tick) then
        region.dist = region.last and a.tick-region.last < FORGET and region.dist*0.7+d*0.3 or d
        region.last = a.tick
    end
    -- One local deadlock per launch region. Only two independently paid
    -- attacks against the same position justify changing the next doctrine.
    local w = region.wall
    if w and a.tick < w.tick then return end
    w = stalled(getMapAI(squad.map), regionKey(squad.originX,squad.originY), a.tick, epoch, a)
    local same = w ~= nil
    if same and yield >= 0.5 and lossRatio < 0.45 then
        w.broken = true
    elseif not squad.support and a.size >= 6 and lossRatio >= 0.45 and yield < 0.2 and (a.fixed or 0)*3>=a.size then
        region.wall = {x=a.x, y=a.y, tick=a.tick, group=squad.groupNumber,
            repeated=same and (w.repeated or w.group ~= squad.groupNumber)}
    end
end

-- Keep one failed ground approach per launch region, separate from combat.
-- Two independent groups must stall near the same obstacle. Neither an
-- unregistered tile nor a changed pass scan can veto a future assignment.
local function obstruction(map,region,c,tick)
    local e=region and region.obstruction
    if e and e.target==c and tick<e.retry and e.epoch==map.universe.frontRevision and e.order==map.orderEpoch
        and e.revision==c.passRevision and e.viaRevision==e.via.passRevision and chunkIsLive(map,e.via) then return e end
end

function aiBrain.failedApproach(map,sq,goal,via,tick)
    if not sq.learn or not sq.originX or sq.flight or sq.retreated or sq.external or not (sq.onTheWay or sq.gathered)
        or goal.operation or goal.colonyRecord or goal.courier or goal.relief or goal.receipt
        or via==-1 or not chunkIsLive(map,via) then return end
    local c=goal.targetChunk or goal.weakSite or goal.strongSite or goal.rearSite or goal.approachSite
        or (goal.probeRoute and goal.probeRoute.tile)
    if not c or not chunkIsLive(map,c) then return end
    local region=getRegion(getMapAI(map),sq.originX,sq.originY)
    local old=obstruction(map,region,c,tick)
    if old and (old.group==sq.groupNumber or old.repeated) then return end
    local repeatFailure=old and (via.x-old.via.x)^2+(via.y-old.via.y)^2<=64^2
    region.obstruction={target=c,revision=c.passRevision,via=via,viaRevision=via.passRevision,
        group=sq.groupNumber,epoch=map.universe.frontRevision,order=map.orderEpoch,
        repeated=repeatFailure,retry=tick+(repeatFailure and 5400 or 3600)}
end

local function blocked(map,region,c,tick)
    local e=obstruction(map,region,c,tick)
    return e and e.repeated
end

-- A later ground witness from the same origin can disprove a blockage.
-- No extra spatial search on the common path without a recorded refusal.
local function passed(map,sq,p,tick)
    local ai=map.ai
    local region=ai and sq.originX and ai.regions[regionKey(sq.originX,sq.originY)]
    local e=region and region.obstruction
    if e and tick<e.retry and (e.target.x+16-p.x)^2+(e.target.y+16-p.y)^2<=24^2 then
        region.obstruction=nil
    end
end

-- Waypoint in front of the player defence seen from the chunk. mode:
--  "best"      least lethal / least defended sector (learned), unknown sectors are tried
--  "explore"   least tested sector
--  "strongest" most defended sector with a credible opposite approach (feints)
--  "opposite"  away from refSector
-- Returns goal position {x, y} and its sector, or nil.
local APPROACH_RADII = {0.75, 1.0, 1.3}
local candidateChunks = {}
local candidateSectors = {}
local candidateScores = {}
function aiBrain.pickApproach(map, chunk, mode, refSector, excludeSector)
    local ai = getMapAI(map)
    local ox = chunk.x + 16
    local oy = chunk.y + 16
    local region = getRegion(ai, ox, oy, true)
    local tick, epoch = game.tick, map.universe.frontRevision
    local fresh = region.epoch == epoch and ((region.last and tick-region.last < FORGET) or tick<(region.legacyUntil or 0))
    local baseDistance = mMin(mMax(fresh and region.dist or 256, 128), 640)
    local open = mode=='strongest' and {}
    local lost = mode=='explore' and vanished(ai, regionKey(ox,oy), tick, epoch)
    local lostSector = lost and sectorOf(lost.x-ox, lost.y-oy)
    local count = 0
    for r = 1, #APPROACH_RADII do
        local d = baseDistance * APPROACH_RADII[r]
        for s = 1, 8 do
            if s ~= excludeSector and (mode ~= "opposite" or (refSector and sectorDistance(s,refSector)>=3)) then
                local vector = SECTOR_VECTORS[s]
                local x = mFloor((ox + vector[1] * d) / CHUNK_SIZE) * CHUNK_SIZE
                local y = mFloor((oy + vector[2] * d) / CHUNK_SIZE) * CHUNK_SIZE
                local c = getChunkByXY(map, x, y)
                if c ~= -1 and c.terrainPass~=constants.CHUNK_IMPASSABLE and not blocked(map,region,c,tick) then
                    local detection = c[BASE_DETECTION_PHEROMONE]
                    if (detection > 0) and (detection < MAX_DETECTION * 0.97) then
                        local danger = turretsAround(map, c)
                        local score
                        if mode == "explore" then
                            score = -mMin(8,region.n[s]) * confidence(region,s,tick,epoch) * 0.2 - danger * 0.05 + mRandom() * 0.2
                            -- Look first where a whole wave vanished.
                            if lostSector==s then score=score+1 end
                        elseif mode == "strongest" then
                            if danger<=2 then open[s]=true end
                            score = danger * 0.1 + mRandom() * 0.05
                        elseif mode == "opposite" then
                            score = -sectorDistance(s, ((refSector or 1) + 3) % 8 + 1) * 0.3
                                + sectorScore(region, s, c, tick, epoch) * 0.5 - danger * 0.05 + mRandom() * 0.1
                        else
                            score = sectorScore(region, s, c, tick, epoch) - danger * 0.08 + mRandom() * 0.1
                        end
                        -- A mobile response on one side says nothing about
                        -- fixed guns on the other. Do not follow into a bastion.
                        if mode ~= 'opposite' or danger <= 2 then
                            if detection >= MAX_DETECTION*0.55 and detection <= MAX_DETECTION*0.92 then
                                score=score+0.1
                            end
                            count = count + 1
                            candidateChunks[count],candidateSectors[count],candidateScores[count]=c,s,score
                        end
                    end
                end
            end
        end
    end
    if count == 0 then
        return nil
    end
    -- The same 24 samples must offer a possible payoff *before* paying for
    -- a diversion. Don't promise the lane: it is reselected on a real reply.
    local bestIndex
    for i=1,count do
        local s=candidateSectors[i]
        if (not open or open[(s+2)%8+1] or open[(s+3)%8+1] or open[(s+4)%8+1])
            and (not bestIndex or candidateScores[i]>candidateScores[bestIndex]) then bestIndex=i end
    end
    if not bestIndex then return end
    if lost and candidateSectors[bestIndex]==lostSector then lost.asked=(lost.asked or 0)+1 end
    local c = candidateChunks[bestIndex]
    return {x = c.x + 16, y = c.y + 16, approachSite=c, approachRevision=c.passRevision, epoch=epoch}, candidateSectors[bestIndex]
end

----------------------------------------------------------------------------------------------------------------------
-- target reservoirs, updated from chunkUtils.scorePlayerBuildings

local WEAK_SIZE = 16
local STRONG_SIZE = 8
local WEAK_MIN_VALUE = 500

local function reservoirFind(list, chunk)
    for i = 1, #list do
        if list[i].chunk == chunk then
            return i
        end
    end
end

local function reservoirRemove(list, i)
    local last = #list
    list[i] = list[last]
    list[last] = nil
end

-- keeps the best entries by score; entry fields are refreshed in place
local function reservoirOffer(list, size, chunk, score, tick, turrets, shore)
    local i = reservoirFind(list, chunk)
    if i then
        local entry = list[i]
        entry.score = score
        entry.tick = tick
        entry.turrets = turrets
        entry.shore = shore
        return
    end
    if #list < size then
        list[#list + 1] = {chunk = chunk, score = score, tick = tick, turrets = turrets, shore = shore}
        return
    end
    local minIndex = 1
    for k = 2, #list do
        if list[k].score < list[minIndex].score then
            minIndex = k
        end
    end
    if list[minIndex].score < score then
        list[minIndex] = {chunk = chunk, score = score, tick = tick, turrets = turrets, shore = shore}
    end
end
aiBrain.reservoirOffer = reservoirOffer
aiBrain.reservoirFind = reservoirFind
aiBrain.reservoirRemove = reservoirRemove

-- water or unscanned land next to the chunk: flyers can come from there
local function isShore(map, chunk)
    local x = chunk.x
    local y = chunk.y
    for dx = -CHUNK_SIZE, CHUNK_SIZE, CHUNK_SIZE do
        local xChunks = map[x + dx]
        for dy = -CHUNK_SIZE, CHUNK_SIZE, CHUNK_SIZE do
            if (dx ~= 0) or (dy ~= 0) then
                local c = xChunks and xChunks[y + dy]
                if (not c) or (getPathRating(map, c) < 0.6) then
                    return true
                end
            end
        end
    end
    return false
end
aiBrain.isShore = isShore

function aiBrain.onPlayerChunkScored(map, chunk, baseValue, turretCount, empty)
    local universe = map.universe
    if not brainActive(universe) then
        return
    end
    local ai = getMapAI(map)
    local tick = game.tick
    local turrets = turretsAround(map, chunk)
    fronts.defence(chunk, turrets)
    -- weak spots: valuable and barely defended
    if (baseValue >= WEAK_MIN_VALUE) and (turrets <= 2) then
        local shore = isShore(map, chunk)
        -- shore spots score a bit higher so that flights keep some targets reachable over water
        local score = baseValue / (1 + 2 * turrets) * (shore and 1.15 or 1)
        reservoirOffer(ai.weak, WEAK_SIZE, chunk, score, tick, turrets, shore)
        fronts.observe(map, chunk, score, shore, tick)
    else
        fronts.observe(map, chunk, nil, nil, tick)
        local i = reservoirFind(ai.weak, chunk)
        if i then
            reservoirRemove(ai.weak, i)
        end
    end
    -- strongpoints: turret clusters
    if turretCount >= 2 and turrets >= 4 then
        reservoirOffer(ai.strong, STRONG_SIZE, chunk, turrets, tick, turrets, false)
    else
        local i = reservoirFind(ai.strong, chunk)
        if i then
            reservoirRemove(ai.strong, i)
        end
    end
    if aiBrain.heavy and heavyActive(universe) then
        aiBrain.heavy.onPlayerChunkScored(map, ai, chunk, turrets, tick, empty)
    end
end

-- Fill the reservoirs from the live queue, without a snapshot or an
-- unbounded iterator over every surface. New/scanned chunks score themselves.
function aiBrain.seedTargets(universe)
    if not brainActive(universe) then return end
    local maps = universe.maps
    local id = universe.seedMapCursor
    if id and not maps[id] then id = nil end
    local budget = 100
    local first
    for _ = 1, 8 do
        local map
        id, map = next(maps, id)
        if not id then id, map = next(maps) end
        if not id or id == first then break end
        first = first or id
        universe.seedMapCursor = id
        if not map.suspended and not map.indexing then
            local ai = map.ai or (next(map.chunkToPlayerBase) and getMapAI(map))
            if ai and (not ai.seeded or not ai.frontSeeded) then
                if not ai.frontSeeded then
                    ai.frontSeeded = true
                    ai.seeded = nil
                    map.seedTargetIndex = 1
                end
                ai.seedList, ai.seedIndex = nil, nil -- legacy temporary snapshot only
                local index = map.seedTargetIndex or 1
                local n = #map.processQueue
                local count = mMin(25, budget, n - index + 1)
                local area = universe.area
                for i = index, index + count - 1 do
                    local chunk = chunkQueue.get(map, i)
                    local value = chunk and map.chunkToPlayerBase[chunk]
                    if value then
                        area[1][1], area[1][2] = chunk.x, chunk.y
                        area[2][1], area[2][2] = chunk.x + CHUNK_SIZE, chunk.y + CHUNK_SIZE
                        aiBrain.onPlayerChunkScored(map, chunk, value, getPlayerTurretCount(map, chunk))
                    end
                end
                map.seedTargetIndex = index + count
                ai.seeded = map.seedTargetIndex > n
                budget = budget - count
                if budget <= 0 then break end
            end
        end
    end
end

-- best reservoir entry for a squad at x, y within maxDistance; scorer(entry, distance, map) -> score or nil
local function pickFromReservoir(map, list, x, y, maxDistance, scorer)
    local region = map.ai and map.ai.regions[regionKey(x,y)]
    local bestEntry
    local bestScore
    local i = 1
    while i <= #list do
        local entry = list[i]
        local chunk = entry.chunk
        if not chunkIsLive(map, chunk) then
            reservoirRemove(list, i)
        else
            local d = distance(x, y, chunk.x + 16, chunk.y + 16)
            if d <= maxDistance and not blocked(map, region, chunk, game.tick) then
                local score = scorer(entry, d, map)
                if score and ((not bestScore) or (score > bestScore)) then
                    bestScore = score
                    bestEntry = entry
                end
            end
            i = i + 1
        end
    end
    return bestEntry
end
aiBrain.pickFromReservoir = pickFromReservoir

-- The strength of the guns at a site as a squad has seen it on the spot. It is
-- never measured from afar; new or lost guns there make the memory void.
local COVER_MEMORY = 36000
function aiBrain.noteCover(chunk, cover, tick)
    if not chunk or chunk == -1 then return end
    chunk.seenCover, chunk.seenCoverAt, chunk.seenCoverRevision = cover, tick, chunk.frontDefenceRevision or 0
end

function aiBrain.seenCover(chunk, tick)
    if chunk.seenCover and tick - chunk.seenCoverAt < COVER_MEMORY
        and chunk.seenCoverRevision == (chunk.frontDefenceRevision or 0) then return chunk.seenCover end
end

-- Too few units left (both echelons) for guns of this strength? Troops that
-- never retreat do not ask.
function aiBrain.outgunned(sq, cover, perGun)
    if cover <= 2 or not sq.startSize or not sq.retreatAt or sq.kamikaze or sq.rabid or sq.external then return false end
    local bodies = sq.startSize - (sq.losses or 0) + mMax(0, (sq.rearSize or 0) - (sq.rearLosses or 0))
    return bodies < cover * perGun
end

-- Coordinates alone do not preserve an opportunity. Use the same threshold
-- at selection and on a delayed approach, including a dismantled decoy.
function aiBrain.exposed(map, chunk, epoch)
    if epoch ~= map.universe.frontRevision or not chunk or not chunkIsLive(map, chunk) then return end
    local value = map.chunkToPlayerBase[chunk]
    if not value or value < WEAK_MIN_VALUE then return end
    local turrets = turretsAround(map, chunk)
    fronts.defence(chunk, turrets)
    if turrets <= 2 then return value, turrets end
end

local function liveWeakScore(entry, map)
    local baseValue, turrets = aiBrain.exposed(map, entry.chunk, map.universe.frontRevision)
    if not baseValue then return nil end
    entry.turrets = turrets
    local guns = aiBrain.seenCover(entry.chunk, game.tick) or turrets
    return baseValue / (1 + 2 * guns) * (entry.shore and 1.15 or 1)
end
aiBrain.liveWeakScore = liveWeakScore

local function strongScorer(entry, d, map)
    if getPlayerTurretCount(map, entry.chunk) < 2 then return nil end
    local turrets = turretsAround(map, entry.chunk)
    if turrets < 4 then return nil end
    return turrets / (1 + d / 480) * (0.8 + mRandom() * 0.4)
end

local RAID_RANGE = 26 * CHUNK_SIZE
local SAPPER_RANGE = 22 * CHUNK_SIZE
local COUNTER_BATTERY_RANGE = 45 * CHUNK_SIZE
local ARTILLERY_MEMORY = 15 * 3600

function aiBrain.weakCandidates(map, x, y, range, excluded, flight, tick)
    local picks = fronts.candidates(map, x, y, range, excluded)
    local region = not flight and map.ai and map.ai.regions[regionKey(x,y)]
    local wall=not flight and map.ai and stalled(map.ai,regionKey(x,y),tick,map.universe.frontRevision)
    local kept = 0
    for i = 1, #picks do
        local pick = picks[i]
        local value = not blocked(map,region,pick.chunk,tick) and liveWeakScore(pick.entry, map)
        if value then
            -- Compare actual alternatives. A distant, nearly worthless lure
            -- must not erase every other site after two failed approaches.
            local penalty = field.frontPenalty(map, x, y, pick.chunk, flight, pick.entry.turrets, tick)
            -- An apparently exposed factory can be just behind the killing
            -- zone. Use the worse of the two observations, not both costs.
            if wall and (pick.chunk.x+16-wall.x)^2+(pick.chunk.y+16-wall.y)^2<=96^2 then
                penalty=mMin(penalty,0.4)
            end
            if not flight and field.incoming(map,pick.chunk,false,tick) then penalty=penalty*0.3 end
            pick.value = value * penalty
            kept = kept + 1
            picks[kept] = pick
        end
    end
    for i = kept + 1, #picks do picks[i] = nil end
    return picks
end

function aiBrain.pickWeakTarget(map, x, y, maxDistance)
    local best, top
    for _, pick in ipairs(aiBrain.weakCandidates(map, x, y, maxDistance or RAID_RANGE, nil, false, game.tick)) do
        local score = pick.value / (1 + pick.distance / 320) * (0.75 + mRandom() * 0.5)
        if not top or score > top then best, top = pick.entry, score end
    end
    return best
end

function aiBrain.raidGoal(map, entry, tick, exact)
    fronts.used(map, entry)
    local chunk = entry.chunk
    local goal = exact and field.objective(map, chunk, tick, aiBrain.operations.committed)
        or {x = chunk.x + 16, y = chunk.y + 16, kind = "strike", reach = 40}
    goal.targetChunk, goal.epoch = chunk, map.universe.frontRevision
    goal.revision, goal.defence = chunk.passRevision, entry.turrets
    return goal
end

-- One final check per local assignment. The shortlist reserved this slot.
-- squad (optional): a ground squad at the site, weighs the guns against itself.
function aiBrain.recheckRaid(map, goal, squad)
    local c = goal.targetChunk
    if not c then return true end
    if goal.epoch ~= map.universe.frontRevision or not chunkIsLive(map, c) or not map.chunkToPlayerBase[c]
            or (not goal.colonyRecord and map.chunkToPlayerBase[c] < WEAK_MIN_VALUE)
            or (goal.kind == "objective" and not field.targetLive(map,goal)) then return false end
    if goal.checked then return true end
    local defence = turretsAround(map, c)
    fronts.defence(c, defence)
    if defence > 2 then return false end
    if squad and defence > 0 and not goal.colonyRecord and not goal.operation then
        local cover = aiBrain.intel.cover(map, goal)
        aiBrain.noteCover(c, cover, game.tick)
        if aiBrain.outgunned(squad, cover, 3) then
            goal.outgunned = true
            return false
        end
    end
    goal.checked, goal.defence, goal.revision = true, defence, c.passRevision
    goal.defenceRevision = c.frontDefenceRevision
    return true
end

function aiBrain.pickStrongTarget(map, x, y, maxDistance)
    return pickFromReservoir(map, getMapAI(map).strong, x, y, maxDistance or SAPPER_RANGE, strongScorer)
end

----------------------------------------------------------------------------------------------------------------------
-- artillery memory (counter-battery)

local fixedBattery = {['artillery-turret']=true, ['electric-turret']=true, ['ammo-turret']=true,
    ['fluid-turret']=true, turret=true}

function aiBrain.recordArtillery(map, cause, tick)
    local u = map.universe
    if not (cause and cause.valid and cause.surface==map.surface and u.activePlayerForceSet
        and u.activePlayerForceSet[cause.force.name]) then return end
    local position = cause.position
    local list = getMapAI(map).artillery
    local fixed, force = fixedBattery[cause.type] and cause or nil, cause.force.name
    for i = 1, #list do
        local entry = list[i]
        if entry.epoch==u.frontRevision and entry.force==force and entry.fixed==fixed
            and mAbs(entry.x-position.x)<24 and mAbs(entry.y-position.y)<24 then
            -- A single shell can kill dozens. Count salvos, not casualties,
            -- and never track a moving gun between observed firing positions.
            if tick-entry.tick >= (fixed and 7200 or 1800) then
                entry.shots,entry.salvo=1,tick
            elseif tick-entry.salvo >= 60 then
                entry.shots,entry.salvo=mMin(8,entry.shots+1),tick
            end
            entry.tick=tick
            return
        end
    end
    if #list >= 4 then
        local oldest = 1
        for i = 2, #list do
            if list[i].tick < list[oldest].tick then
                oldest = i
            end
        end
        reservoirRemove(list, oldest)
    end
    list[#list + 1] = {x=position.x, y=position.y, tick=tick, salvo=tick, shots=1,
        fixed=fixed, force=force, epoch=u.frontRevision}
end

local function batteryLive(map, entry, tick)
    local u,e = map.universe,entry.fixed
    if entry.epoch~=u.frontRevision or not entry.force or not u.activePlayerForceSet
        or not u.activePlayerForceSet[entry.force] then return false end
    if not e then return entry.shots>=2 and tick-entry.tick<3600 end
    return tick-entry.tick<ARTILLERY_MEMORY and field.validObjective(map,e) and e.force.name==entry.force
        and e.position.x==entry.x and e.position.y==entry.y
end

local function pickArtillery(map, ai, x, y, tick)
    local best
    local bestScore
    for i = 1, #ai.artillery do
        local entry = ai.artillery[i]
        if batteryLive(map,entry,tick) then
            local d = distance(x, y, entry.x, entry.y)
            if d <= COUNTER_BATTERY_RANGE then
                local score = entry.shots / ((1 + d / 320)*(1 + (tick-entry.tick)/3600))
                if (not bestScore) or (score > bestScore) then
                    bestScore = score
                    best = entry
                end
            end
        end
    end
    return best
end

----------------------------------------------------------------------------------------------------------------------
-- damage adaptation of mutations

-- A remote front's thousands of casualties must not drown out repeated
-- attacks on the actual nest. Keep the existing two histograms; no new
-- search for a base. Age on use, never on a map-wide timer.
local DAMAGE_PERIOD = 36000
local function damageFactor(owner,tick,epoch)
    if not owner.damageAt then return 0.25 end -- undated legacy sample
    if owner.damageEpoch~=epoch then return 0 end
    local periods=mFloor((tick-owner.damageAt)/DAMAGE_PERIOD)
    if periods>=4 then return 0 end
    return 0.5^periods
end

local function pressure(owner,histogram,name,amount,limit,tick,epoch)
    local total=owner.dmgTotal or 0
    if not owner.damageAt or owner.damageEpoch~=epoch or tick-owner.damageAt>=DAMAGE_PERIOD or total>=limit then
        local factor=damageFactor(owner,tick,epoch)
        if not owner.damageAt and owner.damagedBy then factor=factor*5 end
        if total>=limit then factor=factor*0.5 end
        total=0
        for kind,n in pairs(histogram) do
            n=mFloor(n*factor)
            histogram[kind]=n>0 and n or nil
            total=total+n
        end
        owner.damageAt,owner.damageEpoch=tick,epoch
    end
    histogram[name]=(histogram[name] or 0)+amount
    owner.dmgTotal=total+amount
end

function aiBrain.recordUnitDamage(map, damageName, tick, squad)
    local epoch=map.universe.frontRevision
    if squad and (squad.external or squad.flight or squad.interrupted or squad.merged or squad.mixedUnits
        or (squad.sourceDiplomacy and squad.sourceDiplomacy~=epoch)
        or (squad.learn and (squad.orderEpoch or 0)~=(map.orderEpoch or 0))) then return end
    local ai=getMapAI(map)
    if squad and squad.learn then
        if (squad.damageReports or 0)>=10 then return end
        squad.damageReports=(squad.damageReports or 0)+1
    else
        -- Strays and dissolving groups have no reliable sortie identity.
        -- Together they may add one weak sample per decay period, never
        -- turn one untracked wipe into the whole surface's prescription.
        if not ai.unownedAt or ai.unownedEpoch~=epoch or tick-ai.unownedAt>=DAMAGE_PERIOD then
            ai.unownedAt,ai.unownedEpoch,ai.unownedCount=tick,epoch,0
        end
        if ai.unownedCount>=10 then return end
        ai.unownedCount=ai.unownedCount+1
    end
    pressure(ai,ai.dmg,damageName,1,4000,tick,epoch)
end

local function localDamage(base, name, amount, tick, epoch)
    base.damagedBy=base.damagedBy or {}
    pressure(base,base.damagedBy,name,amount,120,tick,epoch)
end

function aiBrain.recordStructureDamage(map, base, damageName, tick)
    localDamage(base,damageName,5,tick,map.universe.frontRevision)
end

-- At most ten reports from one paid group. A single wiped wave, however
-- large, is insufficient to dictate the next mutation. No inheritance after
-- a territory transfer or a diplomatic change while the group is out.
local function homeDamage(map,sq,name,tick)
    local c=sq.mutationSource
    if not c or not sq.onTheWay or sq.retreated or sq.undergoundAttack or sq.support or sq.merged
        or sq.sourceEpoch~=c.ownerEpoch or sq.sourceDiplomacy~=map.universe.frontRevision
        or (sq.orderEpoch or 0)~=(map.orderEpoch or 0) or not chunkIsLive(map,c) then return end
    local base=chunkPropertyUtils.getChunkBase(map,c)
    if not base or base.id~=sq.sourceBase then return end
    localDamage(base,name,1,tick,map.universe.frontRevision)
    sq.homeReports=(sq.homeReports or 0)+1
    if sq.homeReports>=10 then sq.mutationSource=nil end
end

-- resistance points per faction and damage type from the faction definitions (same on every peer)
local factionResistance
local function getFactionResistance()
    if factionResistance then
        return factionResistance
    end
    factionResistance = {}
    local function add(list, points, into)
        if list then
            for _, entry in pairs(list) do
                local name = (type(entry) == "table") and entry[1] or entry
                if type(name) == "string" then
                    into[name] = (into[name] or 0) + points
                end
            end
        end
    end
    for _, faction in pairs(constants.FACTION_SET) do
        local sum = {}
        local units = 0
        for _, unit in pairs(faction.units or {}) do
            if (unit.type == "biter") or (unit.type == "spitter") then
                units = units + 1
                add(unit.immunity, 4, sum)
                add(unit.extremeResistances, 3, sum)
                add(unit.majorResistances, 2, sum)
                add(unit.minorResistances, 1, sum)
                add(unit.lesserResistances, 0.5, sum)
                add(unit.majorWeaknesses, -2, sum)
                add(unit.minorWeaknesses, -1, sum)
                if unit.resitancePercent then
                    for _, entry in pairs(unit.resitancePercent) do
                        if (type(entry) == "table") and entry[2] then
                            -- SwarmUtils writes this as a percentage, not a
                            -- multiplier. The explicit 150% entries are at
                            -- least as protective as a declared immunity.
                            local percent=entry[2]
                            local points=percent>=100 and 4 or percent>=80 and 2 or percent>0 and 1 or percent<0 and -1 or 0
                            sum[entry[1]] = (sum[entry[1]] or 0) + points
                        end
                    end
                end
            end
        end
        if units > 0 then
            for name, points in pairs(sum) do
                sum[name] = points / units
            end
        end
        factionResistance[faction.type] = sum
    end
    return factionResistance
end

-- Use the surface as a prior only while local evidence is sparse. Never
-- count the same unit twice or break a local tie by iteration order.
local function dominantDamage(map, base, localOnly)
    local owner=base
    local tick,epoch=game.tick,map.universe.frontRevision
    if not owner or not owner.damageAt or (owner.dmgTotal or 0)*damageFactor(owner,tick,epoch)<40 then
        if localOnly then return end
        owner=map.ai
    end
    if not owner or (owner.dmgTotal or 0)*damageFactor(owner,tick,epoch)<40 then return end
    local best,first,second=nil,0,0
    for name,n in pairs(owner.damagedBy or owner.dmg) do
        if n>first then best,second,first=name,first,n
        elseif n>second then second=n end
    end
    if first<owner.dmgTotal*0.35 or first<=second then return end
    -- A smaller but coherent local sample can contradict the remote
    -- favourite without yet being strong enough to choose a faction.
    if owner~=base and base and base.damageAt and base.damagedBy
        and (base.dmgTotal or 0)*damageFactor(base,tick,epoch)>=20 then
        for name,n in pairs(base.damagedBy) do
            if name~=best and n*2>base.dmgTotal then return end
        end
    end
    return best,first/owner.dmgTotal
end
aiBrain.dominantDamage = dominantDamage

-- Only a possible improvement can compete for the existing mutation slot.
-- A louder but ambiguous attack or an already resistant nest must not hide
-- another front. Inspect the tier only for contenders, not every base.
function aiBrain.mutationPressure(map,base,tick,minimum)
    if not map or map.suspended or map.indexing or base.mapGeneration~=map.baseGeneration
        or base.responsePeriod==base.damageAt or base.changingEntities or base.newAlignmentAndSteps
        or tick<=(base.nextMutationTick or 0) or not next(base.chunks) then return 0 end
    local u=map.universe
    local strength=(base.dmgTotal or 0)*damageFactor(base,tick,u.frontRevision)
    if strength<40 or strength<=minimum or map.state==constants.AI_STATE_PEACEFUL then return 0 end
    local damage=dominantDamage(map,base,true)
    local allowed=damage and u.evolutionTableAlignment and u.evolutionTableAlignment[base.tier]
    if not allowed then return 0 end
    local resist,best=getFactionResistance(),0
    for _,row in ipairs(allowed) do
        local r=resist[row[2]]
        if r and row[1]>0 then best=mMax(best,r[damage] or 0) end
    end
    if best>=1.5 then
        for name,share in pairs(base.alignment) do
            if share>0 and (resist[name] and resist[name][damage] or 0)<best then return strength end
        end
    end
    return 0
end

-- A change of proportions is the common mutation. Use only a local signal
-- and a faction actually allowed at this tier. Swap two existing rolls; do
-- not mint a trait, change the random stream, duration or total population.
function aiBrain.adaptRates(map,base,rates)
    if not brainActive(map.universe) or not base.damageAt then return end
    local damage=dominantDamage(map,base,true)
    if not damage then return end
    local tiers=map.universe.evolutionTableAlignment
    local allowed=tiers and tiers[base.tier]
    if not allowed then return end
    local resist=getFactionResistance()
    local best,largest,protection=nil,nil,0
    for _,row in ipairs(allowed) do
        local name=row[2]
        if row[1]>0 and rates[name] then
            local points=resist[name] and resist[name][damage] or 0
            if points>=1.5 and (points>protection or (points==protection and rates[name]>rates[best])) then
                best,protection=name,points
            end
            if not largest or rates[name]>rates[largest] then largest=name end
        end
    end
    if best and rates[best]<rates[largest] then rates[best],rates[largest]=rates[largest],rates[best] end
end

-- faction for a mutation of the base, biased towards resisting the dominant damage; nil = keep the normal roll
function aiBrain.mutationBias(map, base, tier)
    local universe = map.universe
    if not brainActive(universe) then
        return nil
    end
    local alignments = universe.evolutionTableAlignment and universe.evolutionTableAlignment[tier]
    if not alignments or (#alignments == 0) then
        return nil
    end
    local damageName, share = dominantDamage(map, base)
    if not damageName or (mRandom() > 0.6) then
        return nil
    end
    local resist = getFactionResistance()
    local total = 0
    for i = 1, #alignments do
        local alignment = alignments[i]
        local points = (resist[alignment[2]] or {})[damageName] or 0
        if alignment[1]>0 and points>=1.5 then
            total = total + alignment[1] * points * points
        end
    end
    if total <= 0 then
        return nil
    end
    local roll = mRandom() * total
    for i = 1, #alignments do
        local alignment = alignments[i]
        local points = (resist[alignment[2]] or {})[damageName] or 0
        if alignment[1]>0 and points>=1.5 then
            roll = roll - alignment[1] * points * points
            if roll <= 0 then
                debugPrint(map, "Гнёзда адаптируются к урону " .. damageName .. " (" .. mFloor(share * 100) .. "% потерь): мутация во фракцию "
                    .. alignment[2] .. " [gps=" .. base.x .. "," .. base.y .. "," .. map.surface.name .. "]")
                return alignment[2]
            end
        end
    end
    return nil
end

----------------------------------------------------------------------------------------------------------------------
-- tactics

-- size/cost multipliers, movement noise (randomised near-best steps), retreat share of losses, goal source.
-- stage1 is the first squad(s) of a two-stage tactic, followUp the delayed main strike.
local TACTICS = {
    assault = {sizeK = 1, costK = 1, noise = 0.2, retreatAt = 0.6},
    flank = {sizeK = 1, costK = 1, noise = 0.15, retreatAt = 0.5, approach = "best"},
    probe = {sizeK = 1, costK = 1, noise = 0.15, retreatAt = 0.5, approach = "best", minWave = 12,
             stage1 = {count = 2, sizeK = 0.18, costK = 0.25, minSize = 3, noise = 0.45, retreatAt = 0.5,
                       approach = "explore", support = true},
             followUp = {delayMin = 3600, delayMax = 7200}},
    feint = {sizeK = 1, costK = 1, noise = 0.15, retreatAt = 0.55, approach = "opposite", minWave = 12,
             stage1 = {count = 1, sizeK = 0.3, costK = 0.3, minSize = 4, noise = 0.3, approach = "strongest",
                       support = true},
             followUp = {delayMin = 1800, delayMax = 3600}},
    raider = {sizeK = 0.7, costK = 0.7, noise = 0.25, retreatAt = 0.35, target = "weak"},
    sapper = {sizeK = 1, costK = 1, noise = 0.1, target = "strong", dash = true},
    counterBattery = {sizeK = 0.8, costK = 0.8, noise = 0.1, target = "artillery", dash = true},
    -- heavy models (HeavyTactics.lua)
    pincer = {heavy = true, sizeK = 1, costK = 1, noise = 0.15, retreatAt = 0.5, minWave = 14,
              stage1 = {count = 2, sizeK = 0.6, costK = 0.6, minSize = 6, noise = 0.15, retreatAt = 0.5,
                        approach = "pincer"}},
    ambush = {heavy = true, sizeK = 0.6, costK = 0.6, noise = 0.2, retreatAt = 0.5, target = "ambush"},
    sabotage = {heavy = true, sizeK = 0.45, costK = 0.45, noise = 0.3, retreatAt = 0.4, target = "infra"}
}
aiBrain.TACTICS = TACTICS

-- Recruitment has already happened at the original cost. No reroll, refill
-- or refund when an arm cannot perform the job it was gathered for.
function aiBrain.fitTactic(tactic, spec, found, followUp)
    if spec and found < (spec.minSize or (followUp and spec.minWave) or 1) then
        return "assault", TACTICS.assault, true
    end
    return tactic, spec, false
end

-- faction leanings (multiplied by the faction share of the base)
local FACTION_TACTIC_BONUS = {
    physical = {assault = 0.1, sapper = 0.15},
    troll = {assault = 0.1, sapper = 0.1},
    juggernaut = {assault = 0.1, sapper = 0.15},
    suicide = {sapper = 0.3},
    nuclear = {sapper = 0.3},
    fast = {raider = 0.2, probe = 0.05},
    electric = {raider = 0.1, sabotage = 0.15},
    ["energy-thief"] = {raider = 0.1, sabotage = 0.2},
    acid = {flank = 0.05},
    laser = {flank = 0.05},
    inferno = {flank = 0.05},
    fire = {flank = 0.05},
    wasp = {raider = 0.1},
    spawner = {feint = 0.1},
    poison = {pincer = 0.05},
    arachnids = {ambush = 0.1}
}
local SAPPER_FACTIONS = {suicide = true, nuclear = true, physical = true, troll = true, juggernaut = true}

local STATE_TACTIC_BONUS = {
    [AI_STATE_RAIDING] = {raider = 0.1, sabotage = 0.1},
    [AI_STATE_SIEGE] = {flank = 0.05, probe = 0.05},
    [AI_STATE_ONSLAUGHT] = {assault = 0.1, pincer = 0.1},
}

local tacticNames = {}
local tacticScores = {}
local function addCandidate(count, name, score)
    count = count + 1
    tacticNames[count] = name
    tacticScores[count] = score
    return count
end

-- A general tactical prior can survive a truce. An order to press or to
-- explore, earned in a particular engagement, cannot cross that boundary.
local function currentBattle(map,ai)
    return ai.battleEpoch==map.universe.frontRevision and ai.battleOrder==map.orderEpoch
end

local function scheduled(ai,key,tick)
    local probing,feigning
    for _,plan in ipairs(ai.followUps) do
        if tick<plan.expires and regionKey(plan.chunk.x,plan.chunk.y)==key then
            if plan.tactic=='probe' then probing=true else feigning=true end
        end
    end
    return probing,feigning
end

-- A priority bid may move the existing roll, never waive the ordinary
-- two-stage admission checks. No getMapAI allocation for a rejected bid.
function aiBrain.patrolSlot(map,chunk,tick,expected)
    local ai=map.ai
    return expected>=TACTICS.probe.minWave and map.points>=map.finalSquadCost*1.5
        and (not ai or (#ai.followUps<6 and not scheduled(ai,regionKey(chunk.x,chunk.y),tick)))
end

-- tactic for a new attack squad from the chunk, or nil (old behaviour)
function aiBrain.chooseTactic(map, chunk, tick, expectedWave)
    local universe = map.universe
    if not brainActive(universe) then
        return nil
    end
    local ai = getMapAI(map)
    local ox = chunk.x + 16
    local oy = chunk.y + 16
    local base = map.chunkToBase and map.chunkToBase[chunk]
    local alignment = base and base.alignment
    local bigEnough = expectedWave or 0
    local count = 0
    local key = regionKey(ox, oy)
    local wall = stalled(ai, key, tick, universe.frontRevision)
    local lost = vanished(ai, key, tick, universe.frontRevision)
    count = addCandidate(count, "assault", wall and -0.3 or 0)
    count = addCandidate(count, "flank", wall and 0.2 or 0)
    local reserve = map.points >= (map.finalSquadCost * 1.5)
    if reserve and bigEnough >= TACTICS.probe.minWave then
        -- A colony patrol can still bring back independent observations
        -- without a queue slot. A feint or a local probe cannot.
        local slot=#ai.followUps<6
        local district=universe.colonyOrders and aiBrain.life.source(map,chunk)
        local probing,feigning=scheduled(ai,key,tick)
        if not probing and (slot or district) and (not district or tick>=(district.patrolAfter or 0)) then
            -- Revisit an unresolved front only with the normal patrol's
            -- budget, two-stage queue slot, regional limit and cooldown.
            if slot and district and strategy.inquiry(map,aiBrain.life.board(map),district,tick) then return 'probe' end
            count = addCandidate(count, 'probe', lost and 0.25 or wall and 0.18 or 0)
        end
        if slot and not feigning then count = addCandidate(count, 'feint', 0) end
    end
    local weak = aiBrain.pickWeakTarget(map, ox, oy)
    if weak then
        local away = wall and (weak.chunk.x+16-wall.x)^2+(weak.chunk.y+16-wall.y)^2 > 128^2
        count = addCandidate(count, "raider", away and 0.25 or 0)
    end
    if alignment then
        local sapperShare = 0
        for faction, rate in pairs(alignment) do
            if SAPPER_FACTIONS[faction] then
                sapperShare = sapperShare + rate
            end
        end
        if (sapperShare >= 0.2) and (#ai.strong > 0) and aiBrain.pickStrongTarget(map, ox, oy) then
            count = addCandidate(count, "sapper", 0)
        end
    end
    if pickArtillery(map, ai, ox, oy, tick) then
        count = addCandidate(count, "counterBattery", 0.25)
    end
    if aiBrain.heavy and heavyActive(universe) then
        count = aiBrain.heavy.addTacticCandidates(map, ai, chunk, tick, bigEnough, reserve, addCandidate, count, weak)
    end
    -- scores: learned value + leanings + optimism for the untried
    local stateBonus = STATE_TACTIC_BONUS[map.state]
    local posture = map.campaign and strategy.posture(aiBrain.life.board(map), ox, oy)
    for i = 1, count do
        local name = tacticNames[i]
        local value, samples = valueOf(ai.tactics, name, tick)
        local last=ai.tactics[name]
        if samples<3 and last and last.origin~=key then
            value=0.5+(value-0.5)*samples/3
        end
        local score = value + tacticScores[i]
        if samples < 2 then
            score = score + 0.15
        end
        if posture and posture[name] then score = score + posture[name] end
        if stateBonus and stateBonus[name] then
            score = score + stateBonus[name]
        end
        if alignment then
            for faction, rate in pairs(alignment) do
                local bonus = FACTION_TACTIC_BONUS[faction]
                if bonus and bonus[name] then
                    score = score + bonus[name] * rate * 1.5
                end
                -- What this kind of troops has learned itself outweighs the
                -- common experience, in proportion to its share of the base.
                local book = ai.roles and ai.roles[aiBrain.roles.profile(faction)]
                if book then
                    local own, seen = valueOf(book, name, tick)
                    score = score + rate * (own-value) * 0.7 * mMin(1,seen/3)
                end
            end
        end
        tacticScores[i] = score
    end
    local exploring = ai.exploreUntil > tick and currentBattle(map,ai)
    return softmaxPick(tacticNames, tacticScores, count, exploring and 0.3 or 0.15, exploring and 0.15 or 0.06), weak
end

-- goal for a squad: approach waypoint or target, nil when nothing suits
local function makeGoal(map, squad, chunk, spec, plan, tick, weak)
    local ai = getMapAI(map)
    local ox = chunk.x + 16
    local oy = chunk.y + 16
    local mode = (plan and plan.approach) or spec.approach
    if mode == "pincer" then
        return nil     -- set by HeavyTactics for the whole wave
    end
    if mode then
        local goal, sector = aiBrain.pickApproach(map, chunk, mode, plan and plan.refSector, plan and plan.excludeSector)
        if goal then
            goal.kind = "approach"
            goal.reach = 48
            squad.goalSector = sector
            return goal
        end
        return nil
    end
    local target = spec.target
    if target == "weak" then
        if weak then
            local row, slot = field.note(map, "ground-selected", tick)
            local goal = aiBrain.raidGoal(map, weak, tick, true)
            goal.origin={x=ox,y=oy} -- same region used at selection, even at a chunk boundary
            if row then field.identifyRaid(map,squad,goal,row,slot) end
            return goal
        end
    elseif target == "strong" then
        local entry = aiBrain.pickStrongTarget(map, ox, oy)
        if entry then
            return {x = entry.chunk.x + 16, y = entry.chunk.y + 16, kind = "strike", reach = 48,
                strongSite=entry.chunk,epoch=map.universe.frontRevision}
        end
    elseif target == "artillery" then
        local entry = pickArtillery(map, ai, ox, oy, tick)
        if entry then
            return {x = entry.x, y = entry.y, kind = "strike", reach = 32, battery=entry}
        end
    elseif aiBrain.heavy and heavyActive(map.universe) then
        return aiBrain.heavy.makeGoal(map, ai, squad, chunk, target, tick)
    end
    return nil
end

-- Re-evaluate only the assigned site, on the ordinary dispatch boundary.
-- No additional entity searches, rerolls or target substitutions.
function aiBrain.usefulGoal(map, goal, tick)
    if goal.approachSite then
        local c=goal.approachSite
        return goal.epoch==map.universe.frontRevision and chunkIsLive(map,c)
            and c.terrainPass~=constants.CHUNK_IMPASSABLE and c.passRevision==goal.approachRevision
            and (not goal.opposite or turretsAround(map,c)<=2)
    end
    if goal.targetChunk and not goal.colonyRecord and not goal.issued then
        local c=goal.targetChunk
        return goal.epoch==map.universe.frontRevision and chunkIsLive(map,c)
            and (map.chunkToPlayerBase[c] or 0)>=WEAK_MIN_VALUE
    end
    if goal.battery then return batteryLive(map,goal.battery,tick) end
    if goal.weakSite then return aiBrain.exposed(map,goal.weakSite,goal.epoch) end
    if goal.strongSite then
        local c=goal.strongSite
        return goal.epoch==map.universe.frontRevision and chunkIsLive(map,c)
            and getPlayerTurretCount(map,c)>=2 and turretsAround(map,c)>=4
    end
    if goal.rearSite then return aiBrain.heavy and aiBrain.heavy.rearLive(map,goal,tick) end
    if goal.probeRoute then return aiBrain.routeOpen(map,goal,tick) end
    return true
end

-- Sets the doctrine of a freshly formed attack squad. spec = TACTICS[tactic] or its stage1.
-- plan: follow-up data (approach mode, reference sector). Returns false if the tactic found no goal.
function aiBrain.prepareSquad(map, squad, chunk, tactic, spec, plan, tick, weak)
    squad.learn = true
    squad.doctrineEpoch = map.universe.doctrineEpoch
    squad.heavyEpoch = map.universe.heavyEpoch
    squad.orderEpoch = map.orderEpoch
    squad.tactic = tactic
    squad.support = spec.support
    squad.noise = spec.noise
    squad.retreatAt = spec.retreatAt
    squad.aiState = map.state
    squad.originX = chunk.x + 16
    squad.originY = chunk.y + 16
    if map.universe.NEW_ENEMIES and not spec.support and not squad.undergoundAttack then
        local base=chunkPropertyUtils.getChunkBase(map,chunk)
        if base and base.thisIsRampantEnemy then
            squad.mutationSource,squad.sourceEpoch,squad.sourceBase=chunk,chunk.ownerEpoch,base.id
            squad.sourceDiplomacy=map.universe.frontRevision
        end
    end
    squad.losses = squad.losses or 0
    local goal
    if plan and plan.waypoint then
        goal=plan.waypoint
        goal.kind,goal.reach,squad.goalSector="approach",48,plan.sector
        if plan.tactic=='feint' then goal.opposite=true end
    elseif not (plan and plan.patrol) then
        goal=makeGoal(map,squad,chunk,spec,plan,tick,weak)
    end
    if goal then
        goal.untilTick = goal.untilTick or tick + 5 * 3600
        goal.dash = spec.dash
        squad.goal = goal
        if goal.targetChunk then field.commitTarget(squad,goal.targetChunk) end
    end
    local needsGoal = spec.target or (spec.approach and (spec.approach ~= "pincer"))
    if needsGoal and not goal then
        if not spec.support then
            -- nothing to go to: plain assault (probes and feints just attack along the scent)
            squad.tactic = "assault"
            squad.noise = TACTICS.assault.noise
            squad.retreatAt = TACTICS.assault.retreatAt
        end
        return false
    end
    return true
end

function aiBrain.describeSquad(map, squad, label, size, position)
    if map.universe.printAIStateChanges then
        local goal = squad.goal
        local text = (label and chatNames.name(label) or "отряд") .. ": " .. chatNames.name(squad.tactic) .. (squad.support and " (поддержка)" or "")
            .. ", бойцов: " .. tostring(size)
        if goal then
            text = text .. ", цель: " .. chatNames.name(goal.kind) .. " [gps=" .. mFloor(goal.x) .. "," .. mFloor(goal.y) .. "," .. map.surface.name .. "]"
        end
        if position then
            text = text .. ", исходная точка [gps=" .. mFloor(position.x) .. "," .. mFloor(position.y) .. "," .. map.surface.name .. "]"
        end
        debugPrint(map, text)
    end
end

----------------------------------------------------------------------------------------------------------------------
-- follow-up strikes of two-stage tactics

function aiBrain.scheduleFollowUp(map, chunk, tactic, tick, plan)
    local ai = getMapAI(map)
    local spec = TACTICS[tactic]
    local followUp = spec and spec.followUp
    if not followUp then
        return
    end
    if #ai.followUps >= 6 then
        return
    end
    plan = plan or {}
    plan.chunk = chunk
    plan.ownerEpoch, plan.diplomacy, plan.order = chunk.ownerEpoch, map.universe.frontRevision, map.orderEpoch
    plan.tactic = tactic
    plan.tick = tick + followUp.delayMin + mFloor(mRandom() * (followUp.delayMax - followUp.delayMin))
    plan.expires = plan.tick + 4 * 3600
    ai.followUps[#ai.followUps + 1] = plan
    return plan
end

local predicates = require("AIPredicates")
local roles = require('FrontRoles')

-- Character of the troops that actually gathered, not of the nest. add: shift
-- of the share of losses that makes a squad retreat; again: how many times.
local TEMPER = {
    breach = {stand=true, noise=0.1},
    guard = {add=0.2, noise=0.1},
    rush = {add=0.1, noise=0.1},
    hold = {add=0.05},
    flank = {add=-0.2, noise=0.3, again=2},
    screen = {add=-0.1, noise=0.2},
    power = {add=-0.05},
    web = {add=-0.05}
}

-- Whom to call first against the damage this nest (or, without local evidence,
-- the surface) suffers most: a score per unit name, nil = no preference.
-- Flyers leave the ground squad at once, so they are never preferred.
function aiBrain.recruitTaste(map, chunk)
    if not brainActive(map.universe) or not map.universe.NEW_ENEMIES then return end
    local base = chunk and chunk ~= -1 and chunkPropertyUtils.getChunkBase(map,chunk) or nil
    local damage = dominantDamage(map, base)
    if not damage then return end
    local resist, scores = getFactionResistance(), {}
    return function(name)
        local score = scores[name]
        if not score then
            local faction = not predicates.isRampantFlyer(name) and roles.faction(name)
            score = faction and resist[faction] and resist[faction][damage] or 0
            scores[name] = score
        end
        return score
    end
end

-- known: the role is recorded already, only apply it to a changed tactic
function aiBrain.temper(map, sq, known)
    if sq.flight or sq.support or sq.settlers or sq.external or not (sq.learn or sq.vengence) then return end
    if not known then
        local n, profile = roles.muster(sq, sq.group.members)
        if n == 0 then return end
        sq.profile = profile
    end
    local t = TEMPER[sq.profile]
    if not t then return end
    local spec = sq.tactic and TACTICS[sq.tactic]
    local base = 0.6
    if spec then base = spec.retreatAt end
    if t.stand or not base then sq.retreatAt = nil
    else sq.retreatAt = mMin(0.9, mMax(0.2, base+(t.add or 0))) end
    sq.noise, sq.retreats = t.noise or sq.noise, t.again
end

-- An ordinary assault without a target of its own does what its troops do
-- best. Called after the colony had its chance to use the squad.
function aiBrain.character(map, sq, tick)
    if not sq.learn or sq.flight or sq.goal or sq.pendingGoal or sq.support or sq.tactic ~= 'assault'
        or sq.undergoundAttack or sq.fieldBreach or sq.colonySlot or sq.colonyMission or sq.campaignAssigned
        or sq.waveId or sq.onTheWay or not sq.originX or mRandom() >= 0.65 then return end
    local chunk = getChunkByXY(map, sq.originX-16, sq.originY-16)
    if chunk == -1 then return end
    local ai, role = getMapAI(map), sq.profile
    local heavy = aiBrain.heavy and heavyActive(map.universe) and aiBrain.heavy
    local goal, tactic
    if role == 'power' then
        goal, tactic = heavy and heavy.makeGoal(map,ai,sq,chunk,'infra',tick), 'sabotage'
    elseif role == 'web' then
        goal, tactic = heavy and heavy.makeGoal(map,ai,sq,chunk,'ambush',tick), 'ambush'
    elseif role == 'breach' then
        local entry = aiBrain.pickStrongTarget(map, sq.originX, sq.originY)
        if entry then
            goal = {x=entry.chunk.x+16, y=entry.chunk.y+16, kind='strike', reach=48,
                strongSite=entry.chunk, epoch=map.universe.frontRevision}
        end
        tactic = 'sapper'
    elseif role == 'flank' then
        local entry = aiBrain.pickWeakTarget(map, sq.originX, sq.originY)
        if entry then
            goal = aiBrain.raidGoal(map, entry, tick, true)
            goal.origin = {x=sq.originX, y=sq.originY}
        end
        tactic = 'raider'
    elseif role == 'screen' then
        local point, sector = aiBrain.pickApproach(map, chunk, 'best')
        if point then
            goal, sq.goalSector = point, sector
            goal.kind, goal.reach = 'approach', 48
        end
        tactic = 'flank'
    end
    if not goal then return end
    local spec = TACTICS[tactic]
    goal.untilTick, goal.dash = goal.untilTick or tick+18000, spec.dash
    sq.goal, sq.tactic, sq.noise, sq.retreatAt = goal, tactic, spec.noise, spec.retreatAt
    if goal.targetChunk then field.commitTarget(sq,goal.targetChunk) end
    aiBrain.temper(map, sq, true)
end

-- Local scouts without a colony courier can vouch for a waypoint, never
-- for an unseen building. One record per paid arm; no new search or queue.
function aiBrain.trackProbes(plan, squads)
    if not plan or plan.board then return end
    plan.routes = {}
    for _, sq in ipairs(squads) do
        if sq.support and sq.tactic == 'probe' and sq.goal and sq.goal.kind == 'approach' then
            local leg = {sector = sq.goalSector, size = sq.startSize, losses = 0, expires = plan.expires}
            sq.scoutRoute = leg
            plan.routes[#plan.routes+1] = leg
        end
    end
end

function aiBrain.reachedProbe(map, squad, goal, tick)
    local leg = squad.scoutRoute
    if not leg or leg.tile or leg.ended or tick >= leg.expires or squad.retreated or squad.flight or squad.merged
        or not squad.support or squad.tactic ~= 'probe' or goal ~= squad.goal or not squad.onTheWay then return end
    local members = squad.group.members
    for i = 1, mMin(8, #members) do
        local e = members[i]
        if roles.member(squad, e, false) then
            local p = e.position
            if (p.x-goal.x)^2+(p.y-goal.y)^2 <= goal.reach^2 then
                local c = mapUtils.getChunkByPosition(map, p)
                if c ~= -1 and c.terrainPass ~= constants.CHUNK_IMPASSABLE then
                    passed(map,squad,p,tick)
                    leg.tile, leg.revision, leg.seen = c, c.passRevision, tick
                    leg.x, leg.y, leg.cover = p.x, p.y, turretsAround(map, c)
                    return
                end
            end
        end
    end
end

-- A scout carried away by the fight cannot condemn the route it used
-- earlier. Nor does an air kill or an unrelated lost unit clear a lane.
local function probeContact(map, squad, unit, position, credit)
    local leg = squad.scoutRoute
    if not leg or leg.ended or game.tick >= leg.expires or squad.flight or squad.retreated
        or not squad.onTheWay or not roles.member(squad, unit, false) then return end
    if not leg.tile then
        -- An isolated survivor can certify arrival, not a cheap passage.
        -- Casualties before reaching the waypoint are route cost, not guns
        -- at the destination. An abandoned patrol cannot later vouch for it.
        if squad.goal then
            if not credit then leg.losses=leg.losses+1
            elseif credit>=2 then leg.gain=true end
        end
        return
    end
    if (position.x-leg.x)^2+(position.y-leg.y)^2 > 96^2 then return end
    if credit then
        if credit >= 2 then leg.gain = true end
    else
        leg.losses = leg.losses + 1
    end
end

local function routeValue(map, leg, tick)
    local c = leg.tile
    if not c or tick >= leg.expires or tick-leg.seen >= 10800 or not chunkIsLive(map, c)
        or leg.revision ~= c.passRevision or not aiBrain.intel.affordable(leg.losses,leg.size,leg.gain) then return end
    local cover = turretsAround(map, c)
    if cover > 2 or cover > leg.cover then return end
    return (leg.gain and 3 or 0) - cover - 4*leg.losses/leg.size
end

function aiBrain.routeOpen(map, goal, tick)
    return goal.epoch == map.universe.frontRevision and routeValue(map, goal.probeRoute, tick) ~= nil
end

local function probeFollow(map, plan, tick)
    local best, score
    local pending = false
    for _, leg in ipairs(plan.routes) do
        if not leg.tile and not leg.ended then pending = true end
        local v = routeValue(map, leg, tick)
        if v and (not best or v > score or (v == score and leg.seen > best.seen)) then
            best, score = leg, v
        end
    end
    if best then
        plan.waypoint = {x=best.x, y=best.y, probeRoute=best, epoch=plan.diplomacy}
        plan.sector = best.sector
        return true
    end
    if not pending then return false end
end

function aiBrain.feintContact(map,squad,p,cause,force,tick,unit)
    local plan = squad.feintPlan
    if not plan or plan.ended or plan.source ~= squad.groupNumber or squad.flight or not squad.support or squad.tactic ~= "feint"
        or squad.retreated or not squad.onTheWay or not roles.member(squad,unit,false)
        or plan.expires <= tick or plan.diplomacy ~= map.universe.frontRevision or (squad.orderEpoch or 0) ~= (map.orderEpoch or 0)
        or not field.modeCurrent(map,squad) or not cause or not cause.valid or cause.surface ~= map.surface or cause.force.name ~= force
        or not (cause.type == "character" or cause.type == "car" or cause.type == "spider-vehicle") then return end
    local q = cause.position
    if (p.x-plan.x)^2+(p.y-plan.y)^2 <= 64^2 and (q.x-plan.x)^2+(q.y-plan.y)^2 <= 64^2
        and (p.x-q.x)^2+(p.y-q.y)^2 <= 64^2 and predicates.attackAllowed(map,tick) then plan.response=tick end
end

-- Finds a due follow-up (drops expired or dead ones); caller confirms execution.
function aiBrain.popDueFollowUp(map, tick)
    local ai = map.ai
    if not ai then
        return nil
    end
    local list = ai.followUps
    local i = 1
    while i <= #list do
        local plan = list[i]
        local feint = plan.tactic == "feint"
        local ready = true
        if tick >= plan.expires or not chunkIsLive(map, plan.chunk)
            or (feint and (not plan.source or (plan.ended and (not plan.response or tick-plan.response>3600))))
            or (plan.tactic=='probe' and not (plan.routes or plan.board))
            or plan.diplomacy ~= map.universe.frontRevision or plan.ownerEpoch ~= plan.chunk.ownerEpoch
            or plan.order ~= map.orderEpoch then
            ready = false
        elseif plan.tick <= tick then
            if plan.board then ready = aiBrain.intel.follow(map,plan,tick)
            elseif plan.routes then ready = probeFollow(map,plan,tick) end
        end
        if ready == false then
            table.remove(list, i)
        elseif ready and plan.tick <= tick and (not feint or (plan.response and tick-plan.response <= 3600)) then
            return plan, i
        else
            i = i + 1
        end
    end
    return nil
end

----------------------------------------------------------------------------------------------------------------------
-- squad events

-- a unit of the squad was killed by the player; returns true if the squad should retreat now
function aiBrain.onSquadUnitLost(map, squad, entity, groundLoss, position, cause, damageName)
    squad.losses = (squad.losses or 0) + 1
    if squad.interrupted then groundLoss=false end
    -- The first echelon learns from the losses of the second one too. They are
    -- kept apart: its own retreat depends on its own losses only.
    local lead = groundLoss and squad.rearOf and map.universe.groupNumberToSquad[squad.rearOf]
    if lead and lead.map==map and lead.learn and lead.onTheWay and not lead.interrupted then
        lead.rearLosses = (lead.rearLosses or 0)+1
        lead.lastHostile = game.tick
    end
    if groundLoss and squad.learn and squad.onTheWay then
        squad.lastHostile=game.tick
        contact(squad, position, game.tick, nil, cause)
        if damageName and squad.mutationSource then homeDamage(map,squad,damageName,game.tick) end
        if squad.scoutRoute then probeContact(map, squad, entity, position) end
    elseif squad.learn then
        -- Still a physical loss for withdrawal, not training data about the enemy.
        squad.otherLosses=(squad.otherLosses or 0)+1
    end
    if groundLoss and squad.onTheWay and not squad.engageX then
        position = position or entity.position
        squad.engageX = position.x
        squad.engageY = position.y
        squad.engageTick = game.tick
    end
    local retreatAt = squad.retreatAt
    local size = squad.startSize
    if retreatAt and size and (size >= 6) and ((squad.retreated or 0) < (squad.retreats or 1)) and (not squad.kamikaze) and (not squad.rabid)
        and (squad.losses >= size * retreatAt * ((squad.retreated or 0) + 1)) then
        return true
    end
    return false
end

-- the squad destroyed a player entity (kills are counted by the caller)
function aiBrain.onSquadKill(squad, entity, unit)
    -- The second echelon shares the lesson of the first.
    local lead = squad.rearOf and squad.map.universe.groupNumberToSquad[squad.rearOf]
    if lead and lead.learn and lead.onTheWay and not lead.interrupted then
        lead.kills = (lead.kills or 0)+1
        local worth = killCredits[entity.type] or 1
        if not lead.retreated and (worth>=2 or emplacement[entity.type]) then lead.valuableKill=true end
        if worth < 1 then
            -- the same cap on cheap kills as for its own
            local paid = lead.minorCredit or 0
            worth = mMin(worth,1-paid)
            lead.minorCredit = paid+worth
        end
        lead.killCredit = (lead.killCredit or (lead.kills-1-(lead.otherKills or 0))) + worth
        lead.lastHostile = game.tick
        -- The exact target of the first echelon fell to the second one: the raid is won.
        local raid = lead.localRaid
        local goal = raid and raid.goal
        if goal and goal.kind=='objective' and goal.entity==entity and raid.group==lead.groupNumber
            and not goal.colonyRecord and not goal.done and game.tick<goal.untilTick
            and goal.epoch==lead.map.universe.frontRevision and (lead.orderEpoch or 0)==(lead.map.orderEpoch or 0) then
            goal.confirmed, lead.objectiveAchieved = true, true
            field.finishRaid(lead.map, lead, "success", game.tick)
        end
    end
    if squad.learn and not squad.flight then
        if squad.interrupted or not squad.onTheWay or (unit and predicates.isRampantFlyer(unit.name)) then
            squad.otherKills=(squad.otherKills or 0)+1
            return
        end
        squad.lastHostile=game.tick
    end
    if not squad.engageX then
        local position = entity.position
        squad.engageX = position.x
        squad.engageY = position.y
        squad.engageTick = game.tick
    end
    if squad.learn or squad.flight then
        local value = killCredits[entity.type] or 1
        if value < 1 and not (squad.flight and squad.flightResults) then
            -- Raw kills still drive bridgeheads. Flights account per local leg.
            local paid=squad.minorCredit or 0
            value=mMin(value,1-paid)
            squad.minorCredit=paid+value
        end
        if squad.learn and not squad.flight and unit then
            if not squad.retreated and (value>=2 or emplacement[entity.type]) then squad.valuableKill=true end
            if not squad.retreated and value>=1 then passed(squad.map,squad,unit.position,game.tick) end
            contact(squad, entity.position, game.tick, value)
            if squad.scoutRoute then probeContact(squad.map, squad, unit, entity.position, value) end
        end
        -- A squad saved mid-battle has a raw count, not historical type data.
        squad.killCredit = (squad.killCredit or ((squad.kills or 1) - 1 - (squad.otherKills or 0))) + value
        return value
    end
end

-- The state and tactic estimators have their own priors. A streak, unlike
-- either prior, spans state changes, and a long retreat can end much later
-- than another arm of the same battle. Date its vote at contact, not teardown.
local function newBattle(ai,fight,tick)
    if not fight then return false end
    local at=fight.began or fight.tick or tick
    local recent=ai.battles or {}
    for _,v in ipairs(recent) do
        if math.abs(at-v.at)<1800 and (fight.x-v.x)^2+(fight.y-v.y)^2<=96^2 then return false end
    end
    if #recent==4 then table.remove(recent,1) end
    recent[#recent+1]={at=at,x=fight.x,y=fight.y}
    ai.battles=recent
    return true
end

-- learning from a finished squad (disbanded, wiped out or merged)
function aiBrain.onSquadEnd(map, squad, tick)
    if squad.scoutRoute then squad.scoutRoute.ended = true end
    if squad.feintPlan then squad.feintPlan.ended = true end
    field.releaseTarget(squad)
    if squad.watch then aiBrain.intel.finish(map,squad) end
    if squad.goal and squad.goal.journalRaid and not squad.goal.issued then field.raidPhase(map,squad,squad.goal,tick,'ended') end
    field.finishRaid(map, squad, "unconfirmed", tick)
    if squad.goal and squad.goal.kind == "objective" then
        field.closeObjective(map, squad.goal, squad.goal.confirmed, tick)
    end
    if squad.waveId and aiBrain.heavy and map.ai then aiBrain.heavy.onWaveSquadEnd(map, map.ai, squad) end
    if not field.modeCurrent(map, squad) then return end
    if squad.flight then
        if aiBrain.flyers then
            aiBrain.flyers.onFlightEnd(map, squad, tick)
        end
        return
    end
    if not squad.learn then
        return
    end
    squad.learn = nil
    if squad.interrupted then return end -- the final result belongs to another order
    local kills = (squad.kills or 0) - (squad.otherKills or 0)
    local losses = (squad.losses or 0) - (squad.otherLosses or 0) + (squad.rearLosses or 0)
    if (kills == 0) and (losses == 0) and (not squad.engageX) then
        return      -- never met the player: nothing learned
    end
    local size = mMax(1, (squad.startSize or 1) + (squad.rearSize or 0))
    local reward = squadReward(kills, losses, size, squad.killCredit, squad.objectiveAchieved, squad.objectiveIssued)
    local ai = getMapAI(map)
    local fight=squad.firstFight
    if (squad.orderEpoch or 0)~=(map.orderEpoch or 0) or (fight and fight.epoch~=map.universe.frontRevision) then return end
    local origin
    if fight then
        local region,key=getRegion(ai,squad.originX,squad.originY)
        origin=key
        updateRegion(region,squad,fight,tick)
        if not squad.support and squad.startSize and (squad.losses or 0)>=squad.startSize then
            region.lost={x=fight.x,y=fight.y,tick=tick,epoch=fight.epoch}
        end
    end
    ai.outcomes = ai.outcomes + 1
    if squad.lastHostile and tick-squad.lastHostile>=FORGET then return end
    if squad.support or squad.colonyMission or squad.campaignAssigned or squad.fieldBreach then
        return      -- a redirected mission is not evidence for the ordinary assault tactic
    end
    if not fight and squad.engageX then
        -- a fight near the home nest has no firstFight: date it by the first contact too
        fight={x=squad.engageX,y=squad.engageY,epoch=map.universe.frontRevision,order=map.orderEpoch,
            began=squad.engageTick,tick=squad.lastHostile}
    end
    -- Survival and minor damage still teach the tactic. They do not prove
    -- a breakthrough, nor does incidental damage on a failed exact raid.
    local win=reward>0.6 and (squad.objectiveAchieved or (not squad.objectiveIssued and squad.valuableKill))
    if squad.tactic then
        updateValue(ai.tactics, squad.tactic, reward, tick, fight, origin)
        if squad.profile then
            ai.roles = ai.roles or {}
            local book = ai.roles[squad.profile] or {}
            ai.roles[squad.profile] = book
            updateValue(book, squad.tactic, reward, tick, fight, origin)
        end
    end
    if squad.aiState then updateValue(ai.states,squad.aiState,reward,tick,fight,origin) end
    debugPrint(map, string.format("Тактика «%s»: бой завершён, уничтожено %d, потеряно %d/%d, результат %.2f, оценка тактики «%s» %.2f",
        chatNames.name(squad.tactic), kills, losses, size, reward, chatNames.name(squad.tactic),
        (squad.tactic and ai.tactics[squad.tactic] and ai.tactics[squad.tactic].v) or 0))
    if squad.lastHostile and tick-squad.lastHostile>FRESH then return end
    if not currentBattle(map,ai) then
        ai.exploreUntil,ai.pressUntil,ai.lastBattle=0,0,nil
    end
    if not ai.lastBattle or tick-ai.lastBattle>FRESH then ai.failStreak,ai.winStreak,ai.battles=0,0,nil end
    if not newBattle(ai,fight,tick) then
        if reward>=0.2 then ai.failStreak=0 end
        if not win then ai.winStreak=0 end
        return
    end
    ai.lastBattle,ai.battleEpoch,ai.battleOrder=tick,map.universe.frontRevision,map.orderEpoch
    if reward < 0.2 then
        ai.failStreak = ai.failStreak + 1
        ai.winStreak = 0
        if ai.failStreak >= 4 then
            ai.failStreak = 0
            ai.exploreUntil,ai.pressUntil = tick + 20 * 3600,0
            -- rethink: change the AI state soon and try other tactics
            if map.stateTick and (map.stateTick > tick + 3600) then
                map.stateTick = tick + 3600
            end
            debugPrint(map, "Серия поражений: ИИ пересматривает тактику")
        end
    elseif win then
        ai.winStreak = ai.winStreak + 1
        ai.failStreak = 0
        if ai.winStreak >= 4 then
            ai.winStreak = 0
            ai.pressUntil,ai.exploreUntil = tick + 15 * 3600,0
            debugPrint(map, "Серия побед: ИИ усиливает атаку")
        end
    else
        ai.failStreak,ai.winStreak=0,0
    end
end

----------------------------------------------------------------------------------------------------------------------
-- state planner

local stateCandidates = {}
function aiBrain.adjustPlannedState(map, state, ctx, tick)
    if (state ~= AI_STATE_AGGRESSIVE) and (state ~= AI_STATE_RAIDING) and (state ~= AI_STATE_SIEGE)
        and (state ~= AI_STATE_ONSLAUGHT) then
        return state
    end
    local ai = getMapAI(map)
    if ai.pressUntil>tick and currentBattle(map,ai) and state==AI_STATE_AGGRESSIVE and mRandom()<0.35 then
        state = AI_STATE_ONSLAUGHT  -- the planner demotes it if there are too few active nests
    end
    local current, samples = valueOf(ai.states,state,tick)
    if samples < 3 or current >= 0.3 then
        return state
    end
    local count = 0
    stateCandidates[1] = nil
    count = count + 1
    stateCandidates[count] = AI_STATE_AGGRESSIVE
    if ctx.raid then
        count = count + 1
        stateCandidates[count] = AI_STATE_RAIDING
    end
    if ctx.siege then
        count = count + 1
        stateCandidates[count] = AI_STATE_SIEGE
    end
    if ctx.strong then
        count = count + 1
        stateCandidates[count] = AI_STATE_ONSLAUGHT
    end
    local best
    local bestValue = current + 0.15
    for i = 1, count do
        local candidate = stateCandidates[i]
        if candidate ~= state then
            local value = valueOf(ai.states, candidate, tick)
            if value > bestValue then
                bestValue = value
                best = candidate
            end
        end
    end
    if best and (mRandom() < 0.5) then
        debugPrint(map, "Состояние «" .. chatNames.state(state) .. "» приводит к поражениям (" .. string.format("%.2f", current)
            .. "); переключение на «" .. chatNames.state(best) .. "»")
        return best
    end
    return state
end

----------------------------------------------------------------------------------------------------------------------
-- report (command /rampantAIReport, remote getAILearning)

function aiBrain.report(map)
    local ai = map.ai
    local tick = game.tick
    if not ai then
        local lines = {"Данных об обучении пока нет"}
        field.colony.report(map, lines, tick)
        aiBrain.operations.report(map,lines,tick)
        return lines
    end
    local lines = {}
    local function records(title, list, names)
        local parts = {}
        for key, record in pairs(list) do
            parts[#parts + 1] = string.format("%s %.2f/%d", (names and names[key]) or tostring(key), estimate(record,tick), record.n)
        end
        table.sort(parts)
        lines[#lines + 1] = title .. ": " .. ((#parts > 0) and table.concat(parts, ", ") or "-")
    end
    records("Тактики (оценка/число боёв)", ai.tactics, chatNames.names)
    for _, role in ipairs({{"line","обычные"},{"guard","таран"},{"breach","прорыв"},{"flank","быстрые"},{"rush","напор"},
        {"hold","захват"},{"screen","поддержка"},{"power","диверсанты"},{"web","засадники"}}) do
        local book = ai.roles and ai.roles[role[1]]
        if book then records("Опыт роли «" .. role[2] .. "»", book, chatNames.names) end
    end
    records("Состояния", ai.states, chatNames.states)
    records("Авианалёты", ai.flight, chatNames.names)
    local damageName, share = dominantDamage(map, nil)
    local current=currentBattle(map,ai)
    local streak=current and ai.lastBattle and tick-ai.lastBattle<=FRESH
    lines[#lines + 1] = string.format("Итогов боёв: %d; последняя тактика: %s; серия поражений: %d; серия побед: %d; пересмотр тактики: %s; усиление атаки: %s",
        ai.outcomes, chatNames.name(ai.lastTactic), streak and ai.failStreak or 0, streak and ai.winStreak or 0,
        current and ai.exploreUntil>tick and "да" or "нет", current and ai.pressUntil>tick and "да" or "нет")
    lines[#lines + 1] = string.format("Цели: слабые места %d, укреплённые позиции %d, инфраструктура %d, засады %d, артиллерия %d, последующие удары %d; основной тип урона: %s",
        #ai.weak, #ai.strong, #ai.infra, #ai.heatTop, #ai.artillery, #ai.followUps,
        damageName and (damageName .. " " .. mFloor(share * 100) .. "%") or "-")
    local regions = 0
    for _ in pairs(ai.regions) do
        regions = regions + 1
    end
    lines[#lines + 1] = "Областей памяти о подходах: " .. regions
    if brainActive(map.universe) then field.report(map, lines) end
    field.colony.report(map, lines, tick)
    aiBrain.operations.report(map,lines,tick)
    return lines
end

function aiBrain.learningData(map)
    local ai = map.ai
    if not ai then
        return nil
    end
    local function copy(list)
        local result = {}
        for key, record in pairs(list) do
            result[key] = {value = estimate(record,game.tick), samples = record.n}
        end
        return result
    end
    local current=currentBattle(map,ai)
    local streak=current and ai.lastBattle and game.tick-ai.lastBattle<=FRESH
    return {
        campaign = aiBrain.operations.snapshot(map,game.tick),
        tactics = copy(ai.tactics),
        states = copy(ai.states),
        flights = copy(ai.flight),
        outcomes = ai.outcomes,
        failStreak = streak and ai.failStreak or 0,
        winStreak = streak and ai.winStreak or 0,
        rethinking = current and ai.exploreUntil>game.tick,
        pressing = current and ai.pressUntil>game.tick,
        weakTargets = #ai.weak,
        strongTargets = #ai.strong,
        dominantDamage = dominantDamage(map, nil)
    }
end

aiBrainG = aiBrain
return aiBrain

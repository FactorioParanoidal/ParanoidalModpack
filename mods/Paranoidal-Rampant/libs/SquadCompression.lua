if (squadCompressionG) then
    return squadCompressionG
end
local squadCompression = {}

local constants = require("Constants")
local mapUtils = require("MapUtils")
local mathUtils = require("MathUtils")
local unitUtils = require("UnitUtils")
local foreignEnemies = require("ForeignEnemies")
local canCreateUnitOnSurface = require("AIPredicates").canCreateUnitOnSurface
local handedOff = require("SquadTask").handedOff
local ownsMove = require("ColonyRoute").ownsMove

local championUnits = unitUtils.championUnits
local isForeign = foreignEnemies.isForeign


local PLAYER_PHEROMONE = constants.PLAYER_PHEROMONE
local BASE_DETECTION_PHEROMONE = constants.BASE_DETECTION_PHEROMONE
local PLAYER_PHEROMONE_GENERATOR_AMOUNT = constants.PLAYER_PHEROMONE_GENERATOR_AMOUNT

local getChunkByPosition =  mapUtils.getChunkByPosition
local positionToChunkXY = mapUtils.positionToChunkXY

local mCeil = math.ceil
local mMax = math.max
local mMin = math.min
local mFloor = math.floor

-- Reforged Paranoidal: gradual decompression. A compressed unit ("pack") keeps its count and releases units
-- over DECOMPRESS_SPREAD_TICKS; all surfaces together release at most DECOMPRESS_UNITS_PER_SECOND units.
local DECOMPRESS_SPREAD_TICKS = 120
local DECOMPRESS_UNITS_PER_SECOND = 200

local compressedColor = {r = 0.3, g = 0.5, b = 0, a = 0.3}
local smthCompressedColor = {r = 0.3, g = 0.5, b = 0, a = 0.3}	--{r = 0.7, g = 0.3, b = 0, a = 0.5}

local function draw_CompressedText(count, surface, entity, color, textId)
	local renderingObject
	if textId then
		renderingObject = rendering.get_object_by_id(textId)	
	end
	if renderingObject then
		renderingObject.text = tostring(count)
	else
		renderingObject = rendering.draw_text{text = tostring(count), 
		surface = surface, 
		target = entity, 
		only_in_alt_mode = false,
		color = (color or compressedColor), 
		scale = 2.5
		}
	end
	return renderingObject.id	 				
end

local function destroy_RenderingText(textId)
	if not textId then
		return
	end	
	local renderingObject
	if textId then
		renderingObject = rendering.get_object_by_id(textId)	
	end
	if renderingObject then
		renderingObject.destroy()
	end
end


function squadCompression.clearComresseData(universe, squad)
    if squad then
        squad.compressed = nil
        squad.smoothCompressed = nil
    end
end

-- Exactly 200 release attempts across all queues over any 60 consecutive ticks.
local function decompressAllowance(tick)
    return mFloor(DECOMPRESS_UNITS_PER_SECOND * (tick + 1) / 60) - mFloor(DECOMPRESS_UNITS_PER_SECOND * tick / 60)
end

local function getDecompressList(universe)
    if not universe.decompressSquads then universe.decompressSquads = {} end
    if not universe.decompressByGroup then universe.decompressByGroup = {} end
    return universe.decompressSquads, universe.decompressByGroup
end

local function newDecompressEntry(universe, groupId, priority)
    local entry = {groupId = groupId, packs = {}, packIndex = 1, extraTotal = 0, released = 0, startTick = game.tick}
    local list, byGroup = getDecompressList(universe)
    list[#list + 1] = entry
    if groupId then byGroup[groupId] = entry end
    if priority then universe.decompressPriority = entry end
    return entry
end

local function findDecompressEntry(universe, groupId)
    local _, byGroup = getDecompressList(universe)
    return byGroup[groupId]
end

local function addPackToEntry(entry, pack)
    pack.decompressing = true
    entry.packs[#entry.packs + 1] = pack
    entry.extraTotal = entry.extraTotal + pack.count - (pack.detached and 0 or 1)
end

-- A queue slot schedules the pack itself, never a copy of its balance.
-- If a carrier is lost in flight, change that same slot's representation.
local function detach(universe, pack, surface, spawn, group, retryTick)
    pack.entity = nil
    local id=group and group.valid and group.unique_id
    local owner=id and universe.groupNumberToSquad[id]
    pack.detached = {surface=surface,surfaceIndex=surface.index,spawn=spawn,group=group,
        assigned=owner and owner.group==group and id or nil}
    pack.retryTick = retryTick
    if not pack.decompressing then addPackToEntry(newDecompressEntry(universe), pack) end
end

-- A borrowed army must not be re-recruited by the delayed release queue.
-- Its uncompressed bodies still exist at the carrier or detachment site.
local function recipient(u,pack,group)
    if not group or not group.valid then return end
    local id=group.unique_id
    if id==pack.handoff then return end
    local sq=u.groupNumberToSquad[id]
    if sq and (sq.group~=group or sq.interrupted) then return end
    if pack.detached and pack.detached.assigned and (not sq or id~=pack.detached.assigned) then return end
    -- Releases run before the rotating command check. A live replacement
    -- can also arrive between two admissions from the same pack.
    if sq and sq.onTheWay and handedOff(sq,group,ownsMove) then
        sq.interrupted,pack.handoff=true,id
        return
    end
    return group
end

-- add_member has no success result. Creation spends one body regardless
-- of acceptance; only a confirmed member can take the rest into the group.
local function joinReleased(group, surface, unit)
    if not (group and group.valid and group.is_unit_group and group.surface == surface and group.force == unit.force) then
        return false
    end
    local commandable = unit.commandable
    if commandable and commandable.parent_group then return commandable.parent_group==group end
    group.add_member(unit)
    commandable = unit.valid and unit.commandable
    return commandable and commandable.parent_group == group and group.valid
end

local function addImmunity(universe, entity, tick)
    entity.destructible = false
    local pending = universe.oneTickImmunityUnits
    pending[#pending + 1] = {entity = entity, tick = tick}
end

local function qualityName(entity)
    local quality = entity.quality
    return quality and quality.name or "normal"
end

-- Older underground queues may already have been imported with a prototype or false.
local function savedQuality(quality)
    if type(quality) == "string" then return quality end
    return quality and quality.valid and quality.name or nil
end

-- packIndex remains the first live slot for old saves. Rotate one visit at
-- a time, including failed attempts. Retire a slot in O(1), without holes.
local function finishPack(entry, index)
    local packs = entry.packs
    local last = #packs
    packs[index] = packs[last]
    packs[last] = nil
    entry.turn = index
    return last <= entry.packIndex
end

local function processDecompressEntry(universe, entry, tick, budget)
    local index = entry.turn or entry.packIndex
    if not entry.packs[index] then index = entry.packIndex end
    local pack = entry.packs[index]
    if not pack then return 0, true end
    entry.turn = index + 1
    if pack.retryTick and pack.retryTick > tick then return 0, false end
    local elapsed = tick - entry.startTick + 1
    local quota = budget
    if elapsed < DECOMPRESS_SPREAD_TICKS then
        quota = mMin(budget, mCeil(entry.extraTotal * elapsed / DECOMPRESS_SPREAD_TICKS) - entry.released)
    end
    local entity = pack.entity
    local id = entity and entity.valid and entity.unit_number
    local detached = pack.detached
    local hasCarrier = id and universe.compressedUnits[id] == pack
    if (not hasCarrier and not detached) or pack.count <= (detached and 0 or 1) then
        if hasCarrier then universe.compressedUnits[id] = nil end
        pack.decompressing = nil
        return 0, finishPack(entry, index)
    end
    local surface = hasCarrier and entity.surface
    if detached then
        surface = detached.surface
        if not surface and detached.group and detached.group.valid then
            local candidate = detached.group.surface
            if candidate.index == detached.surfaceIndex then
                surface, detached.surface = candidate, candidate
            end
        end
        detached.spawn.quality = savedQuality(detached.spawn.quality)
    end
    if not (surface and surface.valid) or (detached and (not prototypes.entity[detached.spawn.name]
            or (detached.spawn.quality and not prototypes.quality[detached.spawn.quality]))) then
        -- A removed surface has no valid destination. Preserve the record without
        -- retrying on a different world or consuming budget every tick.
        universe.unplacedDecompression = universe.unplacedDecompression or {}
        universe.unplacedDecompression[#universe.unplacedDecompression + 1] = detached
        if detached then detached.count = pack.count end
        pack.decompressing = nil
        return 0, finishPack(entry, index)
    end
    local spawn = detached and detached.spawn or {
        name = entity.name, position = entity.position, direction = entity.direction,
        force = entity.force, quality = qualityName(entity)
    }
    local left = detached and 0 or 1
    if not canCreateUnitOnSurface(spawn.name, surface) then
        pack.retryTick = tick + 300
        return 0, false
    end
    local attempts, released = 0, 0
    while attempts < quota and pack.count > left do
        attempts = attempts + 1
        local newEntity = surface.create_entity(spawn)
        if not (newEntity and newEntity.valid) then
            pack.retryDelay = mMin((pack.retryDelay or 15) * 2, 3600)
            pack.retryTick = tick + pack.retryDelay
            break
        end
        pack.retryDelay, pack.retryTick = nil, nil
        pack.count = pack.count - 1
        released = released + 1
        -- The parent can change during an earlier admission in this slice.
        -- The scheduling groupId is not authority to redirect a live pack.
        local commandable = hasCarrier and entity.valid and entity.commandable
        local parent=(commandable and commandable.parent_group) or (detached and detached.group)
        joinReleased(recipient(universe,pack,parent),surface,newEntity)
        if detached and newEntity.valid then
            if detached.slowdown then
                surface.create_entity{name = "slowdown-sticker-rampant", position = newEntity.position, target = newEntity}
            end
            if detached.healthRate then newEntity.health = newEntity.max_health * detached.healthRate end
        end
        if newEntity.valid then addImmunity(universe, newEntity, tick + 1) end
        -- An admission listener can kill the carrier and transfer this pack.
        -- Never update the old label, or continue with the old spawn point.
        if hasCarrier and (universe.compressedUnits[id] ~= pack or not entity.valid) then
            entry.released = entry.released + released
            return attempts, false
        end
    end
    if hasCarrier and released > 0 then
        if pack.count > 1 then
            pack.textId = draw_CompressedText(pack.count, surface, entity, nil, pack.textId)
        else
            destroy_RenderingText(pack.textId)
            pack.textId = nil
            universe.compressedUnits[id] = nil
        end
    end
    entry.released = entry.released + released
    if pack.count <= left then
        pack.decompressing = nil
        return attempts, finishPack(entry, index)
    end
    return attempts, false
end

-- Keep actual surface identity when an underground mission is cancelled.
function squadCompression.releaseDetached(universe, surface, spawn, count)
    detach(universe, {count = count}, surface, spawn)
end

-- Clear keeps the LuaSurface alive, unlike deletion. Neither operation
-- may move a detached army into the next physical world at this address.
function squadCompression.retireSurface(universe, index)
    local function retired(record)
        if record.surfaceIndex then return record.surfaceIndex==index end
        local surface=record.surface or (record.group and record.group.valid and record.group.surface)
        return record==universe.maps[index] or (surface and surface.valid and surface.index==index)
    end
    for _, entry in pairs(universe.decompressSquads or {}) do
        for i = entry.packIndex, #entry.packs do
            local pack = entry.packs[i]
            if pack and pack.detached and retired(pack.detached) then pack.count, pack.retryTick = 0, nil end
        end
    end
    for group, records in pairs(universe.decomressQueue or {}) do
        for key, record in pairs(records) do
            if retired(record) or (group.valid and group.surface.index == index) then records[key] = nil end
        end
        if not next(records) then universe.decomressQueue[group] = nil end
    end
    for id, squad in pairs(universe.undergroundSquads or {}) do
        if squad.map and retired(squad.map) then universe.undergroundSquads[id] = nil end
    end
    local lost = universe.unplacedDecompression
    if lost then
        for i = #lost, 1, -1 do
            if retired(lost[i]) then lost[i] = lost[#lost]; lost[#lost] = nil end
        end
    end
end

-- Missing prototypes can return only on a configuration change. Never
-- reconstruct a lost surface from its index or bypass the release budget.
function squadCompression.restoreMissingPrototypes(universe)
    local lost = universe.unplacedDecompression
    if not lost then return end
    for i = #lost, 1, -1 do
        local record = lost[i]
        local surface, spawn = record.surface, record.spawn
        spawn.quality = savedQuality(spawn.quality)
        if surface and surface.valid and surface.index == record.surfaceIndex and prototypes.entity[spawn.name]
                and (not spawn.quality or prototypes.quality[spawn.quality]) then
            addPackToEntry(newDecompressEntry(universe), {count = record.count, detached = record})
            lost[i] = lost[#lost]
            lost[#lost] = nil
        end
    end
    if not lost[1] then universe.unplacedDecompression = nil end
end

-- Legacy underground queue: convert one record at a time, even if its group
-- has dissolved. A save that has already lost both references is ambiguous.
local function importLegacyPack(universe)
    local legacy = universe.decomressQueue
    if not legacy then return end
    local group = universe.legacyDecompressionCursor
    if not (group and legacy[group]) then group = next(legacy) end
    if not group then return end
    local members = legacy[group]
    universe.legacyDecompressionCursor = next(legacy, group)
    local key, record = next(members)
    if key then
        local surface = record.surface or (group and group.valid and group.surface)
        local surfaceIndex = record.surfaceIndex or (surface and surface.valid and surface.index)
        local detached = {count = record.count, spawn = {
            name = record.name, quality = savedQuality(record.quality), position = record.position,
            direction = record.direction, force = record.force
        }, surfaceIndex = surfaceIndex, surface = surface, group = group and group.valid and group or nil,
            healthRate = record.healthRate, slowdown = record.slowdown}
        if surface and surface.valid and surface.index == surfaceIndex then
            local entry = newDecompressEntry(universe)
            entry.startTick = game.tick - DECOMPRESS_SPREAD_TICKS
            addPackToEntry(entry, {count = record.count, detached = detached})
        else
            universe.unplacedDecompression = universe.unplacedDecompression or {}
            universe.unplacedDecompression[#universe.unplacedDecompression + 1] = detached
        end
        members[key] = nil
    end
    if not next(members) then legacy[group] = nil end
end

-- Takes one unit out of a pack (the caller turns it into something else). Returns false if the entity is not a pack.
function squadCompression.takeUnitFromPack(universe, entity)
	local compressedUnits = universe.compressedUnits
	local unitNumber = entity.unit_number
	local compressedUnit = compressedUnits[unitNumber]
	if not compressedUnit then
		return false
	end
	if compressedUnit.count <= 1 then
		compressedUnits[unitNumber] = nil
		return false
	end
	compressedUnit.count = compressedUnit.count - 1
	if compressedUnit.count > 1 then
		compressedUnit.textId = draw_CompressedText(compressedUnit.count, entity.surface, entity, nil, compressedUnit.textId)
	else
		destroy_RenderingText(compressedUnit.textId)
		compressedUnit.textId = nil
		compressedUnits[unitNumber] = nil
	end
	return true
end

-- Units held in packs above the single carrier entity.
function squadCompression.countPackedUnits(universe, members)
	local compressedUnits = universe.compressedUnits
	local extra = 0
	for _, entity in pairs(members) do
		local compressedUnit = entity.valid and compressedUnits[entity.unit_number]
		if compressedUnit and (compressedUnit.count > 1) then
			extra = extra + compressedUnit.count - 1
		end
	end
	return extra
end

function squadCompression.decompressUnit(universe, surface, entity)
	local compressIndex = entity.unit_number
	local compressedUnit = universe.compressedUnits[compressIndex]
	if not compressedUnit then
		return 0
	end
	if compressedUnit.count > 1 then
		if not compressedUnit.decompressing then
			addPackToEntry(newDecompressEntry(universe), compressedUnit)
		end
		return compressedUnit.count
	end
	universe.compressedUnits[compressIndex] = nil
	return 1
end

function squadCompression.squadDecompress(universe, surface, squad, group, cause, forceDecompress)
	if not surface then
		return
	end
	
	if (not squad) then
		if not group then
			return
		end
	elseif not forceDecompress then
		if not squad.compressed then
			return	
		end	
	end	
	
	if not group then
		group = squad.group
	end	
	if group and group.valid then
		-- packs are queued, not spawned here: processDecompressQueue releases them gradually
		local compressedUnits = universe.compressedUnits
		local entry
		for _, entity in pairs(group.members) do
			local compressIndex = entity.unit_number
			local compressedUnit = compressedUnits[compressIndex]
			if compressedUnit then
				if (compressedUnit.count > 1) then
                    if squad and squad.interrupted then compressedUnit.handoff=group.unique_id end
					if not compressedUnit.decompressing then
						if not entry then
							local groupId = group.unique_id
							entry = findDecompressEntry(universe, groupId)
								or newDecompressEntry(universe, groupId, squad and squad.settlers)
						end
						addPackToEntry(entry, compressedUnit)
					end
				else
					compressedUnits[compressIndex] = nil
				end
			end	
		end
	end	
	
	if squad then
		squad.compressed = nil
		squad.smoothCompressed = nil
		squad.compressTick = game.tick
		squad.decompressCause = cause
	end	
end

function squadCompression.processDecompressQueue(universe)
    importLegacyPack(universe)
    local list = universe.decompressSquads
    if not list or not list[1] then return end
    local _, byGroup = getDecompressList(universe)
    local tick = game.tick
    local budget = decompressAllowance(tick)
    local index = universe.decompressCursor or 1
    local visits = mMin(16, #list)
    local priority = universe.decompressPriority
    if priority and #list > 1 and list[index] ~= priority and tick % 2 == 0 then
        local attempts, done = processDecompressEntry(universe, priority, tick, 1)
        visits = visits - 1
        budget = budget - attempts
        if done then universe.decompressPriority = nil end
    end
    for _ = 1, visits do
        if budget <= 0 or #list == 0 then break end
        index = index > #list and 1 or index
        local entry = list[index]
        if entry.groupId and not byGroup[entry.groupId] then byGroup[entry.groupId] = entry end
        local attempts, done = processDecompressEntry(universe, entry, tick, budget)
        budget = budget - attempts
        if done then
            if entry.groupId and byGroup[entry.groupId] == entry then byGroup[entry.groupId] = nil end
            if entry == universe.decompressPriority then universe.decompressPriority = nil end
            local last = #list
            list[index] = list[last]
            list[last] = nil
        else
            index = index + 1
        end
    end
    universe.decompressCursor = index
end

-- Paranoidal: champions and hour bosses (libs/Champions.lua) and Big Monsters enemies (their script tracks them,
-- libs/ForeignEnemies.lua) are never packed or used as pack carriers
local function packable(entity, champions, packs, universe)
    if not (entity.valid and entity.type == "unit") then return false end
    if universe.pendingRollbacks and unitUtils.replacementBlocked(universe, entity) then return false end
    local id = entity.unit_number
    local pack = packs[id]
    return not (champions and champions[id]) and not (pack and pack.decompressing)
        and not isForeign(entity.name) and not entity.has_flag("not-in-kill-statistics")
end

local function packKey(entity)
    return entity.name .. ":" .. qualityName(entity)
end

local function squadCompress(map, squad, snapshot)
	if not squad then
		return
	end	
	if squad.compressed then
		return
	end	
	
	if squad.compressTick and ((game.tick - squad.compressTick) < 3600) then
		return
	end
		
    local group = squad.group
	if not group then
		return
	end	

    local surface = map.surface
    local groupPosition = group.position
    local x, y = positionToChunkXY(groupPosition)
	
	if squad.decompressCause and squad.decompressCause.valid then
		local causeRange = mathUtils.euclideanDistancePoints(x, y, squad.decompressCause.position.x, squad.decompressCause.position.y)
		if causeRange < 100 then
			return
		end
	end
	
	squad.decompressCause = nil
	squad.compressTick = game.tick
		
	local compressedUnits = map.universe.compressedUnits
	local compressedUnit	
	local compressedMembers = {}
	
    local members = snapshot or group.members
	local champions = championUnits(map.universe)
	if #members > 35 then
		for _, entity in pairs(members) do
            if packable(entity, champions, compressedUnits, map.universe) then
				local key = packKey(entity)
				if not compressedMembers[key] then
					compressedMembers[key] = {count = 0}
				end
				local id = entity.unit_number
				compressedUnit = compressedUnits[id]
				local cohort = compressedMembers[key]
				local count = compressedUnit and compressedUnit.count or 1
				if not cohort.carrier then
					cohort.carrier = entity
					cohort.count = count
					if compressedUnit then
						destroy_RenderingText(compressedUnit.textId)
						compressedUnits[id] = nil
					end
				elseif entity.destroy() then
					cohort.count = cohort.count + count
					if compressedUnit then
						destroy_RenderingText(compressedUnit.textId)
						compressedUnits[id] = nil
					end
				end
			end	
		end
        -- The representatives were chosen before any members were destroyed.
        for _, cohort in pairs(compressedMembers) do
            local entity = cohort.carrier
            if entity and entity.valid then
                local stackSize = cohort.count
                if stackSize > 1 then
					compressedUnits[entity.unit_number] = {count = stackSize, entity = entity}
					if squad.nonRampantSquad then
						compressedUnits[entity.unit_number].textId = draw_CompressedText(compressedUnits[entity.unit_number].count, surface, entity, {r = 0, g = 0.5, b = 0, a = 0.3})
					else
						compressedUnits[entity.unit_number].textId = draw_CompressedText(compressedUnits[entity.unit_number].count, surface, entity, compressedColor)
					end	
				end	
			end	
		end
		squad.compressed = true

--		game.print("compressed: + "..unitsCounter.." units [gps=" .. group.position.x .. "," .. group.position.y .."]")	-- DEBUG
	end	
end

-----------------
--  compressDatas
--	name1	10 biters											
--	name2	20											
--	name3	15											
--	name4	25											
--	name5	30											
--	membersToCompress = 100
--  compressedSize = 30											
--	==>	averageStackSize = 4
--	result:									
--  name1	3			4	3	3						10
--  name2	5			4	4	4	4	4				20
--  name3	4			4	4	4	3					15
--  name4	7			4	4	4	4	3	3	3		25
--  name5	8			4	4	4	4	4	4	3	3	30
--  		27											100
local function squadSmoothCompress(map, squad, compressedSize, snapshot)
	if not squad then
		return
	end	
	if not compressedSize then
		return
	end	
	if squad.smoothCompressed then
		return
	end
	
    local group = squad.group
	if not group then
		return
	end	
	
    local members = snapshot or group.members
	-- A fully packed squad can be a single carrier: it unfolds up to compressedSize units here.
	if not squad.compressed and #members < (compressedSize + 5) then
		return
	end
	
	if not squad.compressed and (squad.compressTick and ((game.tick - squad.compressTick) < 3600)) then
		return
	end
	
	local compressedUnits = map.universe.compressedUnits		
	local compressedUnit	
    local surface = group.surface	

	------------------
	local compressDatas = {}
	local membersToCompress = 0
	local unitsCounter = 0	-- debug
	
	local champions = championUnits(map.universe)
	for _, entity in pairs(members) do
		if packable(entity, champions, compressedUnits, map.universe) then
			local key = packKey(entity)
			if not compressDatas[key] then
				compressDatas[key] = {count = 0, entities = {}, unitSample = entity}
			end
			compressedUnit = compressedUnits[entity.unit_number]
			if compressedUnit then
				compressDatas[key].count = compressDatas[key].count + compressedUnit.count
				membersToCompress = membersToCompress + compressedUnit.count
				destroy_RenderingText(compressedUnit.textId)
				compressedUnits[entity.unit_number] = nil
			else
				compressDatas[key].count = compressDatas[key].count + 1
				membersToCompress = membersToCompress + 1
			end	
			local entities = compressDatas[key].entities
			entities[#entities+1] = entity
		end	
	end
	local averageStackSize = mCeil(membersToCompress/compressedSize)
	for entityName, compressData in pairs(compressDatas) do
		compressData.maxStacks = mCeil(compressData.count / averageStackSize)
		
		local entities = compressData.entities
		local unitsToCreate = compressData.maxStacks - #entities
		local unitSample = compressData.unitSample
		if unitsToCreate > 0 and canCreateUnitOnSurface(unitSample.name, surface) then
			for i = 1, unitsToCreate do
				local newEntity = surface.create_entity({
									name = unitSample.name,
									quality = qualityName(unitSample),
									position = surface.find_non_colliding_position(unitSample.name, unitSample.position, 12, 0.5) or unitSample.position,
									direction = unitSample.direction,
									force = unitSample.force,
									})
                if newEntity and newEntity.valid then
                    if not joinReleased(group, surface, newEntity) then
                        -- Don't destroy a unit already taken by another group.
                        local commandable = newEntity.valid and newEntity.commandable
                        if newEntity.valid and ((commandable and commandable.parent_group) or not newEntity.destroy()) then
                            compressData.count = compressData.count - 1
                        end
                        break
                    end
                    entities[#entities + 1] = newEntity
                end
			end
		elseif unitsToCreate < 0 then
			for i = #entities, (compressData.maxStacks + 1), -1 do
				if entities[i].destroy() then table.remove(entities, i) end
			end
		end	
		
		local unitsCounted = 0
		for i = #entities, 1, -1 do
			local entity = entities[i]
			local stackSize = mCeil((compressData.count - unitsCounted) / i)
			unitsCounted = unitsCounted + stackSize
			if (stackSize > 1) and entity and entity.valid then
				compressedUnits[entity.unit_number] = {count = stackSize, entity = entity}
					if squad.nonRampantSquad then
						compressedUnits[entity.unit_number].textId = draw_CompressedText(compressedUnits[entity.unit_number].count, surface, entity, {r = 0, g = 0.5, b = 0, a = 0.3})
					else
						compressedUnits[entity.unit_number].textId = draw_CompressedText(compressedUnits[entity.unit_number].count, surface, entity, smthCompressedColor)
					end	
				unitsCounter = unitsCounter + stackSize -- debug
			end	
		end
	end	
	------------------	
	
	squad.compressed = true
	squad.smoothCompressed = true
	-- if unitsCounter > 0 then
		-- game.print("squadSmoothCompress: compressed: + "..unitsCounter.." units [gps=" .. group.position.x .. "," .. group.position.y .."]")	-- debug		
	-- end	
end

function squadCompression.processCompression(map, squad, chunk, fullCompressAllowed, debugMessages, snapshot)
	if not map then
		return
	end	
	if chunk and (chunk ~= -1) then
		if not squad.compressed then
			if (chunk[PLAYER_PHEROMONE] < PLAYER_PHEROMONE_GENERATOR_AMOUNT * 0.008) then	-- ~6 chunks
				if fullCompressAllowed and (chunk[BASE_DETECTION_PHEROMONE] < 4000) then	-- ~9+ chunks from turrets/radars (was 3138, ~12+)
					squadCompress(map, squad, snapshot)
				elseif (chunk[BASE_DETECTION_PHEROMONE] < 5000) then
					local squadSize = 100
					if map.universe.squadCount < 5 then
						squadSize = 100
					else
						squadSize = mMax(20, mCeil(500 / (map.universe.squadCount)))
					end
					squadSmoothCompress(map, squad, squadSize, snapshot)
				end
			else
				squad.compressTick = game.tick
			end	
		else
			if (chunk[BASE_DETECTION_PHEROMONE] > 7000) or (chunk[PLAYER_PHEROMONE] > PLAYER_PHEROMONE_GENERATOR_AMOUNT * 0.04) then	-- ~ 4 chunks
				if debugMessages then
					game.print("processCompression: отряд №"..squad.groupNumber.." отряд разжат [gps=" .. squad.group.position.x .. "," .. squad.group.position.y .."]")	-- debug
				end
				squadCompression.squadDecompress(map.universe, map.surface, squad)	
			elseif (not squad.smoothCompressed) and (chunk[BASE_DETECTION_PHEROMONE] > 4300) then	-- ~8 chunks; above the full-compression threshold (was 3874)
				local squadSize = 100
				if map.universe.squadCount < 5 then
					squadSize = 100
				else
					squadSize = mMax(20, mCeil(500 / (map.universe.squadCount)))
				end
				
				if debugMessages then
					game.print("processCompression: отряд №"..squad.groupNumber.." отряд плавно сжат [gps=" .. squad.group.position.x .. "," .. squad.group.position.y .."]")	-- debug
				end	
				squadSmoothCompress(map, squad, squadSize)	-- squadFullToSmoothCompress
			end	
		end	
	end
end

-- DEBUG
-- local renderColor = {0, 1, 0}
-- local renderColor2 = {1, 0, 0}


function squadCompression.nonRampantCompressedSquads(universe)
	local map
	local u = 0
	for i, squad in pairs(universe.nonRampantCompressedSquads) do
		u = u + 1
		map = squad.map
        local group = squad.group
        if group and group.valid and map and universe.maps[group.surface.index] == map then
			squadCompression.processCompression(map, squad, getChunkByPosition(map, squad.group.position), false, false)	-- debug	, true
			-- debug
			-- rendering.draw_circle{color = renderColor, filled = false, radius = 0.5, width = 2, target  = squad.group.position, surface = squad.group.surface, time_to_live = 600}
			-- rendering.draw_text{text = tostring(u), surface = squad.group.surface, target = squad.group.position, color = renderColor2, scale = 3, time_to_live = 600}
        else
            if group and group.valid then
                squadCompression.squadDecompress(universe, group.surface, squad, group, nil, true)
            end
            squad.compressed = nil
        end
		if not squad.compressed then
			universe.nonRampantCompressedSquads[i] = nil
		end	
	end
end

function squadCompression.onUnitKilled(universe, surface, entity, eventForce, cause)
	if (not entity) or not (entity.valid) then
		return
	end
	local compressedUnits = universe.compressedUnits
	local compressedUnit = compressedUnits[entity.unit_number]
	if not compressedUnit then
		return
	end	

    compressedUnits[entity.unit_number] = nil
    destroy_RenderingText(compressedUnit.textId)
    compressedUnit.entity, compressedUnit.textId = nil, nil
    compressedUnit.count = compressedUnit.count - 1 -- the actual casualty
    if compressedUnit.count < 1 then return end

    local spawn = {name = entity.name, position = entity.position, direction = entity.direction,
                   force = entity.force, quality = qualityName(entity)}
    local parent=entity.commandable and entity.commandable.parent_group
    local newEntity
    if canCreateUnitOnSurface(spawn.name, surface) then newEntity = surface.create_entity(spawn) end
    local group=recipient(universe,compressedUnit,parent)
    if not (newEntity and newEntity.valid) then
        detach(universe, compressedUnit, surface, spawn, group, game.tick + 30)
        return
    end

    local joined = joinReleased(group, surface, newEntity)
    if compressedUnit.count > 1 then
        if not joined and (group or not newEntity.valid or (newEntity.commandable and newEntity.commandable.parent_group)) then
            -- The replacement already exists (or was spent in a callback).
            -- Its refusal must not divert every subsequent release as well.
            compressedUnit.count = compressedUnit.count - 1
            detach(universe, compressedUnit, surface, spawn, group, compressedUnit.retryTick)
        else
            compressedUnit.entity = newEntity
            compressedUnit.textId = draw_CompressedText(compressedUnit.count, surface, newEntity)
            compressedUnits[newEntity.unit_number] = compressedUnit
            if not joined or not universe.maps[surface.index] then
                squadCompression.decompressUnit(universe, surface, newEntity)
            end
        end
    end

    if eventForce and eventForce.name ~= "enemy" and cause and cause.valid then
        if newEntity.valid then addImmunity(universe, newEntity, game.tick + 5) end
        local incomingRange = mathUtils.euclideanDistancePoints(spawn.position.x, spawn.position.y, cause.position.x, cause.position.y)
        if group and group.valid then
            local squad = universe.groupNumberToSquad[group.unique_id] or universe.nonRampantCompressedSquads[group.unique_id]
            if incomingRange < 70 then
                squadCompression.squadDecompress(universe, surface, squad, group, cause, true)
            end
        elseif incomingRange < 20 and newEntity.valid then
            squadCompression.decompressUnit(universe, surface, newEntity)
        end
    end
end

function squadCompression.onUnitPreKilled(universe, surface, entity, eventForce, cause)
	local compressedUnits = universe.compressedUnits
	local compressedUnit = compressedUnits[entity.unit_number]
	if not compressedUnit then
		return
	end	

	if compressedUnit.count < 2 then
		compressedUnits[entity.unit_number] = nil
	else
		destroy_RenderingText(compressedUnit.textId)
		
		entity.health = entity.max_health		
		compressedUnit.count = compressedUnit.count - 1
		if compressedUnit.count > 1 then
			compressedUnit.textId = draw_CompressedText(compressedUnit.count, surface, entity)	
		end

        if canCreateUnitOnSurface(entity.name, surface) then
            local newEntity = surface.create_entity({
                name = entity.name,
                quality = qualityName(entity),
                position = entity.position,
                direction = entity.direction,
                force = entity.force,
            })
            if newEntity and newEntity.valid then newEntity.health = 0 end
        end
		
		if eventForce and (eventForce.name ~= "enemy") and cause and cause.valid then
			local incomingRange = mathUtils.euclideanDistancePoints(entity.position.x, entity.position.y, cause.position.x, cause.position.y)
			local group = (entity.commandable and entity.commandable.parent_group)
			if group and group.is_unit_group then
				local squad = universe.groupNumberToSquad[group.unique_id] or universe.nonRampantCompressedSquads[group.unique_id]
				if incomingRange < 70 then
					squadCompression.squadDecompress(universe, surface, squad, group, cause, true)
				end
			elseif incomingRange < 20 then
				squadCompression.decompressUnit(universe, surface, entity)
			end
		end	
		
	end
end


function squadCompression.removeOneTickImmunity(universe, tick)
 	for i,entityData in pairs(universe.oneTickImmunityUnits) do
		if tick >= entityData.tick then
			local entity = entityData.entity
			if entity and entity.valid then
				entity.destructible = true
			end
			universe.oneTickImmunityUnits[i] = nil
		end
	end
end

function squadCompression.checkCompressedUnitsList(universe)
	if universe then
		local compressedUnits = universe.compressedUnits		
		for compressedIndex, compressedUnit in pairs(compressedUnits) do
			if (not compressedUnit.entity) or (not compressedUnit.entity.valid) then  
				compressedUnits[compressedIndex] = nil
			end	
		end
	end	
end

squadCompressionG = squadCompression
return squadCompression

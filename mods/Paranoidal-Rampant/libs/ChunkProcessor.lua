if (chunkProcessorG) then
    return chunkProcessorG
end
local chunkProcessor = {}

-- imports

local chunkUtils = require("ChunkUtils")
local constants = require("Constants")
local baseUtils = require("BaseUtils")
local mapUtils = require("MapUtils")
local chunkQueue = require("ChunkQueue")
local chunkPropertyUtils = require("ChunkPropertyUtils")
local CHUNK_SIZE = constants.CHUNK_SIZE
local changeEntityAndUpdateDynamicRates = baseUtils.changeEntityAndUpdateDynamicRates
local getDynamicRates = baseUtils.getDynamicRates

-- Tagged jobs keep a surface index and generation, not a retired map graph.
-- Continue to read the old map reference for untagged worlds and saved work.
local function pendingFor(data, map)
    if data.generation then return data.generation == map.baseGeneration end
    return data.map == map
end

function chunkProcessor.queueGeneratedChunk(map, x, y)
    local index = map.surface.index
    local key = "x"..x.."y"..y.."m"..index
    local pending = map.universe.pendingChunks
    if not pending[key] or not pendingFor(pending[key], map) then
        if map.baseGeneration then
            pending[key] = {x = x, y = y, index = index, generation = map.baseGeneration}
        else
            pending[key] = {x = x, y = y, map = map}
        end
    end
end

function chunkProcessor.cancelGeneratedChunk(map, x, y)
    local key = "x"..x.."y"..y.."m"..map.surface.index
    map.universe.pendingChunks[key] = nil
end

chunkProcessor.queuePassScan = chunkUtils.queuePassScan

local function scanGenerated(map, x, y, tick, refresh)
    local area = map.universe.area
    local top, bottom = area[1], area[2]
    top[1], top[2] = x, y
    bottom[1], bottom[2] = x + CHUNK_SIZE, y + CHUNK_SIZE
    local chunk = mapUtils.getChunkByXY(map, x, y)
    if chunk ~= -1 then
        if refresh then
            chunkUtils.mapScanPlayerChunk(chunk, map)
            chunkUtils.mapScanEnemyChunk(chunk, map)
            chunkUtils.mapScanResourceChunk(chunk, map)
        end
    else
        local fresh = chunkUtils.createChunk(x, y)
        chunk = chunkUtils.initialScan(fresh, map, tick, fresh)
        if chunk == -1 or not chunkPropertyUtils.canAssign(map, fresh, fresh) then
            mapUtils.discardChunkState(map, fresh)
        else
            local column = map[x]
            if not column then
                column = {}
                map[x] = column
            end
            column[y] = chunk
            chunkQueue.append(map, chunk)
        end
    end
end

function chunkProcessor.indexExistingChunks(map, tick)
    if not map.indexing then return end
    local iterator = map.chunkIterator
    if not (iterator and iterator.valid) then
        iterator = map.surface.get_chunks()
        map.chunkIterator = iterator
    end
    for _ = 1, 8 do
        local position = iterator()
        if not position then
            map.chunkIterator, map.indexing = nil, nil
            return
        end
        local x, y = position.x * CHUNK_SIZE, position.y * CHUNK_SIZE
        if map.surface.is_chunk_generated(position) then
            -- on_chunk_generated, if pending, owns the delayed RSO scan.
            local key = "x"..x.."y"..y.."m"..map.surface.index
            local pending = map.universe.pendingChunks[key]
            if not pending or not pendingFor(pending, map) then scanGenerated(map, x, y, tick, false) end
        end
    end
end

function chunkProcessor.processPendingChunks(universe, tick, spareIndex)
    -- Factorio iterates these non-numeric keys in insertion order. A repeated
    -- request keeps its place. Reserve up to two existing pass jobs; lend any
    -- spare slots to generation only when the eight-slot indexer is idle.
    local pending = universe.pendingChunks
    local limit = 2
    if spareIndex and next(pending) then
        local passes = universe.chunkToPassScan
        local key = next(passes)
        if not key then limit = 4 elseif not next(passes, key) then limit = 3 end
    end
    local visited = 0
    for key, data in pairs(pending) do
        local map, x, y
        if type(key) == "table" then -- generated events persisted by older versions
            local surface = key.surface
            map = surface and surface.valid and universe.maps[surface.index]
            x, y = key.area.left_top.x, key.area.left_top.y
        elseif data.generation then
            map, x, y = universe.maps[data.index], data.x, data.y
            if map and not pendingFor(data, map) then map = nil end
        else
            map, x, y = data.map, data.x, data.y
        end
        pending[key] = nil
        if map and map.surface and map.surface.valid and universe.maps[map.surface.index] == map
                and map.surface.is_chunk_generated({x / CHUNK_SIZE, y / CHUNK_SIZE}) then
            scanGenerated(map, x, y, tick, true)
        end
        visited = visited + 1
        if visited >= limit then break end
    end
    return visited
end

function chunkProcessor.processScanChunks(universe, generated)
    -- Stale entries count against the same budget. Never accrue burst credit.
    local limit = generated and (4 - generated) or 2
    if limit <= 0 then return end
    local area = universe.area
    local top, bottom = area[1], area[2]
    local visited = 0
    local pending = universe.chunkToPassScan
    for key, data in pairs(pending) do
        pending[key] = nil
        if type(data) == "table" then
            local x, y = data[1], data[2]
            local map = universe.maps[data[3]]
            local chunk = map and mapUtils.getChunkByXY(map, x, y)
            if chunk and chunk ~= -1 and (not data[4] or data[4] == chunk) then
                top[1], top[2] = x, y
                bottom[1], bottom[2] = x + CHUNK_SIZE, y + CHUNK_SIZE
                if chunkUtils.chunkPassScan(chunk, map) == -1 then
                    mapUtils.removeChunkFromMap(map, chunk)
                end
            end
        end
        visited = visited + 1
        if visited >= limit then break end
    end
end

function chunkProcessor.processPendingMutations(universe)
    local queue = universe.pendingMutations
    local pending = queue.entities
    local id = universe.pendingMutationsIterator
    if not (id and pending[id]) then id = next(pending) end
    if not id then
        universe.pendingMutationsIterator = nil
        if queue.chunks and next(queue.chunks) then queue.chunks = {} end -- orphaned legacy counters
        return
    end
    local lastBase, rates
    for _ = 1, 100 do
        local job = pending[id]
        local following = next(pending, id)
        pending[id] = nil
        -- Older queues also tracked overlapping chunks. These keys no longer
        -- gate new work: unit_number uniquely owns a pending mutation.
        if job.chunkIndex then queue.chunks[job.chunkIndex] = nil end
        local map, entity, base = universe.maps[job.surfaceIndex], job.entity, job.base
        local changed
        if universe.NEW_ENEMIES and map and base and base.thisIsRampantEnemy
                and base.changingEntities and base.mapGeneration == map.baseGeneration
                and entity and entity.valid and entity.surface == map.surface and entity.force.name == "enemy" then
            local chunk = mapUtils.getChunkByPosition(map, entity.position)
            if chunk ~= -1 and (not job.chunk or job.chunk == chunk) and job.ownerEpoch == chunk.ownerEpoch
                    and chunkPropertyUtils.getChunkBase(map, chunk) == base and base.chunks[chunk]
                    and base.countsByCentre and not base.pendingCentres then
                if lastBase ~= base then
                    lastBase, rates = base, getDynamicRates(base)
                end
                changed = changeEntityAndUpdateDynamicRates(entity, rates, map, base)
            end
        end
        id = following
        if changed or not id then break end
    end
    universe.pendingMutationsIterator = id
    if not id and not next(pending) then
        universe.pendingMutations = {chunks = {}, entities = {}}
    end
end


chunkProcessorG = chunkProcessor
return chunkProcessor

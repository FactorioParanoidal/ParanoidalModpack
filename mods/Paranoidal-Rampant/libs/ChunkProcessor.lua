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

function chunkProcessor.queueGeneratedChunk(map, x, y)
    local key = "x"..x.."y"..y.."m"..map.surface.index
    local pending = map.universe.pendingChunks
    if not pending[key] or pending[key].map ~= map then
        pending[key] = {x = x, y = y, map = map}
    end
end

function chunkProcessor.cancelGeneratedChunk(map, x, y)
    local key = "x"..x.."y"..y.."m"..map.surface.index
    map.universe.pendingChunks[key] = nil
end

function chunkProcessor.queuePassScan(map, chunk)
    local key = "x"..chunk.x.."y"..chunk.y.."m"..map.surface.index
    local pending = map.universe.chunkToPassScan
    if not pending[key] or pending[key][4] ~= chunk then
        pending[key] = {chunk.x, chunk.y, map.surface.index, chunk}
    end
end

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
            if not pending or pending.map ~= map then scanGenerated(map, x, y, tick, false) end
        end
    end
end

function chunkProcessor.processPendingChunks(universe, tick)
    local pending = universe.pendingChunks
    local visited = 0
    for key, data in pairs(pending) do
        local map, x, y
        if type(key) == "table" then -- generated events persisted by older versions
            local surface = key.surface
            map = surface and surface.valid and universe.maps[surface.index]
            x, y = key.area.left_top.x, key.area.left_top.y
        else
            map, x, y = data.map, data.x, data.y
        end
        pending[key] = nil
        if map and map.surface and map.surface.valid and universe.maps[map.surface.index] == map
                and map.surface.is_chunk_generated({x / CHUNK_SIZE, y / CHUNK_SIZE}) then
            scanGenerated(map, x, y, tick, true)
        end
        visited = visited + 1
        if visited >= 2 then break end
    end
end

function chunkProcessor.processScanChunks(universe)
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
        if visited >= 2 then break end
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

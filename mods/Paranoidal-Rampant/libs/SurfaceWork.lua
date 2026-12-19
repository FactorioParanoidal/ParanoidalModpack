-- Independent service turns. No wall clock, shared activeMap changes or world scans.
local work = {}
local ceil, max, min = math.ceil, math.max, math.min

local function weight(map)
    return map.suspended and 1 or min(8, max(1, ceil(#map.processQueue / 128)))
end

-- The first row visits each map once. A map of weight w with k grants so far
-- is next due in row ceil(8*k/w). Queue only its next token, never the period.
-- Tokens carry no map or surface reference and are reused across rounds.
local function schedule(round, token)
    local row = ceil(8 * token.served / token.weight)
    local queue = round[row]
    if not queue then
        queue = {first = 1, last = 0}
        round[row] = queue
    end
    local n = queue.last + 1
    queue[n], queue.last = token, n
end

function work.resource(u)
    local maps, round = u.maps, u.resourceRound
    if not round then
        -- Finish an inherited B2 batch. A single map needs no interleaving.
        local map = maps[u.resourceSurface]
        if map and (u.resourceTurns or 0) > 0 then
            u.resourceTurns = u.resourceTurns - 1
            return map
        end
    end
    if round then
        -- At most seven row headers and one ticket per grant. A retired or
        -- sleeping target costs this opportunity, never a catch-up burst.
        while round.row > 0 and round.row < 8 do
            local queue = round[round.row]
            if queue and queue.last > 0 then
                local i = queue.first
                local token = queue[i]
                queue[i] = nil
                if i == queue.last then
                    queue.first, queue.last = 1, 0
                else
                    queue.first = i + 1
                end
                local map = maps[token.key]
                if not map or map.resourceTicket ~= token or map.suspended then return end
                token.served = token.served + 1
                if token.served < token.weight then schedule(round, token) end
                u.resourceSurface = token.key
                return map
            end
            round.row = round.row + 1
        end
    end
    if not round or round.row == 8 then
        local key, map = next(maps)
        if not map or not next(maps, key) then
            u.resourceRound, u.resourceSurface = nil, key
            u.resourceTurns = map and weight(map) - 1 or 0
            return map
        end
        round = round or {}
        u.resourceRound, u.resourceTurns = round, 0
        round.row, round.key = 0, key
    end

    local key = round.key
    local map = maps[key]
    if not map then round.row, round.key = 1, nil; return end
    round.key = next(maps, key)
    if not round.key then round.row = 1 end
    u.resourceSurface = key
    local w = weight(map)
    if w > 1 then
        local token = map.resourceTicket or {key = key}
        map.resourceTicket = token
        token.weight, token.served = w, 1
        schedule(round, token)
    end
    return map
end

-- One of sixteen existing opportunities (period 8) is reserved for each
-- independent circular pass. Sleep is not exclusion. A recently served map
-- yields the slot back: in particular, never systematically steal the only
-- active slot of a small map to visit the previous front a second time.
local cursors = {"indexTurn", "enemyTurn", "buildingTurn"}
local function ready(map, cursor)
    if cursor == "indexTurn" then return map.indexing end
    return #map.processQueue > 0 or (cursor == "buildingTurn" and map.playerDirtyChunks and next(map.playerDirtyChunks))
end

function work.survey(u, active, cursor, tick)
    local selected = active
    if tick % 128 < 8 then
        local maps = u.maps
        local key = u[cursor]
        if not key or not maps[key] then key = next(maps) end
        if not key then return active end
        u[cursor] = next(maps, key)
        local map = maps[key]
        if map ~= active and map.surface and map.surface.valid and ready(map, cursor)
                and (not map[cursor] or tick - map[cursor] > 128) then
            selected = map
        end
    end
    selected[cursor] = tick
    return selected
end

-- Capture a successor before unlinking it. Never call next with a dead key.
function work.retire(u, key)
    for i = 1, #cursors do
        local cursor = cursors[i]
        if u[cursor] == key then u[cursor] = next(u.maps, key) end
    end
    local round = u.resourceRound
    if round and round.key == key then
        round.key = next(u.maps, key)
        if not round.key then round.row = 1 end
    end
    if u.resourceSurface == key then u.resourceSurface, u.resourceTurns = nil, 0 end
end

return work

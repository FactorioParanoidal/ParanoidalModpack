--- Chunk coordinates use floor division, including west and north of zero.
local Position = require '__mferrari_lib__/stdlib/area/position'
Chunk = {}
local Chunk = Chunk
local floor = math.floor

function Chunk.from_position(position)
    local x, y = Position.xy(position)
    return {x = floor(x / 32), y = floor(y / 32)}
end

-- Surface queries use the far edge, not the last tile centre.
function Chunk.to_area(position)
    local x, y = Position.xy(position)
    x, y = x * 32, y * 32
    return {left_top = {x = x, y = y}, right_bottom = {x = x + 32, y = y + 32}}
end

local function index_for(surface, position, create)
    if type(surface) == 'string' or type(surface) == 'number' then surface = game.get_surface(surface) end
    fail_if_missing(surface, 'missing surface argument')
    local x, y = Position.xy(position)
    local indexes = storage._chunk_indexes
    local id = surface.index
    local rows = indexes and indexes[id]
    local row = rows and rows[x]
    local index = row and row[y]
    if index ~= nil or not create then return index end
    if not indexes then indexes = {}; storage._chunk_indexes = indexes end
    if not rows then rows = {}; indexes[id] = rows end
    if not row then row = {}; rows[x] = row end
    -- Keep the old 0-based IDs. They can still be referenced by tile data
    -- after the chunk's own data has been erased.
    index = storage._next_chunk_index or 0
    row[y] = index
    storage._next_chunk_index = index + 1
    return index
end

function Chunk.get_index(surface, position) return index_for(surface, position, true) end
function Chunk.find_index(surface, position) return index_for(surface, position, false) end

function Chunk.get_data(surface, position, default)
    local idx = index_for(surface, position, default ~= nil)
    if idx == nil then return end
    local data = storage._chunk_data
    local value = data and data[idx]
    if value == nil and default ~= nil then
        if not data then data = {}; storage._chunk_data = data end
        data[idx], value = default, default
    end
    return value, idx
end

function Chunk.set_data(surface, position, value)
    local idx = index_for(surface, position, value ~= nil)
    if idx == nil then return end
    local data = storage._chunk_data
    if not data then
        if value == nil then return end
        data = {}; storage._chunk_data = data
    end
    local previous = data[idx]
    data[idx] = value
    return previous
end

return Chunk

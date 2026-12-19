local Position = require '__mferrari_lib__/stdlib/area/position'
local Chunk = require '__mferrari_lib__/stdlib/area/chunk'
Tile = {}
local Tile = Tile
local floor = math.floor
local neighbours = {{0,-1}, {1,-1}, {1,0}, {1,1}, {0,1}, {-1,1}, {-1,0}, {-1,-1}}

function Tile.from_position(position)
    local x, y = Position.xy(position)
    return {x = floor(x), y = floor(y)}
end

function Tile.to_area(position)
    local tile = Tile.from_position(position)
    return {left_top = tile, right_bottom = Position.offset(tile, 1, 1)}
end

--- Clockwise from north. As in the original API, a positive name filter
-- takes precedence over the exclusion filter.
function Tile.adjacent(surface, position, diagonal, tile_name, different_tile)
    fail_if_missing(surface, 'missing surface argument')
    local x, y = Position.xy(position)
    local result = {}
    for i = 1, 8, diagonal and 1 or 2 do
        local offset = neighbours[i]
        local tx, ty = x + offset[1], y + offset[2]
        local include = true
        if tile_name or different_tile then
            local tile = surface.get_tile(tx, ty)
            include = tile and tile.valid and ((tile_name and tile.name == tile_name) or
                (not tile_name and tile.name ~= different_tile))
        end
        if include then result[#result + 1] = {x = tx, y = ty} end
    end
    return result
end

-- Preserve the existing x-major 0..1023 index within a chunk.
function Tile.get_index(position)
    local x, y = Position.xy(position)
    return (floor(x) % 32) * 32 + floor(y) % 32
end

local function bucket(surface, position, create)
    local chunk = Chunk.from_position(position)
    local index = (create and Chunk.get_index or Chunk.find_index)(surface, chunk)
    if index == nil then return end
    local tiles = storage._tile_data
    local values = tiles and tiles[index]
    if not values and create then
        if not tiles then tiles = {}; storage._tile_data = tiles end
        values = {}
        tiles[index] = values
    end
    return values, index
end

function Tile.get_data(surface, position, default)
    local values = bucket(surface, position, default ~= nil)
    if not values then return end
    local idx = Tile.get_index(position)
    local value = values[idx]
    if value == nil and default ~= nil then values[idx], value = default, default end
    return value
end

function Tile.set_data(surface, position, value)
    local values, chunk = bucket(surface, position, value ~= nil)
    if not values then return end
    local idx = Tile.get_index(position)
    local previous = values[idx]
    values[idx] = value
    if value == nil and not next(values) then storage._tile_data[chunk] = nil end
    return previous
end

return Tile

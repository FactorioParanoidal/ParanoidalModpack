local Grid = {}

--- A grid is defined by its size and offset
--- @class GridDefinition
--- @field name string
--- @field width number The width of each cell
--- @field height number The height of each cell

---@type GridDefinition
Grid.ChunkAligned = {
  name = "chunk-aligned",
  width = 32,
  height = 32,
}
local grid = Grid.ChunkAligned

--- A cell in a grid has a few important positions
--- @class GridCell
--- @field key number A unique hash for this cell
--- @field x number The x-coordinate in the grid
--- @field y number The y-coordinate in the grid
--- @field center MapPosition The center position of the cell in map coordinates

--- Simplified function described here; note the few inline optimizations on changes
--- @param x number
--- @param y number
--- @return number
local function storage_key(x, y)
  return (x + 1e7) * 1e7 + (y + 1e7)
end
Grid.cell_key = storage_key

-- Priority sets use coordinates and a key, not a separately allocated centre.
function Grid.priority_cell(position)
  local x, y = math.floor(position.x / 32), math.floor(position.y / 32)
  return { x = x, y = y, key = storage_key(x, y) }
end

---@param position MapPosition
---@return number
function Grid.key_from_map_position(position)
  local x = position.x / grid.width
  x = x - x % 1 -- fast floor
  local y = position.y / grid.height
  y = y - y % 1 -- fast floor
  return storage_key(x, y)
end

---@param position MapPosition
---@return GridCell
function Grid.from_map_position(position)
  local x = position.x / grid.width
  x = x - x % 1 -- fast floor
  local y = position.y / grid.height
  y = y - y % 1 -- fast floor
  local left = x * grid.width
  local top = y * grid.height
  return {
    key = storage_key(x, y),
    x = x,
    y = y,
    center = { x = left + (grid.width / 2), y = top + (grid.height / 2) }
  }
end

---@param position MapPosition
---@return GridCell
function Grid.from_cell_position(position)
  local left = position.x * grid.width
  local top = position.y * grid.height
  return {
    key = storage_key(position.x, position.y),
    x = position.x,
    y = position.y,
    center = { x = left + (grid.width / 2), y = top + (grid.height / 2) }
  }
end

return Grid

-- The surface neighbours of an underground belt do not include the paired end.
-- Keep the direction of that implicit edge when walking upstream or downstream.
local beltutil = {}
beltutil.belt_type_check = {
  ["transport-belt"] = true, ["underground-belt"] = true, splitter = true,
  loader = true, ["loader-1x1"] = true,
}

local function neighbours(belt, incoming, exclude, adjacent)
  local result = {}
  adjacent = adjacent or belt.belt_neighbours
  for _, other in ipairs(incoming and adjacent.inputs or adjacent.outputs) do
    if other.valid and not (exclude and exclude[other.unit_number]) then
      result[#result + 1] = other
    end
  end
  if belt.type == "underground-belt" and belt.belt_to_ground_type == (incoming and "output" or "input") then
    local other = belt.underground_belt_neighbour
    if other and other.valid and not (exclude and exclude[other.unit_number]) then
      result[#result + 1] = other
    end
  end
  return result
end

function beltutil.get_belt_inputs(belt, exclude) return neighbours(belt, true, exclude) end
function beltutil.get_belt_outputs(belt, exclude) return neighbours(belt, false, exclude) end

function beltutil.get_belt_connections(belt, exclude)
  local adjacent = belt.belt_neighbours
  return neighbours(belt, false, exclude, adjacent), neighbours(belt, true, exclude, adjacent)
end

-- A disconnected splitter exit or a blocked side-load can still contain items.
-- Enumerate the engine's lines, including buried ones, rather than inferring
-- emptiness from the number or orientation of adjacent entities.
local line_id = defines.transport_line
local splitter_lines = {
  line_id.left_line, line_id.right_line, line_id.secondary_left_line, line_id.secondary_right_line,
  line_id.left_split_line, line_id.right_split_line, line_id.secondary_left_split_line, line_id.secondary_right_split_line,
}
function beltutil.is_belt_empty(belt)
  if not (belt and belt.valid and beltutil.belt_type_check[belt.type]) then return false end
  -- A splitter has eight lines, not the two underground-only indices.
  local ids = belt.type == "splitter" and splitter_lines
  local count = ids and #ids or belt.get_max_transport_line_index()
  for i = 1, count do
    local line = belt.get_transport_line(ids and ids[i] or i)
    if not line.valid or #line > 0 then return false end
  end
  return count > 0
end

function beltutil.is_unfed_and_empty(belt)
  if belt.belt_neighbours.inputs[1] then return false end
  if belt.type == "underground-belt" and belt.belt_to_ground_type == "output" and belt.underground_belt_neighbour then
    return false
  end
  return beltutil.is_belt_empty(belt)
end

-- Only an ordinary straight belt has an unambiguous single receiving line.
-- The drill wait is bounded by the same timeout for all other geometries.
local directions = defines.direction
function beltutil.drop_is_empty(drill, belt)
  if belt.type ~= "transport-belt" or belt.belt_shape ~= "straight" then
    return beltutil.is_belt_empty(belt)
  end
  local pos, drop, dir = belt.position, drill.drop_position, belt.direction
  local left
  if dir == directions.north then left = drop.x < pos.x
  elseif dir == directions.south then left = drop.x > pos.x
  elseif dir == directions.east then left = drop.y < pos.y
  elseif dir == directions.west then left = drop.y > pos.y
  else return beltutil.is_belt_empty(belt) end
  local line = belt.get_transport_line(left and defines.transport_line.left_line or defines.transport_line.right_line)
  return line.valid and #line == 0
end

return beltutil

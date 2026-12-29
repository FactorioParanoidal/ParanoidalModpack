--[[
  Pass-through pipes for compatible assembling machines, applied after data-updates.
  Every "input" fluid box gets an input-output pair of connections on the north/south faces and every "output" box
  a pair on the east/west faces, so a row of machines can pass fluid through.

  Leave blacklisted machines, incompatible layouts and ports with special connection rules unchanged.
  Only assembling-machine prototypes are handled, not mining drills or pumpjacks.
]]

local CORNER_NUDGE = 0.175 -- corner connections move toward the centre so the alt-mode icons do not overlap
local EPS = 0.01
local NORTH, EAST, SOUTH, WEST = defines.direction.north, defines.direction.east, defines.direction.south,
    defines.direction.west

-- Cache only offsets, never the connection tables assigned to prototypes.
local face_layouts = {}
local function face_positions(size, count)
  local layouts = face_layouts[size]
  if not layouts then
    layouts = {}
    face_layouts[size] = layouts
  elseif layouts[count] then
    return layouts[count]
  end

  local half = (size - 1) / 2
  local offset = (size % 2 == 0) and 0.5 or 0
  -- Layout of the earlier releases, kept so that existing builds stay connected.
  local first = (size % count) - offset
  if first > half + EPS or first - 2 * (count - 1) < -half - EPS then
    -- It leaves the face on even sizes and on 9x9 with four boxes: centre the connections instead.
    first = (count - 1) - offset
  end
  local positions = {}
  for i = 0, count - 1 do
    local position = first - 2 * i
    if half > 0 and math.abs(math.abs(position) - half) < EPS then
      position = position > 0 and position - CORNER_NUDGE or position + CORNER_NUDGE
    end
    positions[i + 1] = position
  end
  layouts[count] = positions
  return positions
end

local function connection(x, y, direction)
  return { position = { x, y }, flow_direction = 'input-output', direction = direction }
end

local function coordinates(p)
  if type(p) == 'table' then return p.x or p[1], p.y or p[2] end
end

local function same_position(a, b)
  local ax, ay = coordinates(a)
  local bx, by = coordinates(b)
  return ax ~= nil and ay ~= nil and ax == bx and ay == by
end

-- A sparse array would make ipairs stop before a later (possibly special)
-- socket. Do not rewrite only the prefix of a modded machine's layout.
local function dense_count(list)
  if type(list) ~= 'table' then return nil end
  local count, last = 0, 0
  for k in pairs(list) do
    if type(k) == 'number' then
      if k < 1 or k % 1 ~= 0 then return nil end
      count = count + 1
      if k > last then last = k end
    end
  end
  if count == last then return count end
end

-- A fuel port keeps its own socket. Compare tiles and facing, not the fractional icon nudge.
local function fuel_ports_clear(fuel_box, half, xs, ys)
  local ports = fuel_box and fuel_box.pipe_connections
  local port_count = dense_count(ports)
  if not port_count then return false end
  local function occupied(position, direction, pose)
    local x, y = coordinates(position)
    if type(x) ~= 'number' or type(y) ~= 'number' then return true end
    -- Explicit positions are given in N/E/S/W poses. Rotate the point back to the north layout.
    if pose == 2 then x, y = y, -x
    elseif pose == 3 then x, y = -x, -y
    elseif pose == 4 then x, y = -y, x end

    local offsets = xs
    if direction == EAST or direction == WEST then x, y, offsets = y, x, ys
    elseif direction ~= NORTH and direction ~= SOUTH then return true end
    local edge = (direction == NORTH or direction == WEST) and -half or half
    -- At a tile boundary allow for MapPosition's 1/256-tile precision in either orientation.
    local radius = 0.5 + 1 / 256
    if not offsets or math.abs(y - edge) > radius then return false end
    for _, offset in ipairs(offsets) do
      local centre = math.floor(offset + half + 0.5) - half
      if math.abs(x - centre) <= radius then return true end
    end
    return false
  end

  for index = 1, port_count do
    local pipe = ports[index]
    local kind = pipe.connection_type or 'normal'
    if kind ~= 'linked' then -- linked ports have an ID rather than a physical socket
      if kind ~= 'normal' and kind ~= 'underground' then return false end
      if pipe.position then
        if occupied(pipe.position, pipe.direction) then return false end
      else
        for pose = 1, 4 do
          if occupied(pipe.positions and pipe.positions[pose], pipe.direction, pose) then return false end
        end
      end
      if pipe.alt_position or pipe.alt_direction then
        local ne = pipe.alt_position or pipe.position or pipe.positions[1]
        if occupied(ne, pipe.alt_direction or pipe.direction) then return false end
      end
    end
  end
  return true
end

-- Returns the new fluid boxes, or nil and the reason to skip the machine (nil reason: nothing to report).
local function passthrough_fluid_boxes(machine)
  local fluid_boxes = machine.fluid_boxes
  if not fluid_boxes then return nil end
  local box_count = dense_count(fluid_boxes)
  if not box_count then return nil, 'has a sparse fluid box list' end
  if machine.flags then
    for _, flag in pairs(machine.flags) do
      if flag == 'placeable-off-grid' then return nil, 'is not aligned to the tile grid' end
    end
  end

  local inputs, outputs = 0, 0
  for index = 1, box_count do
    local box = fluid_boxes[index]
    local production_type = box.production_type or 'none'
    if production_type == 'input' then
      inputs = inputs + 1
    elseif production_type == 'output' then
      outputs = outputs + 1
    else
      return nil, 'has a fluid box of production type "' .. production_type .. '"'
    end
    local ports = box.pipe_connections
    local port_count = dense_count(ports)
    if not port_count or not ports[1] then return nil, 'has missing or sparse pipe connections' end
    for port_index = 1, port_count do
      local pipe = ports[port_index]
      local connection_type = pipe.connection_type or 'normal'
      if connection_type ~= 'normal' then
        return nil, 'has a pipe connection of type "' .. connection_type .. '"'
      end
      if (pipe.flow_direction or 'input-output') == 'input-output' then
        return nil, 'already has input-output connections'
      end
      if pipe.flow_direction ~= production_type then
        return nil, 'has a port whose flow direction differs from its fluid box'
      end
      if pipe.direction ~= NORTH and pipe.direction ~= EAST and pipe.direction ~= SOUTH and pipe.direction ~= WEST then
        return nil, 'has a non-cardinal pipe connection'
      end
      -- There is no unambiguous mapping from special source ports to the generated pair.
      local category = pipe.connection_category
      if category and category ~= 'default' and
          not (type(category) == 'table' and #category == 1 and category[1] == 'default') then
        return nil, 'has a non-default pipe connection category'
      end
      if pipe.positions or (pipe.alt_direction and pipe.alt_direction ~= pipe.direction) or
          (pipe.alt_position and not same_position(pipe.alt_position, pipe.position)) then
        return nil, 'has orientation-specific pipe connections'
      end
      if pipe.hide_connection_info or (pipe.enable_working_visualisations and next(pipe.enable_working_visualisations)) then
        return nil, 'has pipe connection-specific visuals'
      end
    end
  end
  if inputs == 0 and outputs == 0 then return nil end

  local box = machine.collision_box
  if not box then return nil, 'has no collision box' end
  if (box.orientation or box[3] or 0) ~= 0 then return nil, 'has a rotated collision box' end
  local left, top = coordinates(box.left_top or box[1])
  local right, bottom = coordinates(box.right_bottom or box[2])
  if not (left and top and right and bottom) then return nil, 'has an unsupported collision box' end
  if math.abs(left + right) > EPS or math.abs(top + bottom) > EPS then
    return nil, 'has a collision box that is not centred'
  end
  local size, height = math.ceil(right - left), math.ceil(bottom - top)
  if (machine.tile_width or size) ~= size or (machine.tile_height or height) ~= height then
    return nil, 'has tile dimensions that do not match its collision box'
  end
  if size < 1 or size ~= height then return nil, 'does not occupy a square of whole tiles' end
  local per_face = size - math.ceil((size - 1) / 2)
  if inputs > per_face or outputs > per_face then
    return nil, 'has more fluid boxes than fit on one face'
  end

  local half = (size - 1) / 2
  local xs = inputs > 0 and face_positions(size, inputs)
  local ys = outputs > 0 and face_positions(size, outputs)
  local energy = machine.energy_source
  if energy and energy.type == 'fluid' and not fuel_ports_clear(energy.fluid_box, half, xs, ys) then
    return nil, 'cannot keep the generated layout clear of the fuel ports'
  end

  -- table.deepcopy of the entire array preserves aliasing. If a generator
  -- repeats one box table, the second port assignment would move the first as
  -- well. Copy each entry independently, retaining non-array metadata.
  local boxes = {}
  for key, value in pairs(fluid_boxes) do
    boxes[key] = type(value) == 'table' and table.deepcopy(value) or value
  end
  local i, o = 0, 0
  for index = 1, box_count do
    local box = boxes[index]
    if box.production_type == 'input' then
      i = i + 1
      local x = xs[i]
      local north, south = connection(x, -half, NORTH), connection(x, half, SOUTH)
      box.pipe_connections = x < 0 and { north, south } or { south, north }
    else
      o = o + 1
      local y = ys[o]
      box.pipe_connections = { connection(half, y, EAST), connection(-half, y, WEST) }
    end
  end
  return boxes
end

local changed = {}
for name, machine in pairs(data.raw['assembling-machine']) do
  if not appmod.blacklist[name] then
    local boxes, reason = passthrough_fluid_boxes(machine)
    if boxes then
      machine.fluid_boxes = boxes
      changed[#changed + 1] = name
    elseif reason then
      log('[INFO] APP: ' .. name .. ' ' .. reason .. '; skipped.')
    end
  end
end
table.sort(changed)
log('[INFO] APP: pass-through connections added to ' .. #changed .. ' machines: ' .. table.concat(changed, ', '))

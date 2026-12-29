local COPPER = defines.wire_connector_id.pole_copper
local PLAYER = defines.wire_origin.player
local LOOK_BACK = 4

local function root(parents, i)
  while parents[i] ~= i do
    parents[i] = parents[parents[i]]
    i = parents[i]
  end
  return i
end

local function join(parents, a, b)
  a, b = root(parents, a), root(parents, b)
  if a == b then return false end
  parents[b] = a
  return true
end

local function group(axis, value, node)
  local line = axis[value]
  if not line then line = {}; axis[value] = line end
  line[#line + 1] = node
end

local function on_selected_area(event, straight_only)
  if event.item ~= "power-grid-comb" or #event.entities < 2 then return end
  local player = game.get_player(event.player_index)
  if not (player and player.valid) then return end
  local nodes, by_unit, columns, rows = {}, {}, {}, {}
  local original, diagonal = {}, {}
  -- Only normal combing needs a second forest to decide which bridges must stay.
  local kept = not straight_only and {}
  for _, entity in ipairs(event.entities) do
    -- Preserve the Realistic Train Network exclusion. Ghost and external wires are never edited.
    if entity.valid and entity.type == "electric-pole" and entity.name ~= "ret-pole-wire"
        and entity.force == player.force and entity.surface == event.surface then
      local connector, unit = entity.get_wire_connector(COPPER, false), entity.unit_number
      if connector and connector.valid and unit and not by_unit[unit] then
        local i, pos = #nodes + 1, entity.position
        local node = {i = i, unit = unit, copper = connector, x = pos.x, y = pos.y}
        nodes[i], by_unit[unit] = node, node
        original[i] = i
        if kept then kept[i] = i end
        group(columns, node.x, node)
        group(rows, node.y, node)
      end
    end
  end
  if #nodes < 2 then return end

  -- A network ID can include a switch or an external route. Only actual copper
  -- links between the selected endpoints establish a local component.
  for _, a in ipairs(nodes) do
    for _, wire in pairs(a.copper.real_connections) do
      local target = wire.target
      local b = target.valid and target.wire_connector_id == COPPER and by_unit[target.owner.unit_number]
      if b and a.unit < b.unit then
        join(original, a.i, b.i)
        if a.x == b.x or a.y == b.y then
          -- A long axis-aligned link stays straight even with a pole in the middle.
          a.aligned, b.aligned = a.aligned or {}, b.aligned or {}
          a.aligned[b.i], b.aligned[a.i] = true, true
          if kept then join(kept, a.i, b.i) end
        elseif wire.origin == nil or wire.origin == PLAYER then
          local edge = {a = a, b = b}
          if kept then
            local dx, dy = a.x - b.x, a.y - b.y
            edge.length2 = dx * dx + dy * dy
          end
          diagonal[#diagonal + 1] = edge
        elseif kept then
          join(kept, a.i, b.i)
        end
      end
    end
  end

  if straight_only then
    -- This explicit mode may split a grid; it never removes script wires.
    for _, edge in ipairs(diagonal) do edge.a.copper.disconnect_from(edge.b.copper, PLAYER) end
  end

  local function line_pairs(axis, coord)
    local function before(a, b)
      if a[coord] == b[coord] then return a.unit < b.unit end
      return a[coord] < b[coord]
    end
    for _, line in pairs(axis) do
      if #line > 1 then
        table.sort(line, before)
        local last = {}
        for _, b in ipairs(line) do
          local component = root(original, b.i)
          local a = last[component]
          b.previous, last[component] = a, b
          -- A short-reach pole or full connector need not block the rest of
          -- the line. Limit work per endpoint, not just successful additions.
          for _ = 1, LOOK_BACK do
            if not a or (a.aligned and a.aligned[b.i]) then break end
            if a[coord] ~= b[coord] and a.copper.connect_to(b.copper, true, PLAYER) then
              if kept then join(kept, a.i, b.i) end
              break
            end
            a = a.previous
          end
        end
      end
    end
  end
  line_pairs(columns, "y")
  line_pairs(rows, "x")
  if straight_only then return end

  -- A failed attempt above never enters kept. Keep the shortest remaining
  -- original bridges and only remove a wire with a known alternative path.
  table.sort(diagonal, function(a, b)
    if a.length2 ~= b.length2 then return a.length2 < b.length2 end
    if a.a.unit ~= b.a.unit then return a.a.unit < b.a.unit end
    return a.b.unit < b.b.unit
  end)
  for _, edge in ipairs(diagonal) do
    if not join(kept, edge.a.i, edge.b.i) then
      edge.a.copper.disconnect_from(edge.b.copper, PLAYER)
    end
  end
end

script.on_event(defines.events.on_player_selected_area, function(event) on_selected_area(event, false) end)
script.on_event(defines.events.on_player_alt_selected_area, function(event) on_selected_area(event, true) end)

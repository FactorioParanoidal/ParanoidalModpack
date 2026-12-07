local COPPER = defines.wire_connector_id.pole_copper
local PLAYER = defines.wire_origin.player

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

local function on_selected_area(event, alt_mode)
  if event.item ~= "power-grid-comb" then return end
  local nodes, by_unit, columns, rows = {}, {}, {}, {}
  local original, kept, edges, candidates = {}, {}, {}, {}
  for _, entity in pairs(event.entities) do
    -- Preserve the Realistic Train Network exclusion. Ghost and external wires are never edited.
    if entity.valid and entity.type == "electric-pole" and entity.name ~= "ret-pole-wire" then
      local connector = entity.get_wire_connector(COPPER, false)
      local unit = entity.unit_number
      if connector and unit and not by_unit[unit] then
        local i, pos = #nodes + 1, entity.position
        local node = {i = i, unit = unit, copper = connector, x = pos.x, y = pos.y, edges = {}}
        nodes[i], by_unit[unit] = node, node
        original[i], kept[i] = i, i
        group(columns, node.x, node)
        group(rows, node.y, node)
      end
    end
  end
  if #nodes < 2 then return end

  for _, a in ipairs(nodes) do
    for _, wire in pairs(a.copper.real_connections) do
      local b = by_unit[wire.target.owner.unit_number]
      if b and a.i < b.i then
        -- Only connect poles already joined within the selection. A common network ID
        -- could instead be due to a power switch or a route outside the selection.
        join(original, a.i, b.i)
        if wire.origin == nil or wire.origin == PLAYER then
          if not a.edges[b.i] then
            local edge = {a = a, b = b}
            edges[#edges + 1], a.edges[b.i] = edge, edge
          end
        else
          join(kept, a.i, b.i)
        end
      end
    end
  end

  local function line_pairs(axis, coord)
    for _, line in pairs(axis) do
      if #line > 1 then
        table.sort(line, function(a, b)
          if a[coord] == b[coord] then return a.unit < b.unit end
          return a[coord] < b[coord]
        end)
        local last = {}
        for _, b in ipairs(line) do
          local component = root(original, b.i)
          local a = last[component]
          last[component] = b
          if a then
            if a.i > b.i then a, b = b, a end
            local edge = a.edges[b.i]
            if not edge then
              -- A coincident pair can appear in both axes; attempt it only once.
              a.edges[b.i] = true
              candidates[#candidates + 1] = {a = a, b = b}
            elseif edge ~= true then
              edge.straight = true
              join(kept, a.i, b.i)
            end
          end
        end
      end
    end
  end
  line_pairs(columns, "y")
  line_pairs(rows, "x")

  if alt_mode then
    -- Alternate combing explicitly keeps only straight player wires inside the selection.
    for _, edge in ipairs(edges) do
      if not edge.straight then edge.a.copper.disconnect_from(edge.b.copper, PLAYER) end
    end
  end

  for _, pair in ipairs(candidates) do
    if pair.a.copper.connect_to(pair.b.copper, true, PLAYER) then
      join(kept, pair.a.i, pair.b.i)
    end
  end
  if alt_mode then return end

  -- Prefer shorter original edges for any remaining gaps. Never risk a working
  -- bridge on an attempted replacement, or rely on when the engine updates IDs.
  local fallback = {}
  for _, edge in ipairs(edges) do
    if not edge.straight then
      local dx, dy = edge.a.x - edge.b.x, edge.a.y - edge.b.y
      edge.length2 = dx * dx + dy * dy
      fallback[#fallback + 1] = edge
    end
  end
  table.sort(fallback, function(a, b)
    if a.length2 ~= b.length2 then return a.length2 < b.length2 end
    if a.a.unit ~= b.a.unit then return a.a.unit < b.a.unit end
    return a.b.unit < b.b.unit
  end)
  for _, edge in ipairs(fallback) do
    if not join(kept, edge.a.i, edge.b.i) then
      edge.a.copper.disconnect_from(edge.b.copper, PLAYER)
    end
  end
end

script.on_event(defines.events.on_player_selected_area, function(event) on_selected_area(event, false) end)
script.on_event(defines.events.on_player_alt_selected_area, function(event) on_selected_area(event, true) end)

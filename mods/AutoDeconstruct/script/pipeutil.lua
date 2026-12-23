-- Replacement pipes for a depleted fluid drill. Build a footprint and select a
-- compatible prototype/quality before creating the first ghost. A plan is not
-- a guarantee that robots will have the stock or permission to build it.
local pipeutil = {}
local steps = {{1,0}, {-1,0}, {0,1}, {0,-1}}
local function key(x, y) return x .. ":" .. y end

-- Adjacency is meaningful only for ordinary one-tile pipes with a centre port
-- on every side. A directional or one-way valve is not a junction.
local function ordinary_pipe(proto)
  if proto.hidden or proto.tile_width ~= 1 or proto.tile_height ~= 1 or not proto.items_to_place_this then return end
  local boxes = proto.fluidbox_prototypes
  if not boxes or #boxes ~= 1 then return end
  local ports = boxes[1].pipe_connections
  if #ports ~= 4 then return end
  local categories, seen = {}, {}
  for _, name in ipairs(ports[1].connection_category) do categories[name] = true end
  for _, port in ipairs(ports) do
    if port.connection_type ~= "normal" or port.flow_direction ~= "input-output"
        or port.direction % 4 ~= 0 or seen[port.direction] then return end
    seen[port.direction] = true
    for _, pos in pairs(port.positions) do
      if pos.x ~= 0 or pos.y ~= 0 then return end
    end
    if #port.connection_category ~= #ports[1].connection_category then return end
    for _, name in ipairs(port.connection_category) do if not categories[name] then return end end
  end
  if next(categories) then return categories end
end

function pipeutil.cache_pipe_categories()
  local available, defaults, added = {}, {}, {}
  for name, proto in pairs(prototypes.get_entity_filtered{{filter="type", type="pipe"}}) do
    local categories = ordinary_pipe(proto)
    if categories then available[name] = categories end
  end
  for token in settings.global["autodeconstruct-pipe-name"].value:gmatch("[^,]+") do
    local name = token:match("^%s*(.-)%s*$")
    if available[name] then
      if not added[name] then defaults[#defaults+1], added[name] = name, true end
    elseif name ~= "" then
      -- A bad setting is a user warning, not a debug-only order failure.
      local message = {"autodeconstruct-err-pipe-name", name}
      log(message)
      for _, player in pairs(game.connected_players) do player.print(message) end
    end
  end
  -- Prototype compatibility and preference order change only on a rebuild.
  -- Tile, surface, network stock and quality checks still belong to each plan.
  local rank, ordered = {}, {}
  for i, name in ipairs(defaults) do rank[name] = i end
  for name in pairs(available) do ordered[#ordered+1] = name end
  table.sort(ordered, function(a, b)
    local ra, rb = rank[a] or math.huge, rank[b] or math.huge
    if ra == rb then return a < b end
    return ra < rb
  end)
  storage.pipe_to_category_map, storage.default_pipes = available, defaults
  storage.pipe_rank, storage.pipe_order = rank, ordered
  storage.category_to_pipe_map = nil
end

local function other_port(connection)
  local box_index, port_index = connection.target_fluidbox_index, connection.target_pipe_connection_index
  if not (box_index and port_index) then return end
  local box = connection.target.get_fluid_box_prototype(box_index)
  if not box then return end
  if box.object_name then return box.pipe_connections[port_index] end
  -- A crafting machine may merge several prototype fluid boxes into one.
  for _, part in ipairs(box) do
    local ports = part.pipe_connections
    if port_index <= #ports then return ports[port_index] end
    port_index = port_index - #ports
  end
end

function pipeutil.find_pipes_to_build(drill)
  local endpoints, box_count = {}, 0
  for i = 1, drill.fluids_count do
    local live = false
    for _, connection in pairs(drill.get_fluid_box_pipe_connections(i) or {}) do
      local target = connection.target
      if target then
        if not (target.valid and target.force == drill.force and target.surface == drill.surface) then return end
        if not live then live, box_count = true, box_count + 1 end
        local port = connection.connection_type == "normal" and other_port(connection)
        endpoints[#endpoints+1] = {position=connection.position, target=target, at=target.position,
          categories=port and port.connection_category or nil}
      end
    end
  end
  if #endpoints < 2 then return endpoints end
  -- Do not join separate fluidboxes or invent the category of an unknown port.
  if box_count ~= 1 then return end
  for _, endpoint in ipairs(endpoints) do if not endpoint.categories then return end end
  return endpoints
end

local function make_layout(drill, endpoints, y_first)
  local origin, surface, force = drill.position, drill.surface, drill.force
  local layout = {surface=surface, force=force, origin=origin, endpoints=endpoints, cells={}, order={}, needed=0}
  local centers = {}
  local function add(x, y)
    local id = key(x, y)
    if layout.cells[id] then return true end
    if x % 1 ~= 0.5 or y % 1 ~= 0.5 then return false end
    local pos = {x=x, y=y}
    local occupants = surface.find_entities_filtered{position=pos, type={"entity-ghost", "pipe"}}
    if #occupants > 1 then return false end
    local existing = occupants[1]
    if existing then
      if not existing.valid or existing.force ~= force or existing.to_be_deconstructed() then return false end
      local at = existing.position
      if at.x ~= x or at.y ~= y then return false end
      local name = existing.type == "entity-ghost" and existing.ghost_name or existing.name
      local quality = existing.quality.name
      if not storage.pipe_to_category_map[name] then return false end
      if layout.required and (layout.required ~= name or layout.quality ~= quality) then return false end
      layout.required, layout.quality = name, quality
    end
    if not existing or existing.type == "entity-ghost" then layout.needed = layout.needed + 1 end
    local cell = {position=pos, tile=surface.get_tile(math.floor(x), math.floor(y)), entity=existing}
    layout.cells[id], layout.order[#layout.order+1] = cell, cell
    if math.abs(x-origin.x) <= 0.5 and math.abs(y-origin.y) <= 0.5 then centers[#centers+1] = pos end
    return true
  end
  for _, endpoint in ipairs(endpoints) do
    local x, y = endpoint.position.x, endpoint.position.y
    if not add(x, y) then return end
    while math.abs(x-origin.x) > 0.5 or math.abs(y-origin.y) > 0.5 do
      local move_x = math.abs(x-origin.x) > 0.5 and (not y_first or math.abs(y-origin.y) <= 0.5)
      if move_x then x = x + (x > origin.x and -1 or 1)
      else y = y + (y > origin.y and -1 or 1) end
      if not add(x, y) then return end
    end
  end
  -- On even-sized drills the two innermost cells can touch only at a corner.
  local a, b = centers[1], centers[2]
  if #centers == 2 and a.x ~= b.x and a.y ~= b.y then
    if not add(a.x, b.y) and not add(b.x, a.y) then return end
  end
  return layout
end

local function fits(layout, proto, categories)
  for _, endpoint in ipairs(layout.endpoints) do
    local shared = false
    for _, category in ipairs(endpoint.categories) do
      if categories[category] then shared = true; break end
    end
    if not shared then return false end
  end
  for _, condition in ipairs(proto.surface_conditions or {}) do
    local value = layout.surface.get_property(condition.property)
    if value < condition.min or value > condition.max then return false end
  end
  local layers = proto.collision_mask.layers
  for _, cell in ipairs(layout.order) do
    for layer in pairs(layers) do if cell.tile.collides_with(layer) then return false end end
  end
  return true
end

-- Require a single stationary construction network to cover the actual plan.
-- Do not combine stock from separate networks at opposite ends of the drill.
local function networks_for(layout)
  local networks
  for _, cell in ipairs(layout.order) do
    local here = layout.surface.find_logistic_networks_by_construction_area(cell.position, layout.force)
    if not networks then
      networks = {}
      for _, network in ipairs(here) do
        for _, robot_cell in pairs(network.cells) do
          if not robot_cell.mobile then networks[#networks+1] = network; break end
        end
      end
    else
      for i = #networks, 1, -1 do
        local found = false
        for _, network in ipairs(here) do if network == networks[i] then found = true; break end end
        if not found then table.remove(networks, i) end
      end
    end
    if #networks == 0 then break end
  end
  return networks or {}
end

local function choose(layout)
  local categories, rank = storage.pipe_to_category_map, storage.pipe_rank
  local required = layout.required
  if required then
    if fits(layout, prototypes.entity[required], categories[required]) then return required, layout.quality end
    return
  end
  -- Index just the item prototypes that actually place these pipes. Neither
  -- their names nor their item counts need match the entity prototypes.
  local by_item, first = {}
  for _, name in ipairs(storage.pipe_order) do
    local proto = prototypes.entity[name]
    if fits(layout, proto, categories[name]) then
      first = first or name
      for _, item in pairs(proto.items_to_place_this) do
        if item.count > 0 and not by_item[item.name] then by_item[item.name] = {name=name, count=item.count} end
      end
    end
  end
  if not first then return end
  local chosen, quality, best_rank, best_count
  for _, network in ipairs(networks_for(layout)) do
    for _, item in pairs(network.get_contents()) do
      local placement = by_item[item.name]
      if placement and item.count >= layout.needed * placement.count then
        local name, count = placement.name, math.floor(item.count / placement.count)
        local priority = rank[name] or math.huge
        if name == first and item.quality == "normal" then return name, item.quality end
        if not chosen or priority < best_rank or (priority == best_rank and count > best_count) then
          chosen, quality, best_rank, best_count = name, item.quality, priority, count
        end
      end
    end
  end
  return chosen or first, quality or "normal"
end

local function matches(plan, cell)
  local e = cell.entity
  if not (e and e.valid and e.surface == plan.surface and e.force == plan.force and not e.to_be_deconstructed()) then return false end
  local name = e.type == "entity-ghost" and e.ghost_name or e.name
  local at = e.position
  return name == plan.name and e.quality.name == plan.quality and at.x == cell.position.x and at.y == cell.position.y
end

function pipeutil.discard_plan(plan)
  for _, cell in ipairs(plan.order) do
    if cell.created and matches(plan, cell) and cell.entity.type == "entity-ghost" then cell.entity.destroy() end
  end
end

function pipeutil.plan_uses_area(plan, box)
  for _, cell in ipairs(plan.order) do
    local p = cell.position
    if p.x + 0.5 > box.left_top.x and p.x - 0.5 < box.right_bottom.x
        and p.y + 0.5 > box.left_top.y and p.y - 0.5 < box.right_bottom.y then return true end
  end
  return false
end

function pipeutil.plan_is_connected(plan)
  if not (plan.surface.valid and plan.force.valid) then return false end
  for _, cell in ipairs(plan.order) do
    if not matches(plan, cell) then
      -- A build listener can revive a ghost synchronously. Adopt only an
      -- exact built replacement, never a new ghost owned by another script.
      if cell.entity and cell.entity.valid then return false end
      cell.entity, cell.created = plan.surface.find_entity(plan.name, cell.position), false
      if not matches(plan, cell) then return false end
    end
  end
  for _, endpt in ipairs(plan.endpoints) do
    local target = endpt.target
    if not (target.valid and target.force == plan.force and target.surface == plan.surface) then return false end
    local at = target.position
    if at.x ~= endpt.at.x or at.y ~= endpt.at.y then return false end
  end
  local first = plan.order[1]
  local seen, queue, i = {[first]=true}, {first}, 1
  while queue[i] do
    local pos = queue[i].position
    for _, d in ipairs(steps) do
      local other = plan.cells[key(pos.x+d[1], pos.y+d[2])]
      if other and not seen[other] then seen[other] = true; queue[#queue+1] = other end
    end
    i = i + 1
  end
  return #queue == #plan.order
end

function pipeutil.build_pipes(drill, endpoints)
  if not storage.pipe_order then pipeutil.cache_pipe_categories() end
  local plan
  for _, y_first in ipairs({false, true}) do
    plan = make_layout(drill, endpoints, y_first)
    if plan then
      plan.name, plan.quality = choose(plan)
      if plan.name then break end
    end
  end
  if not (plan and plan.name) then return end
  for _, cell in ipairs(plan.order) do
    if not (drill.valid and drill.surface == plan.surface and drill.force == plan.force) then break end
    if not cell.entity then
      -- An earlier raised event might have placed a conflicting plan here.
      local occupants = plan.surface.find_entities_filtered{position=cell.position, type={"entity-ghost", "pipe"}}
      if #occupants > 0 then
        if #occupants ~= 1 then break end
        cell.entity = occupants[1]
        if not matches(plan, cell) then break end
      else
        local ghost = plan.surface.create_entity{name="entity-ghost", position=cell.position, force=plan.force,
          inner_name=plan.name, quality=plan.quality, raise_built=true}
        cell.entity, cell.created = ghost, true
        if ghost and ghost.valid and not matches(plan, cell) then break end
      end
    end
  end
  if pipeutil.plan_is_connected(plan) then return plan end
  pipeutil.discard_plan(plan)
end

return pipeutil

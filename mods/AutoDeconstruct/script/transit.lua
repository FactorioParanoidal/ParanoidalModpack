-- Only direct neighbours of retained drills and outgoing orders are watched.
-- An order can disconnect a port before the drill is mined. Remember that edge
-- until destruction, but never use a remembered edge as proof of live routing.
local site = require("script.site")
local transit = {}
local GROUP_LIMIT = 64

function transit.mode()
  if not settings.global["autodeconstruct-remove-fluid-drills"].value then return "never" end
  return settings.global["autodeconstruct-fluid-drill-mode"].value
end

-- Nil count means unknown topology, not a free end. Never cross a pipe,
-- combine fluid boxes, or infer a connection from nearby tiles or fluid level.
local function connections(node)
  local drill, box, targets, count = node.drill, nil, nil, 0
  for i = 1, drill.fluids_count do
    local ports = drill.get_fluid_box_pipe_connections(i)
    if not ports then return end
    for _, port in pairs(ports) do
      local target = port.target
      if target then
        if port.connection_type ~= "normal" or (box and box ~= i) or not target.valid
            or target.force ~= node.force or target.surface ~= node.surface or target.type == "entity-ghost" then return end
        local id = target.unit_number
        if not id or id == node.unit or (targets and targets[id]) then return end
        if not targets then targets = {} end
        targets[id], box, count = target, i, count + 1
      end
    end
  end
  return count, targets
end

local function watch(graph, entity)
  local id = entity.unit_number
  local node = graph[id]
  if not node then
    node = site.snapshot(entity)
    node.registration = script.register_on_object_destroyed(entity)
    node.links = {}
    graph[id] = node
  end
  return node
end

local function unlink(graph, node, id)
  local other = graph[id]
  node.links[id], other.links[node.unit] = nil, nil
  if not next(other.links) then graph[id] = nil end
  return other
end

local function detach(graph, node, wake)
  graph[node.unit] = nil
  for id in pairs(node.links) do
    local other = unlink(graph, node, id)
    if wake and site.valid_drill(other) then wake(other.drill) end
  end
end

function transit.destroyed(event, wake)
  if event.type ~= defines.target_type.entity then return end
  local graph = storage.transit
  local node = graph and graph[event.useful_id]
  if not node or node.registration ~= event.registration_number then return end
  detach(graph, node, wake)
  return true
end

function transit.cancel(drill, player)
  local node = storage.transit and storage.transit[drill.unit_number]
  if node then
    node.waiting = nil
    -- An adjacent removal must not undo the player's cancellation.
    if player then node.cancelled = true end
  end
end

function transit.rebuild()
  if transit.mode() ~= "preserve" then storage.transit = nil; return end
  -- Keep notifications for marks that have already disconnected their ports.
  -- The rescan must qualify every member of a group again.
  local graph = storage.transit
  if not graph then return end
  for _, node in pairs(graph) do
    if node.drill.valid then node.waiting = nil else detach(graph, node) end
  end
end

-- A finite group without leaves can only carry transit to the outside if it
-- has at least two external connections. Require every drill to have reached
-- its own protected check. Re-read ports and eligibility in the ordering tick;
-- a new consumer, working drill, missing edge or excessive walk vetoes a cut.
local function closed(graph, first, order_mode)
  -- Reject open/frontier groups from the watch index before making a fresh
  -- native port query for every member. Non-drill endpoints are never walked.
  local queue, seen, outside = {first}, {[first.unit]=true}, false
  local i = 1
  while queue[i] do
    local degree = 0
    for id in pairs(queue[i].links) do
      degree = degree + 1
      if not seen[id] then
        local other = graph[id]
        if other.waiting then
          if #queue >= GROUP_LIMIT then return false end
          seen[id], queue[#queue+1] = true, other
        else
          local target = other.drill
          if outside or not target.valid or target.type == "mining-drill" or target.to_be_deconstructed() then return false end
          outside = true
        end
      end
    end
    if degree < 2 then return false end
    i = i + 1
  end
  -- The caller just checked the first drill and refreshed its links.
  for n = 2, #queue do
    local node = queue[n]
    if order_mode(node) ~= "preserve" then return false end
    local count, targets = connections(node)
    if not count or count < 2 then return false end
    for id in pairs(node.links) do
      if targets[id] ~= graph[id].drill then return false end
      count = count - 1
    end
    if count ~= 0 then return false end
  end
  return true
end

function transit.may_remove(job, order_mode)
  if not job.unit then return false end
  local graph = storage.transit
  local previous = graph and graph[job.unit]
  if previous then
    previous.waiting = nil
    for id in pairs(previous.links) do
      local neighbour = graph[id].drill
      if not neighbour.valid or neighbour.to_be_deconstructed() then return false end
    end
  end
  local count, targets = connections(job)
  local single
  if count == 1 then single = targets[next(targets)] end
  if not count or count == 0 or (single and single.type ~= "mining-drill") then
    if previous then detach(graph, previous) end
    return count ~= nil
  end
  if not graph then graph = {}; storage.transit = graph end
  local node = watch(graph, job.drill)
  if previous then
    -- Keep registrations and the neighbours' own cancellation state when
    -- refreshing a row after the end drill was removed.
    node.force, node.surface = job.force, job.surface
    node.position, node.direction, node.cancelled = job.position, job.direction, nil
    for id in pairs(node.links) do if not targets[id] then unlink(graph, node, id) end end
  end
  for id, target in pairs(targets) do
    local other = watch(graph, target)
    node.links[id], other.links[node.unit] = true, true
  end
  if count == 1 or closed(graph, node, order_mode) then return true end
  node.waiting = true
  return false
end

return transit

local beltutil = require("script.beltutil")
local site = require("script.site")
local fifo = require("script.queue")
local plan = {}
local CHECK_TIME, INACTIVITY_TIME, TIMEOUT = 15, 180, 1800

-- The drill check is retired as soon as its order is issued, but the belt
-- pass can outlive it. Cancellation must survive a later removal or re-mark.
local function remember(index, job)
  local drill = job.source
  local unit = drill and drill.valid and drill.unit_number
  if not unit or job.cancelled then return end
  job.source_unit = unit
  local orders = index[unit] or {}
  orders[#orders+1] = job
  index[unit] = orders
end

local function belt_orders()
  if not storage.belt_orders then
    -- Saved queues from before the index may contain several orders for
    -- the same drill. Bind them once, never during on_load.
    storage.belt_orders = {}
    for _, job in fifo.items, storage.drill_queue or {} do
      if job.belt_list then remember(storage.belt_orders, job) end
    end
  end
  return storage.belt_orders
end

function plan.cancel(drill)
  local index, unit = belt_orders(), drill.unit_number
  if not unit then return end
  for _, job in ipairs(index[unit] or {}) do
    if job.source == drill then job.cancelled = true end
  end
  index[unit] = nil
end

function plan.retire(job)
  -- A synchronous rebuild can have retained this same record mid-pass.
  job.cancelled = true
  local index, unit = storage.belt_orders, job.source_unit
  local orders = index and index[unit]
  if not orders then return end
  for i, order in ipairs(orders) do
    if order == job then table.remove(orders, i); break end
  end
  if not orders[1] then index[unit] = nil end
end

local function active(job)
  return site.accepted(job) and site.allowed(job.surface)
end

function plan.rebuild(previous)
  local queue, index = {}, {}
  storage.belt_orders = index
  if not previous or not settings.global["autodeconstruct-remove-belts"].value then return queue end
  for _, job in fifo.items, previous do
    if job.belt_list and fifo.first(job.belt_list) and job.tick and job.timeout and active(job) then
      -- Preserve the remaining list and original deadline, not a fresh walk
      -- of a possibly different network. Cancelled or unscoped lists retire.
      fifo.push(queue, job)
      remember(index, job)
    end
  end
  return queue
end

local function eligible(belt, job, wired, sources)
  if not site.removable(belt, job) or not belt.unit_number or not beltutil.belt_type_check[belt.type]
      or (not wired and belt.get_control_behavior()) then return false end
  if not sources then return not site.has_source(belt) end
  -- Failed branches can converge. Share producer searches only during the
  -- read-only discovery walk, never across ticks or calls to site.mark.
  local id = belt.unit_number
  if sources[id] == nil then sources[id] = site.has_source(belt) end
  return not sources[id]
end

-- Removing one of two opposite side feeders can turn a receiving belt and
-- change which lane the surviving branch uses. Leave that junction alone.
local function safe_output(start, outputs)
  local position = start.position
  for _, output in ipairs(outputs) do
    if output.type == "transport-belt" then
      local inputs = output.belt_neighbours.inputs
      if #inputs == 2 then
        for _, input in ipairs(inputs) do
          if input ~= start then
            local p = input.position
            if p.x == position.x or p.y == position.y then return false end
          end
        end
      end
    end
  end
  return true
end

-- An upstream branch is admitted as a group. No orders are issued during
-- discovery; marks are made only after the later output/ownership checks.
local function collect(start, job, wired, planned, sources)
  if not eligible(start, job, wired, sources) then return end
  local candidates, seen = {}, {[start.unit_number]=true}
  local outputs, inputs = beltutil.get_belt_connections(start, planned)
  if safe_output(start, outputs) then candidates[1] = start end
  while inputs[1] do
    local belt = table.remove(inputs)
    local id = belt.unit_number
    if not id then return end
    if not seen[id] then
      seen[id] = true
      if not eligible(belt, job, wired, sources) then return end
      candidates[#candidates+1] = belt
      for _, upstream in ipairs(beltutil.get_belt_inputs(belt, planned)) do
        if not seen[upstream.unit_number] then inputs[#inputs+1] = upstream end
      end
    end
  end
  return candidates, outputs
end

function plan.schedule(start, source)
  if not site.owned(start, source) or not start.unit_number or
      (start.type ~= "transport-belt" and start.type ~= "underground-belt" and start.type ~= "splitter") then return end
  local wired = settings.global["autodeconstruct-remove-wired-belts"].value
  local job = {force=source.force, surface=source.surface, source=source.drill, belt_list={},
    source_position=source.position, source_direction=source.direction,
    tick=game.tick+CHECK_TIME, timeout=game.tick+TIMEOUT}
  local downstream, queued, planned, sources = {start}, {[start.unit_number]=true}, {}, {}
  while downstream[1] do
    local next_belt = table.remove(downstream)
    if not planned[next_belt.unit_number] then
      local candidates, first_outputs = collect(next_belt, job, wired, planned, sources)
      if candidates then
        for _, belt in ipairs(candidates) do
          planned[belt.unit_number] = true
          job.belt_list[#job.belt_list+1] = belt
        end
        for _, belt in ipairs(candidates) do
          -- The branch start was read before we added these candidates.
          -- Recheck membership, but do not query its neighbours again.
          local outputs = belt == next_belt and first_outputs or beltutil.get_belt_outputs(belt, planned)
          for _, output in ipairs(outputs) do
            local id = output.unit_number
            if id and not planned[id] and not queued[id] then
              queued[id] = true
              downstream[#downstream+1] = output
            end
          end
        end
      end
    end
  end
  if job.belt_list[1] then
    remember(belt_orders(), job)
    fifo.push(storage.drill_queue, job)
  end
end

local function block(allowed, dependents, id)
  local queue, first = {id}, 1
  allowed[id] = nil
  while queue[first] do
    for _, downstream in ipairs(dependents[queue[first]] or {}) do
      if allowed[downstream] then
        allowed[downstream] = nil
        queue[#queue+1] = downstream
      end
    end
    first = first + 1
  end
end

-- At timeout stock may remain. A protected or newly connected input still
-- blocks its entire downstream path. Process source ends first; an order
-- refused by another handler cannot authorize the next belt in the chain.
local function finish(job, wired)
  local allowed, dependents, sources, waiting, ids = {}, {}, {}, {}, {}
  for _, belt in fifo.items, job.belt_list do
    if eligible(belt, job, wired) then
      local id = belt.unit_number
      allowed[id], waiting[id] = belt, 0
      ids[#ids+1] = id
    end
  end
  local blocked = {}
  for _, id in ipairs(ids) do
    for _, input in ipairs(beltutil.get_belt_inputs(allowed[id])) do
      if not input.to_be_deconstructed() then
        local parent = input.unit_number
        if allowed[parent] then
          local list = dependents[parent] or {}
          list[#list+1], dependents[parent] = id, list
          waiting[id] = waiting[id] + 1
        else blocked[#blocked+1] = id end
      end
    end
    if waiting[id] == 0 then sources[#sources+1] = id end
  end
  for _, id in ipairs(blocked) do if allowed[id] then block(allowed, dependents, id) end end
  local function mark(id)
    local belt = allowed[id]
    if not belt then return end
    if not eligible(belt, job, wired) then block(allowed, dependents, id); return end
    for _, input in ipairs(beltutil.get_belt_inputs(belt)) do
      if not input.to_be_deconstructed() and not allowed[input.unit_number] then
        block(allowed, dependents, id)
        return
      end
    end
    if not site.mark(belt, job) then block(allowed, dependents, id); return end
    allowed[id] = nil
    for _, downstream in ipairs(dependents[id] or {}) do
      waiting[downstream] = waiting[downstream] - 1
      if waiting[downstream] == 0 then sources[#sources+1] = downstream end
    end
  end
  local first = 1
  while sources[first] do
    if not active(job) or not settings.global["autodeconstruct-remove-belts"].value then return end
    mark(sources[first])
    first = first + 1
  end
  -- A closed loop has no first input. Preserve the timeout policy for loops.
  for _, id in ipairs(ids) do
    if allowed[id] then
      if not active(job) or not settings.global["autodeconstruct-remove-belts"].value then return end
      mark(id)
    end
  end
end

-- Return true when the queue entry can be retired. Legacy lists lacking an
-- initiating force are deliberately not authority to mark arbitrary belts.
function plan.step(job, tick)
  if not settings.global["autodeconstruct-remove-belts"].value or not active(job) then return true end
  if tick < job.tick then return false end
  local wired = settings.global["autodeconstruct-remove-wired-belts"].value
  if tick >= job.timeout then finish(job, wired); return true end
  local list, previous = job.belt_list
  for i, belt in fifo.items, list do
    if not site.owned(belt, job) or belt.to_be_deconstructed() then
      fifo.remove(list, i, previous)
      break
    elseif beltutil.is_unfed_and_empty(belt) then
      if eligible(belt, job, wired) and site.mark(belt, job) then
        job.timeout = math.max(job.timeout, tick + INACTIVITY_TIME)
      end
      fifo.remove(list, i, previous)
      break
    end
    previous = i
  end
  return not fifo.first(list)
end

return plan

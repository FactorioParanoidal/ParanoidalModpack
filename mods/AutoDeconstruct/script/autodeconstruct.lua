require("util")
local math2d = require("math2d")
local site = require("script.site")
local beltutil = require("script.beltutil")
local belt_plan = require("script.belt-plan")
local pipes = require("script.pipeutil")
local autodeconstruct = {}
local RESOURCE_CHECK_TIME, RESOURCE_EJECT_TIME, DECONSTRUCT_TIMEOUT = 15, 30, 1800
local cancelling_pipe_order

local function valid_job(job)
  local drill = job.drill
  if job.cancelled or not site.owned(drill, job) or drill.type ~= "mining-drill" then return false end
  local p = drill.position
  return p.x == job.position.x and p.y == job.position.y and drill.direction == job.direction
end

local function forget(job)
  if job.unit and storage.drill_jobs and storage.drill_jobs[job.unit] == job then
    storage.drill_jobs[job.unit] = nil
  end
end

local function new_job(drill)
  return {drill=drill, unit=drill.unit_number, force=drill.force, surface=drill.surface,
    position=drill.position, direction=drill.direction}
end

local function enqueue_check(job, due)
  local queue = storage.drill_queue
  local tail = queue[#queue]
  -- Group only adjacent checks with the same due tick. Saved legacy entries
  -- have no scoped flag and are not extended with a different record shape.
  if not (tail and tail.scoped and tail.tick == due and tail.checks) then
    tail = {tick=due, scoped=true, checks={}, first=1, last=0}
    queue[#queue+1] = tail
  end
  tail.last = tail.last + 1
  tail.checks[tail.last] = job
end

local function check_drill(drill)
  if not (drill and drill.valid and drill.type == "mining-drill") or storage.blacklist[drill.name] then return end
  local target = drill.mining_target
  if (target and target.valid and target.amount > 0) or drill.to_be_deconstructed() then return end
  local jobs = storage.drill_jobs or {}
  storage.drill_jobs = jobs
  local unit = drill.unit_number
  local current = unit and jobs[unit]
  local due = game.tick + RESOURCE_CHECK_TIME
  if current and current.drill == drill and valid_job(current) then
    -- Keep the later signal without adding a second removal job. If the first
    -- check still finds a working drill, its successor gets its full delay.
    current.latest = due
    return
  end
  local job = new_job(drill)
  if unit then jobs[unit] = job end
  enqueue_check(job, due)
end

local function names(setting)
  local found = {}
  for token in settings.global[setting].value:gmatch("[^%s,;]+") do
    if prototypes.entity[token] then found[token] = true end
  end
  return found
end

local function distance(offset)
  if not offset then return 0 end
  return math.max(math.abs(offset.x or offset[1]), math.abs(offset.y or offset[2]))
end

function autodeconstruct.init_globals()
  storage.blacklist = names("autodeconstruct-blacklist")
  storage.ore_blacklist = names("autodeconstruct-ore-blacklist")
  local reach, target_reach = 1, 1
  local types = {"mining-drill", "inserter", "assembling-machine", "furnace", "loader", "loader-1x1"}
  for _, proto in pairs(prototypes.get_entity_filtered{{filter="type", type=types}}) do
    if proto.type == "mining-drill" and not storage.blacklist[proto.name] then
      local visual = proto.radius_visualisation_specification
      local offset = distance(visual and visual.offset)
      for _, quality in pairs(prototypes.quality) do
        local radius = proto.get_mining_drill_radius(quality)
        if radius then reach = math.max(reach, radius + offset) end
      end
    end
    if proto.type == "inserter" then
      target_reach = math.max(target_reach, distance(proto.inserter_drop_position), distance(proto.inserter_pickup_position))
    elseif proto.type == "loader" or proto.type == "loader-1x1" then
      target_reach = math.max(target_reach, math.abs(proto.container_distance or 0) + proto.radius)
    else
      target_reach = math.max(target_reach, distance(proto.vector_to_place_result))
    end
  end
  -- math2d.create_from_centre takes a width, not a radius.
  storage.max_radius = math.ceil(reach * 2) + 1
  storage.target_radius = math.ceil(target_reach * 2) + 1
  pipes.cache_pipe_categories()
  -- A rescan cannot rediscover an accepted drill order: marked and mined
  -- drills are skipped. Keep only the still-authorised belt passes.
  for _, job in pairs(storage.drill_jobs or {}) do job.cancelled = true end
  storage.drill_queue = belt_plan.rebuild(storage.drill_queue)
  storage.drill_jobs, storage.drill_check_batch = {}, nil
  for _, surface in pairs(game.surfaces) do
    if surface.valid and site.allowed(surface) then
      for _, drill in pairs(surface.find_entities_filtered{type="mining-drill"}) do check_drill(drill) end
    end
  end
end

function autodeconstruct.on_resource_depleted(event)
  local resource = event.entity
  if not (resource and resource.valid) or storage.ore_blacklist[resource.name]
      or resource.prototype.infinite_resource or not site.allowed(resource.surface) then return end
  local p = resource.position
  local area = math2d.bounding_box.create_from_centre(p, storage.max_radius)
  for _, drill in pairs(resource.surface.find_entities_filtered{area=area, type="mining-drill"}) do
    -- The prototype search bound includes larger and higher-quality drills;
    -- only wake a drill whose actual mining area contains the event.
    local bounds = drill.mining_area
    if p.x >= bounds.left_top.x and p.y >= bounds.left_top.y and p.x < bounds.right_bottom.x and p.y < bounds.right_bottom.y then
      check_drill(drill)
    end
  end
end

function autodeconstruct.on_cancelled_deconstruction(event)
  local drill = event.entity
  if not (drill and drill.valid) or drill == cancelling_pipe_order then return end
  local job = storage.drill_jobs and storage.drill_jobs[drill.unit_number]
  if job then job.cancelled = true; forget(job) end
  belt_plan.cancel(drill)
  -- A player cancellation takes precedence over a previously queued check.
  if not event.player_index then check_drill(drill) end
end

local function depleted(drill)
  if drill.status ~= defines.entity_status.no_minable_resources then return false end
  local target = drill.mining_target
  return not (target and target.valid and target.amount > 0)
end

local function drill_eligible(job)
  local drill = job.drill
  if not valid_job(job) or not site.allowed(job.surface) or not site.removable(drill, job) or not depleted(drill) then return false end
  if drill.fluids_count > 0 and not settings.global["autodeconstruct-remove-fluid-drills"].value then return false end
  if not settings.global["autodeconstruct-remove-wired"].value then
    if drill.get_circuit_network(defines.wire_connector_id.circuit_red)
        or drill.get_circuit_network(defines.wire_connector_id.circuit_green) then return false end
  end
  if settings.global["autodeconstruct-preserve-inserter-chains"].value and drill.burner and site.has_extractor(drill) then return false end
  return true
end

local function output_ready(job)
  -- Re-resolve the receiver and its point on every due attempt. No stale
  -- transport line, logistic point or replaced chest grants a cleanup order.
  local drop = site.drop_target(job.drill)
  if not site.owned(drop, job) or drop.to_be_deconstructed() then return true end
  if beltutil.belt_type_check[drop.type] then return beltutil.drop_is_empty(job.drill, drop) end
  if not site.containers[drop.type] then return true end
  local inv = drop.get_inventory(defines.inventory.chest)
  if not (inv and inv.valid) or inv.is_empty() then return true end
  if drop.type == "logistic-container" then
    local point = drop.get_logistic_point(defines.logistic_member_index.logistic_container)
    if point and point.valid and next(point.targeted_items_pickup) then return false end
  end
  return not site.has_extractor(drop)
end

local function same_output(job, drop, position)
  if not site.owned(drop, job) then return false end
  local p = drop.position
  if p.x ~= position.x or p.y ~= position.y then return false end
  return not job.drill.valid or site.drop_target(job.drill) == drop
end

local function order(job)
  if not drill_eligible(job) then return end
  local drill, force = job.drill, job.force
  local description = {name=drill.name, position=job.position, surface={name=job.surface.name}}
  local plan
  if drill.fluids_count > 0 and settings.global["autodeconstruct-build-pipes"].value then
    local endpoints = pipes.find_pipes_to_build(drill)
    if not endpoints then
      debug_message_with_position(description, "неподдерживаемая схема подключений, бур оставлен")
      return
    end
    if #endpoints >= 2 then
      plan = pipes.build_pipes(drill, endpoints)
      if not plan then
        debug_message_with_position(description, "не удалось соединить все точки планом труб, бур оставлен")
        return
      end
      -- Another listener may already have removed the drill. Do not remove
      -- a working bypass in that case or initiate any related cleanup.
      if not drill.valid or drill.to_be_deconstructed() then return end
      if not drill_eligible(job) then pipes.discard_plan(plan); return end
    end
  end
  local drop = job.output
  if not site.owned(drop, job) or site.drop_target(drill) ~= drop then drop = nil end
  local output_position = drop and drop.position
  local beacons = settings.global["autodeconstruct-remove-beacons"].value and drill.get_beacons()
  local ordered = drill.order_deconstruction(force)
  if not ordered or not site.accepted(job) then
    if plan and drill.valid and not drill.to_be_deconstructed() then pipes.discard_plan(plan) end
    if not ordered then msg_all({"autodeconstruct-err-specific", util.positiontostr(job.position) .. " " .. description.name}) end
    return
  end
  if plan and not pipes.plan_is_connected(plan) then
    if drill.valid then
      cancelling_pipe_order = drill
      drill.cancel_deconstruction(force)
      cancelling_pipe_order = nil
      if drill.valid and not drill.to_be_deconstructed() then pipes.discard_plan(plan) end
    end
    debug_message_with_position(description, "план труб нарушен, дополнительные заказы не выданы")
    return
  end
  if settings.global["autodeconstruct-remove-target"].value and same_output(job, drop, output_position)
      and site.containers[drop.type] and site.removable(drop, job) and not site.has_source(drop) then
    site.mark(drop, job, plan)
  end
  if not site.accepted(job) then return end
  site.remove_beacons(beacons, job, plan)
  if not site.accepted(job) then return end
  if settings.global["autodeconstruct-remove-belts"].value and same_output(job, drop, output_position) then
    belt_plan.schedule(drop, job)
  end
  if not drill.valid then return end
  if not plan then site.tiles(drill, job) end
  if site.accepted(job) and drill.valid and drill.burner then site.remove_feeders(drill, job, plan) end
end

local function dispatch_check(queue, entry, tick)
  local value = entry.check_drill or entry.checks[entry.first]
  local drill = entry.scoped and value.drill or value
  if drill.valid and tick < entry.tick then return false end
  if entry.checks and entry.first < entry.last then
    entry.checks[entry.first] = nil
    entry.first = entry.first + 1
  else
    entry.done = true
  end
  if not entry.scoped then
    -- Even an old check must join the per-drill index before becoming an
    -- order, otherwise cancellation and later depletion signals miss it.
    if drill.valid then check_drill(drill) end
    return true
  end
  local job = value
  if valid_job(job) and not drill.to_be_deconstructed() and not storage.blacklist[drill.name] then
    if depleted(drill) then
      job.tick = tick + RESOURCE_EJECT_TIME
      job.timeout = job.tick + DECONSTRUCT_TIMEOUT
      job.output = site.drop_target(drill)
      job.latest = nil
      queue[#queue+1] = job
      return true
    elseif job.latest and job.latest > tick then
      enqueue_check(job, job.latest)
      return true
    end
  end
  forget(job)
  return true
end

local function retire_or_repeat(job, tick)
  if job.latest and job.latest > tick and valid_job(job) and not job.drill.to_be_deconstructed() then
    job.tick, job.timeout, job.output = nil, nil, nil
    enqueue_check(job, job.latest)
  else forget(job) end
end

function autodeconstruct.process_queue()
  local queue, tick = storage.drill_queue, game.tick
  if not queue then return end
  storage.drill_check_batch = nil
  for i, entry in ipairs(queue) do
    if entry.check_drill or entry.checks then
      if dispatch_check(queue, entry, tick) then
        if entry.done then table.remove(queue, i) end
        return
      end
    elseif entry.drill then
      if not entry.force then
        -- Before scoped jobs existed, a saved order held a line/point but no
        -- authority for its receiver. Re-evaluate the drill as a new check.
        table.remove(queue, i)
        if entry.drill.valid then check_drill(entry.drill) end
        return
      end
      if not valid_job(entry) or entry.drill.to_be_deconstructed() then
        forget(entry)
        table.remove(queue, i)
        return
      end
      if tick >= entry.tick and (not depleted(entry.drill) or tick >= entry.timeout or output_ready(entry)) then
        table.remove(queue, i)
        order(entry)
        if storage.drill_queue == queue then retire_or_repeat(entry, tick) end
        return
      end
    elseif entry.belt_list then
      if belt_plan.step(entry, tick) then
        belt_plan.retire(entry)
        table.remove(queue, i)
        return
      end
      if storage.drill_queue ~= queue then return end
    else
      table.remove(queue, i)
      return
    end
  end
end

return autodeconstruct

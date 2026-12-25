-- What happens to a crashing robot: an ordered list of steps, each function(robot, ctx).
-- A step may make the robot invalid; the following steps are then skipped.
local shared = require("shared")
local model = require("scripts.model")
local stats = require("scripts.stats")

local M = {}

-- Set by control.lua: id of the custom event raised for every crash.
M.event_id = nil

local cargo_inventory = defines.inventory.robot_cargo
local chest_inventory = defines.inventory.chest

-- Prototype data, identical on every peer.
local cargo_classes
local function cargo_class(name)
  if not cargo_classes then
    local mod_data = prototypes.mod_data[shared.cargo_data]
    cargo_classes = mod_data and mod_data.data or {explosive = {}, flammable = {}}
  end
  if cargo_classes.explosive[name] then return "explosive" end
  if cargo_classes.flammable[name] then return "flammable" end
end

local wreck_items = {}
local function wreck_item(robot_name)
  local name = wreck_items[robot_name]
  if name == nil then
    name = shared.wreck_item_prefix .. robot_name
    if not prototypes.item[name] then name = false end
    wreck_items[robot_name] = name
  end
  return name
end

-- Safety coverage and what the cargo does: explosive cargo always detonates and loses a share of the stack,
-- flammable cargo catches fire unless Swarm safety covers the network.
local function inspect(robot, ctx)
  ctx.covered = ctx.busy <= model.safety_level(ctx.force) * shared.safety_per_level
  ctx.detonate, ctx.ignite, ctx.wreck = false, false, nil
  local cargo = robot.get_inventory(cargo_inventory)
  if not cargo or not settings.global[shared.setting_cargo].value then return end
  local stack = cargo[1]
  if not (stack and stack.valid_for_read) then return end
  local class = cargo_class(stack.name)
  if class == "explosive" then
    ctx.detonate = true
    local left = stack.count - math.ceil(stack.count * shared.explosive_loss)
    if left > 0 then
      -- Reducing a stack must not turn a partially spent magazine into a fresh one.
      local ammo = stack.is_ammo and stack.ammo
      local health, spoil_tick = stack.health, stack.spoil_tick
      stack.count = left
      if ammo and stack.ammo ~= ammo then stack.ammo = ammo end
      if stack.health ~= health then stack.health = health end
      if spoil_tick > game.tick and stack.spoil_tick ~= spoil_tick then stack.spoil_tick = spoil_tick end
    else
      stack.clear()
    end
  elseif class == "flammable" and not ctx.covered then
    ctx.ignite = true
  end
end

-- The cargo and the wreck item go into an indestructible wreck marked for deconstruction; the cargo stack is moved
-- as a whole, so quality, spoilage and item data stay. The wreck item is always of normal quality.
-- Without a wreck entity both are spilled.
local function drop(robot, ctx)
  local cargo = robot.get_inventory(cargo_inventory)
  local stack = cargo and cargo[1]
  local wreck_name = wreck_item(robot.name)
  if not ((stack and stack.valid_for_read) or wreck_name) then return end
  local surface, force, position = ctx.surface, ctx.force, robot.position
  local wreck = surface.create_entity{name = shared.wreck_entity, position = position, force = force,
    create_build_effect_smoke = false}
  if wreck then
    wreck.destructible = false
    local inventory = wreck.get_inventory(chest_inventory)
    if inventory and inventory.valid then
      -- An oversized cargo can occupy both slots; a plain wreck item can spill separately.
      if stack and stack.valid_for_read then inventory.transfer_from_stack(stack) end
      if wreck_name and inventory.insert{name = wreck_name, count = 1} == 1 then wreck_name = nil end
    end
  end
  -- Mark ground items only after removing their originals: orders can invoke other mods immediately.
  local ground, debris
  if stack and stack.valid_for_read then
    ground = surface.spill_item_stack{position = position, stack = stack, allow_belts = false,
      drop_full_stack = true, use_start_position_on_failure = true}
    if ground[1] then stack.clear() end
  end
  if wreck_name then
    debris = surface.spill_item_stack{position = position, stack = {name = wreck_name, count = 1},
      allow_belts = false, drop_full_stack = true, use_start_position_on_failure = true}
  end
  if ground and ground[1] and ground[1].valid then ground[1].order_deconstruction(force) end
  if not (force.valid and surface.valid) then return end
  if debris and debris[1] and debris[1].valid then debris[1].order_deconstruction(force) end
  if not (force.valid and surface.valid) then return end
  -- This can raise on_marked_for_deconstruction synchronously. Finish all
  -- transfers before a listener can mine the wreck or invalidate the robot.
  if wreck and wreck.valid then
    wreck.order_deconstruction(force)
    if wreck.valid then ctx.wreck = wreck end
  end
end

-- Dangerous cargo has separate cooldowns, so an ordinary crash cannot mask a fire or detonation.
local function alert(robot, ctx)
  local wreck = ctx.wreck
  if not (wreck and wreck.valid) then return end
  local force_index, surface_index = ctx.force.index, ctx.surface.index
  local danger = ctx.detonate and "explosive" or (ctx.ignite and "fire" or nil)
  if danger then
    storage.cargo_alerts = storage.cargo_alerts or {}
    local forces = storage.cargo_alerts
    forces[force_index] = forces[force_index] or {}
    local surfaces = forces[force_index]
    surfaces[surface_index] = surfaces[surface_index] or {}
    local last = surfaces[surface_index]
    if last[danger] and game.tick - last[danger] < shared.danger_alert_interval then return end
    last[danger] = game.tick
  else
    local last = storage.alerts[force_index]
    if not last then
      last = {}
      storage.alerts[force_index] = last
    end
    if last[surface_index] and game.tick - last[surface_index] < shared.alert_interval then return end
    last[surface_index] = game.tick
  end
  local icon = {type = "entity", name = robot.name}
  local message = {danger and ("pra.alert-crash-" .. danger) or "pra.alert-crash", robot.prototype.localised_name}
  for _, player in pairs(ctx.force.connected_players) do
    if player.mod_settings[shared.setting_alerts].value then
      player.add_custom_alert(wreck, icon, message, true)
    end
  end
end

local function notify(robot, ctx)
  stats.add(ctx.force.index)
  alert(robot, ctx)
  if M.event_id then
    script.raise_event(M.event_id, {robot = robot, force = ctx.force, surface_index = ctx.surface.index,
      busy = ctx.busy, wreck = ctx.wreck, covered = ctx.covered, detonated = ctx.detonate, ignited = ctx.ignite})
  end
end

-- The robot leaves the network and counts as lost for its force; as a neutral robot killed without a cause it
-- raises no death alert (MxlChievements "Air Crash" counts exactly these deaths).
local function explode_and_die(robot, ctx)
  local force, surface, position = ctx.force, ctx.surface, robot.position
  force.get_kill_count_statistics(surface).on_flow(robot, -1)
  robot.force = "neutral"
  if not ctx.covered then
    surface.create_entity{name = shared.explosion_entity, position = position, force = "neutral"}
  end
  if ctx.detonate then
    surface.create_entity{name = shared.cargo_explosion_entity, position = position, force = "neutral"}
  end
  if ctx.ignite and prototypes.entity[shared.fire_entity] then
    surface.create_entity{name = shared.fire_entity, position = position, force = "neutral"}
  end
  if robot.valid then robot.die() end
end

M.steps = {inspect, drop, notify, explode_and_die}

function M.run(robot, ctx)
  local steps = M.steps
  for i = 1, #steps do
    steps[i](robot, ctx)
    if not robot.valid or not ctx.force.valid or not ctx.surface.valid
      or robot.force ~= ctx.force or robot.surface ~= ctx.surface then return end
  end
end

return M

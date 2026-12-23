-- Swaps locomotives of a stopped train between the normal and the MU prototype.
-- The engine cannot change the prototype of an entity, so each locomotive is destroyed and created
-- again in the same place. Everything the player can see is carried over: quality, health, colour,
-- name, flags, driver, open GUIs, fuel (with the burning item and heat), equipment, item requests,
-- couplings, and the schedule, group and mode of the train.
local M = {}

local consist = require("script.consist")
local signature = require("script.fuel-categories")

-- A late prototype edit may have changed just one side of the pair. Do not
-- dismantle a locomotive when its grid or burner cannot be transferred intact.
local function compatible(base, other)
  if not other or other.type ~= "locomotive" then return false end
  local items, replacements = base.items_to_place_this, other.items_to_place_this
  if not (items and items[1] and replacements and replacements[1]) then return false end
  -- A late change to the health limit would turn a swap into a repair or
  -- an irreversible loss of health. The MU multiplier only changes power.
  for quality in pairs(prototypes.quality) do
    if base.get_max_health(quality) ~= other.get_max_health(quality) then return false end
  end
  local a, b = base.grid_prototype, other.grid_prototype
  if (a and a.name) ~= (b and b.name) then return false end
  a, b = base.burner_prototype, other.burner_prototype
  if not a or not b then return not a and not b end
  if a.fuel_inventory_size ~= b.fuel_inventory_size or a.burnt_inventory_size ~= b.burnt_inventory_size then
    return false
  end
  local from = signature(base)
  return from ~= nil and from ~= "" and from == signature(other)
end

-- Compatibility only depends on the loaded prototypes. Deferred trains can
-- wait for many polling cycles; don't reread both burners on every visit.
local pairs_cache = {}
function M.compatible(entity, target)
  local name = entity.name
  local known = pairs_cache[name]
  if not known then known = {}; pairs_cache[name] = known end
  if known[target] == nil then known[target] = compatible(entity.prototype, prototypes.entity[target]) end
  return known[target]
end

-- Moves an inventory into a script inventory. The caller must pass the result to unstash.
local function stash(inventory)
  if not (inventory and inventory.valid) or #inventory == 0 then return end
  local saved = {}
  if inventory.supports_bar() then saved.bar = inventory.get_bar() end
  if inventory.is_filtered() then
    saved.filters = {}
    for i = 1, #inventory do saved.filters[i] = inventory.get_filter(i) end
  end
  if not inventory.is_empty() then
    local copy = game.create_inventory(#inventory)
    saved.copy = copy
    for i = 1, #inventory do
      local source = inventory[i]
      if source.valid_for_read then copy[i].transfer_stack(source) end
    end
    saved.incomplete = not inventory.is_empty()
  end
  return saved
end

-- Never repeat a drop on an ambiguous engine result. A spill can be partial;
-- report the unaccounted amount, not the whole stack as lost or delivered.
local function drop(surface, position, stack, force)
  local name, expected = stack.name, stack.count
  local quality = type(stack.quality) == "string" and stack.quality or stack.quality.name
  local delivered = 0
  if surface.valid then
    local results = surface.spill_item_stack({position = position, stack = stack, allow_belts = false,
      drop_full_stack = true, use_start_position_on_failure = true})
    for _, entity in pairs(results or {}) do
      local result = entity.valid and entity.stack
      if result and result.valid_for_read and result.name == name and result.quality.name == quality then
        delivered = delivered + result.count
      end
    end
  end
  if delivered < expected then
    log("MUTC: unconfirmed spill: " .. name .. " (" .. quality .. ") x " .. (expected - delivered))
    if force.valid then
      force.print({"mutc.spill-incomplete", name, quality, expected - delivered, position.x, position.y})
    end
  end
  return math.min(expected, delivered)
end

-- Keep an unconfirmed native remainder out of circulation. Even if the
-- surface vanished we can retain the original quality and instance data.
-- Never automatically repeat a spill: a missing receipt is not a debit.
local function retire_copy(copy, surface, position, force)
  if copy.is_empty() then copy.destroy(); return end
  local conflicts = storage.mutc_undelivered or {}
  storage.mutc_undelivered = conflicts
  conflicts[#conflicts + 1] = {inventory = copy, tick = game.tick, position = position,
    surface = surface.valid and surface.index or nil, force = force.valid and force.index or nil}
end

-- Puts stashed stacks back slot by slot, inserts what fits and spills the rest once.
local function unstash(saved, inventory, surface, position, force)
  if not saved then return end
  local usable = inventory and inventory.valid
  if usable and saved.filters and inventory.supports_filters() then
    for i, filter in pairs(saved.filters) do
      if i <= #inventory and inventory.can_set_filter(i, filter) then inventory.set_filter(i, filter) end
    end
  end
  -- Restore the bar last. It can cover already occupied slots, and moving
  -- those stacks is not a new insertion requested by the player.
  local bar = usable and saved.bar and inventory.supports_bar() and math.min(saved.bar, #inventory + 1)
  local copy = saved.copy
  if not copy then
    if bar then inventory.set_bar(bar) end
    return
  end
  if bar then inventory.set_bar() end
  for i = 1, #copy do
    local stack = copy[i]
    if stack.valid_for_read and usable then
      if i <= #inventory then inventory[i].transfer_stack(stack) end
      if stack.valid_for_read then
        -- A partial stack can contain metadata. Never manufacture the remainder
        -- from a count returned by bulk insertion.
        for slot = 1, #inventory do
          if not stack.valid_for_read then break end
          local dest = inventory[slot]
          if slot ~= i and (not dest.valid_for_read or (dest.name == stack.name and dest.quality == stack.quality)) then
            dest.transfer_stack(stack)
          end
        end
      end
    end
    if stack.valid_for_read then
      local delivered = drop(surface, position, stack, force)
      if delivered == stack.count then stack.clear()
      elseif delivered > 0 then stack.count = stack.count - delivered end
    end
  end
  retire_copy(copy, surface, position, force)
  if bar and inventory.valid then inventory.set_bar(bar) end
end

local function save_burner(burner)
  if not burner then return nil end
  local burning = burner.currently_burning
  return {
    burning = burning and {name = burning.name.name, quality = burning.quality.name},
    remaining = burner.remaining_burning_fuel,
    heat = burner.heat,
    fuel = stash(burner.inventory),
    burnt = stash(burner.burnt_result_inventory),
  }
end

local function restore_burner(saved, burner, surface, position, force, inventory_only)
  if not saved then return end
  if burner and not inventory_only then
    -- Explicit nil clears any initial fuel provided by the replacement.
    burner.currently_burning = saved.burning
    if saved.burning then burner.remaining_burning_fuel = saved.remaining end
    burner.heat = saved.heat
  end
  unstash(saved.fuel, burner and burner.inventory, surface, position, force)
  unstash(saved.burnt, burner and burner.burnt_result_inventory, surface, position, force)
end

local function save_grid(grid)
  if not (grid and grid.valid) then return nil end
  local list = {inhibit = grid.inhibit_movement_bonus}
  for _, equipment in pairs(grid.equipment) do
    local ghost = equipment.type == "equipment-ghost"
    local interface = equipment.type == "electric-energy-interface-equipment"
    list[#list + 1] = {
      name = ghost and equipment.ghost_name or equipment.name,
      quality = equipment.quality.name,
      position = equipment.position,
      ghost = ghost,
      energy = equipment.energy,
      shield = equipment.shield,
      remove = equipment.to_be_removed,
      interface = interface and {buffer = equipment.electric_buffer_size, production = equipment.power_production,
                                 usage = equipment.power_usage} or nil,
      burner = save_burner(equipment.burner),
    }
  end
  return list
end

local function restore_grid(list, grid, surface, position, force)
  if not list then return end
  if grid and grid.valid then grid.inhibit_movement_bonus = list.inhibit end
  for _, saved in ipairs(list) do
    local equipment = grid and grid.valid and grid.put({name = saved.name, quality = saved.quality,
                                                        position = saved.position, ghost = saved.ghost})
    if equipment then
      if saved.interface then
        equipment.electric_buffer_size = saved.interface.buffer
        equipment.power_production = saved.interface.production
        equipment.power_usage = saved.interface.usage
      end
      if not saved.ghost and equipment.max_energy > 0 then equipment.energy = saved.energy end
      if saved.shield and saved.shield > 0 then equipment.shield = saved.shield end
      restore_burner(saved.burner, equipment.burner, surface, position, force)
      if saved.remove then grid.order_removal(equipment) end
    else
      local item = not saved.ghost and prototypes.equipment[saved.name].take_result
      if item then
        drop(surface, position, {name = item.name, quality = saved.quality, count = 1}, force)
      end
      restore_burner(saved.burner, nil, surface, position, force)
    end
  end
end

local function save_requests(entity)
  local plans, direct = {}, entity.item_request_proxy
  local function append(proxy)
    if proxy and proxy.valid and proxy.proxy_target == entity and proxy.force == entity.force then
      plans[#plans + 1] = {insert = proxy.insert_plan, removal = proxy.removal_plan}
    end
  end
  -- The attached proxy need not be centered on a moved locomotive. Also
  -- retain independent script-created requests, but never the direct one twice.
  append(direct)
  for _, proxy in pairs(entity.surface.find_entities_filtered({name = "item-request-proxy", position = entity.position,
                                                               force = entity.force})) do
    if proxy ~= direct then append(proxy) end
  end
  return plans
end

local function incomplete(burner)
  return burner and ((burner.fuel and burner.fuel.incomplete) or (burner.burnt and burner.burnt.incomplete))
end

local function fully_stashed(saved)
  if incomplete(saved.burner) then return false end
  for _, entry in ipairs(saved.grid or {}) do
    if incomplete(entry.burner) then return false end
  end
  return true
end

-- Destruction can cause an immediate controller or driving-state change.
-- Never pull a driver back out of a vehicle selected by another listener.
local function driver_available(driver, surface, force)
  if not (driver and driver.valid and driver.force == force) then return false end
  if driver.object_name == "LuaPlayer" then
    return driver.physical_surface == surface and not driver.physical_vehicle
  end
  return driver.surface == surface and driver.type == "character" and not driver.vehicle
end

-- A refused creation is different from a created locomotive taken by a
-- synchronous listener. Only the former permits an original-prototype retry.
local function replace_one(old, name)
  local surface, position, force, quality = old.surface, old.position, old.force, old.quality
  local saved = {
    orientation = old.orientation,
    health = old.health,
    health_ratio = old.get_health_ratio(),
    color = old.color,
    backer_name = old.backer_name,
    copy_color = old.copy_color_from_train_stop,
    logistics = old.enable_logistics_while_moving,
    minable = old.minable_flag,
    destructible = old.destructible,
    operable = old.operable,
    last_user = old.last_user,
    driver = old.get_driver(),
    ends = consist.ends(old),
    unit = old.unit_number,
    burner = save_burner(old.burner),
    grid = save_grid(old.grid),
    requests = save_requests(old),
    viewers = {},
    item = old.prototype.items_to_place_this[1],
  }
  for _, player in pairs(game.connected_players) do
    if player.opened == old then saved.viewers[#saved.viewers + 1] = {player = player, force = player.force} end
  end

  local original_name = old.name
  if not fully_stashed(saved) or not old.destroy({raise_destroy = true}) then
    -- Only the inventory stacks left our custody. In particular, do not
    -- mint another engine or grid if a destroy listener has taken the old one.
    -- Stashing moved slots, not the current burn. A refused destruction
    -- must not restart that burn or overwrite a listener's new equipment.
    local retained = old.valid and force.valid and surface.valid and old.force == force and old.surface == surface
    local grid = retained and old.grid
    restore_burner(saved.burner, retained and old.burner, surface, position, force, true)
    for _, entry in ipairs(saved.grid or {}) do
      local equipment = grid and grid.valid and grid.get(entry.position)
      local matched = equipment and not entry.ghost and equipment.name == entry.name
          and equipment.quality.name == entry.quality
      restore_burner(entry.burner, matched and equipment.burner, surface, position, force, true)
    end
    return old.valid and old or nil, false
  end

  local function rebuild(prototype)
    if not surface.valid or not force.valid then return end
    return surface.create_entity({
      name = prototype, position = position, orientation = saved.orientation, force = force, quality = quality,
      snap_to_train_stop = false, create_build_effect_smoke = false,
    })
  end

  local new = rebuild(name)
  if not new and name ~= original_name then
    -- A rejected variant need not prevent rebuilding the original. This also keeps
    -- the burning fraction instead of manufacturing a fresh charged fuel item.
    new = rebuild(original_name)
  end
  local function ours()
    return new and new.valid and force.valid and surface.valid and new.force == force and new.surface == surface
  end
  -- Even a formerly occupied end must not pick up a different neighbour at a fork.
  if ours() then consist.trim(new, saved.ends) end
  if not ours() then
    if not new and saved.item then
      drop(surface, position, {name = saved.item.name, quality = quality.name, count = saved.item.count or 1,
        health = saved.health_ratio}, force)
    end
    restore_burner(saved.burner, nil, surface, position, force)
    restore_grid(saved.grid, nil, surface, position, force)
    if force.valid and surface.valid then
      local key = new and "mutc.replace-interrupted" or "mutc.replace-failed"
      force.print({key, saved.backer_name or "", position.x, position.y, surface.name})
    end
    return nil
  end

  new.health = saved.health
  if saved.color then new.color = saved.color end
  new.copy_color_from_train_stop = saved.copy_color
  new.enable_logistics_while_moving = saved.logistics
  new.minable_flag = saved.minable
  new.destructible = saved.destructible
  new.operable = saved.operable
  if saved.last_user and saved.last_user.valid then new.last_user = saved.last_user end
  restore_burner(saved.burner, ours() and new.burner, surface, position, force)
  restore_grid(saved.grid, ours() and new.grid, surface, position, force)
  for _, request in ipairs(saved.requests) do
    if not ours() then return nil end
    local proxy = surface.create_entity({name = "item-request-proxy", position = new.position, force = force, target = new,
                                         modules = request.insert, removal_plan = request.removal})
    if not (proxy and proxy.valid and proxy.proxy_target == new) and force.valid and surface.valid then
      -- Another mod may already have fulfilled the plan. Report, never
      -- replay a second insert or synthesize the requested items.
      force.print({"mutc.request-interrupted", position.x, position.y, surface.name})
    end
  end
  if not ours() then return nil end
  -- A rename raises on_entity_renamed immediately. Hand over the fuel,
  -- equipment and requests first; never replay them after a listener takes over.
  if saved.backer_name and new.backer_name ~= saved.backer_name then
    new.backer_name = saved.backer_name
    if not ours() then return nil end
  end
  if not new.get_driver() and driver_available(saved.driver, surface, force) then new.set_driver(saved.driver) end
  for _, viewer in ipairs(saved.viewers) do
    if not ours() then return nil end
    local player = viewer.player
    if player.valid and player.connected and viewer.force.valid and player.force == viewer.force
        and player.surface == surface and not player.opened and new.operable then player.opened = new end
  end
  if not ours() then return nil end
  -- Name providers and other listeners can distinguish a replacement from a fresh build.
  script.raise_event(defines.events.script_raised_built, {entity = new, mutc_name_restored = saved.backer_name ~= nil,
                                                         mutc_old_unit_number = saved.unit})
  if not ours() then return nil end
  return new, new.name == name and consist.same_ends(new, saved.ends)
end

-- Instant destroy/build, train and GUI events may invalidate the next entry.
-- Stop at the first discrepancy; never stamp a route on an unrelated component.
function M.batch(train, list, allowed, mode, dispatched)
  local saved = consist.capture(train)
  if not consist.can_rebuild(saved) then return train, false, true end
  local changed, complete, deferred = false, true, false
  for i, entry in ipairs(list) do
    local old = entry.entity
    if not old.valid or not train.valid or old.train ~= train or train.speed ~= 0 or old.force ~= saved.force
       or old.surface ~= saved.surface or (i > 1 and consist.whole(saved) ~= train) then
      complete = false
      break
    end
    if i > 1 and (not allowed(train, entry, mode) or not consist.recoverable(train, saved)) then
      complete, deferred = false, true
      break
    end
    local index = saved.positions[old.unit_number]
    if not index or saved.cars[index] ~= old then complete = false; break end
    local new, applied = replace_one(old, entry.name)
    if not new or not new.valid then
      changed, complete = true, false
      break
    end
    if new ~= old then changed = true end
    saved.cars[index] = new
    train = new.train
    if not applied or not train then complete = false break end
  end
  if changed then train = consist.restore(saved, dispatched) end
  return train, complete, deferred
end

return M

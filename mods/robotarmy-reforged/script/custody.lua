-- Entity destruction raises synchronous callbacks. A unit in transit is
-- not available for a second pickup, promotion or loading operation. No
-- reservation spans a tick or survives a save/load.
local locked = {}
local custody = {}

function custody.busy(number)
  return locked[number] ~= nil
end

function custody.destroy(unit)
  if not unit.valid then return false end
  local number = unit.unit_number
  if locked[number] then return false end
  locked[number] = true
  local removed = unit.destroy({raise_destroy = true})
  locked[number] = nil
  return removed
end

function custody.forget(number)
  storage.units[number], storage.kills[number] = nil, nil
  storage.mines[number], storage.mine_tick[number] = nil, nil
  storage.unit_squad[number] = nil
end

-- A synchronous destroy listener can switch a player's character, force or
-- controller. Never deliver a reserved item into the replacement inventory.
function custody.actor(player)
  return {player = player, character = player.character, controller = player.controller_type,
    force = player.force, surface = player.surface, inventory = player.get_main_inventory()}
end

function custody.current(actor)
  local player = actor.player
  return player.valid and player.controller_type == actor.controller and player.character == actor.character
    and player.force == actor.force and player.surface == actor.surface
    and player.get_main_inventory() == actor.inventory
end

-- A failed drop has no authorized alternate recipient. Keep only the
-- unconfirmed remainder, with no automatic respawn or second spill attempt.
local function retain(origin, stack, inventory)
  local list = storage.undelivered_returns or {}
  storage.undelivered_returns = list
  list[#list + 1] = {origin = origin, tick = game.tick, stack = stack, inventory = inventory}
end

local function dropped(surface, position, stack)
  if not (surface and surface.valid) then return 0 end
  local name, quality = stack.name, stack.quality
  if type(quality) ~= "string" then quality = quality.name end
  local drops = surface.spill_item_stack{position = position, stack = stack, enable_looted = true, allow_belts = false}
  local total = 0
  for _, entity in pairs(drops) do
    local item = entity.valid and entity.stack
    if item and item.valid_for_read and item.name == name and item.quality.name == quality then
      total = total + item.count
    end
  end
  return total
end

-- Plain item definitions only. The caller has already debited any direct
-- delivery to the player. A partial batch must not consume later batches.
function custody.spill(surface, origin, stack)
  local item, left = prototypes.item[stack.name], stack.count
  if item and prototypes.quality[stack.quality] then
    while left > 0 do
      stack.count = math.min(left, item.stack_size)
      local delivered = math.min(stack.count, dropped(surface, origin.position, stack))
      left = left - delivered
      if delivered < stack.count then break end
    end
  end
  if left > 0 then
    stack.count = left
    retain(origin, stack)
  end
end

-- A tagged single pod is not reconstructible from an ItemWithQualityCount.
function custody.spill_pod(surface, origin, holder)
  if dropped(surface, origin.position, holder[1]) == 1 then holder.destroy()
  else retain(origin, nil, holder) end
end

return custody

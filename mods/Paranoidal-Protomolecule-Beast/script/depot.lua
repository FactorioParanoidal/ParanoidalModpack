-- The depot owns stored carriages and their script inventories. The railway chooses a platform,
-- an order and positions; a failed deployment leaves that order available for another attempt.
local contents = require("script.contents")
local infection = require("script.infection")
local outbreak = require("script.outbreak")

local depot = {}
local target_force = "player"

function depot.owns(carriage)
  return carriage.valid and carriage.force.name == "the-beast" and infection.is_infected(carriage)
end

-- The two ways in (a walker or a train) must preserve the same fields. Keep the saved depot format.
function depot.store(rails, cargo)
  rails.depot[#rails.depot + 1] = {
    name = cargo.place, quality = cargo.quality, owner = cargo.owner or target_force,
    contents = cargo.contents, color = cargo.color, health = cargo.health
  }
  cargo.contents = nil
end

-- Taking the first carriage can invalidate the train. Snapshot the list, but transfer only cars still ours.
function depot.absorb(rails, train)
  local id, carriages = train.id, train.carriages
  local taken = false
  rails.routed[id], rails.no_route[id] = nil, nil
  for _, carriage in ipairs(carriages) do
    if depot.owns(carriage) then
      local owner = infection.previous_force(carriage)
      local cargo = {
        place = carriage.name, quality = carriage.quality.name, owner = owner and owner.name,
        color = carriage.color, health = carriage.get_health_ratio()
      }
      local surface, position = carriage.surface, carriage.position
      local removed, pack = contents.take(carriage)
      if removed then
        taken, cargo.contents = true, pack
        depot.store(rails, cargo)
        outbreak.add_samples(cargo)
        surface.create_trivial_smoke{name = "beast-spores", position = position}
      end
    end
  end
  if taken then rails.taken = (rails.taken or 0) + 1 end
  return taken
end

local function quality(pack)
  return pack.quality and prototypes.quality[pack.quality] and pack.quality or nil
end

-- Equal lengths alone don't establish identity: coupling can pick up foreign rolling stock.
local function complete(made)
  local first = made[1].entity
  local train = first.valid and first.train
  if not (train and train.valid and #train.carriages == #made) then return nil end
  for _, entry in ipairs(made) do
    if not entry.entity.valid or entry.entity.train ~= train then return nil end
  end
  return train
end

local function undo(made)
  for _, entry in ipairs(made) do
    if entry.entity.valid then entry.entity.destroy() end
  end
  return nil
end

function depot.deploy(rails, surface, order, spots)
  local outward = (rails.heading + 8) % 16
  local made = {}
  for k, item in ipairs(order) do
    local pack = rails.depot[item.index]
    local carriage = surface.create_entity
    {
      name = pack.name, position = spots[k], direction = item.back and rails.heading or outward, force = target_force,
      quality = quality(pack), snap_to_train_stop = false, create_build_effect_smoke = false
    }
    if not carriage then return undo(made) end
    made[k] = {entity = carriage, pack = pack, index = item.index}
  end
  for _, entry in ipairs(made) do
    local carriage = entry.entity
    if not carriage.valid then return undo(made) end
    carriage.connect_rolling_stock(defines.rail_direction.front)
    if not carriage.valid then return undo(made) end
    carriage.connect_rolling_stock(defines.rail_direction.back)
  end
  if not complete(made) then return undo(made) end
  for _, entry in ipairs(made) do
    if not infection.can_infect(entry.entity, true) then return undo(made) end
  end
  -- Do not move any inventory until every empty shell belongs to this train and has taken the infection.
  local used = {}
  for _, entry in ipairs(made) do
    local owner = entry.pack.owner and game.forces[entry.pack.owner]
    if not infection.infect(entry.entity, true, owner) then return undo(made) end
    used[entry.index] = true
  end
  local train = complete(made)
  if not train then return undo(made) end
  local remaining = {}
  for index, pack in ipairs(rails.depot) do
    if not used[index] then remaining[#remaining + 1] = pack end
  end
  rails.depot = remaining
  local carriages = {}
  for i, entry in ipairs(made) do
    contents.restore_body(entry.entity, entry.pack, 0.1)
    carriages[i] = entry.entity
  end
  return train, carriages
end

-- Return each stored carriage once. Only successful placements advance along the platform.
function depot.release(rails, surface, next_spot)
  local stored = rails.depot or {}
  rails.depot = {}
  if not surface then
    for _, pack in ipairs(stored) do contents.discard(pack.contents) end
    return
  end
  local fallback = rails.last and rails.last.valid and rails.last.position or outbreak.home() or {x = 0, y = 0}
  local along, previous = 0, nil
  for _, pack in ipairs(stored) do
    local carriage, spot, at, length
    local prototype = prototypes.entity[pack.name]
    if rails.last and rails.last.valid and prototype then spot, at, length = next_spot(rails, along, previous, pack.name) end
    if spot then
      local owner = pack.owner and game.forces[pack.owner] and pack.owner or target_force
      carriage = surface.create_entity
      {
        name = pack.name, position = spot, direction = (rails.heading + 8) % 16, force = owner,
        quality = quality(pack), snap_to_train_stop = false, raise_built = true, create_build_effect_smoke = false
      }
    end
    if carriage and carriage.valid then
      along, previous = at, length
      contents.restore_body(carriage, pack)
      if carriage.train then carriage.train.manual_mode = true end
    else
      local items = prototype and prototype.items_to_place_this
      local item = items and items[1]
      if item then
        local stack = {name = item.name, count = item.count or 1, quality = quality(pack), health = pack.health}
        surface.spill_item_stack{position = fallback, stack = stack, enable_looted = true, drop_full_stack = true}
      end
      contents.spill(surface, fallback, pack.contents)
    end
  end
end

return depot

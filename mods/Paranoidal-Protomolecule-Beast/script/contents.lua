-- Inventories are moved, not copied: preserve each stack's identity, including blueprints and armour grids.
-- Equipment and fluids are snapshots until the original entity has actually been destroyed. Every script
-- inventory has one owner (a carrier, passenger or depot entry) and one terminal restore/spill/discard.
local contents = {}

local function quality(name)
  return name and prototypes.quality[name] and name or nil
end

local function burning(burner)
  local item = burner and burner.currently_burning
  if not item then return nil end
  return {name = item.name.name, quality = item.quality and item.quality.name, remaining = burner.remaining_burning_fuel}
end

local function relight(burner, saved)
  if not (burner and saved) or burner.currently_burning then return end
  local item = prototypes.item[saved.name]
  if not (item and item.fuel_value > 0) then return end
  -- 2.1: items list categories, burners expose a set. The setter itself accepts incompatible fuel.
  local accepted = burner.fuel_categories
  for _, category in ipairs(item.fuel_categories or {}) do
    if accepted[category] then
      burner.currently_burning = {name = saved.name, quality = quality(saved.quality)}
      burner.remaining_burning_fuel = math.min(saved.remaining, burner.remaining_burning_fuel)
      return
    end
  end
end

local function move_inventory(pack, inventory, entry, first_slot)
  if not (inventory and inventory.valid) or inventory.is_empty() then return true end
  local copy = game.create_inventory(#inventory)
  entry.inventory = copy
  pack.inventories = pack.inventories or {}
  pack.inventories[#pack.inventories + 1] = entry
  for slot = first_slot or 1, #inventory do
    local stack = inventory[slot]
    if stack.valid_for_read and not copy[slot].transfer_stack(stack) then return false end
  end
  return true
end

local function collect(entity, pack)
  for index = 1, entity.get_max_inventory_index() do
    if not move_inventory(pack, entity.get_inventory(index), {index = index}) then return false end
  end
  if entity.type == "inserter" and entity.held_stack.valid_for_read then
    local hand = game.create_inventory(1)
    pack.inventories = pack.inventories or {}
    pack.inventories[#pack.inventories + 1] = {hand = true, inventory = hand}
    if not hand[1].transfer_stack(entity.held_stack) then return false end
  end
  pack.burning = burning(entity.burner)
  local grid = entity.grid
  if grid and grid.valid then
    for i, equipment in ipairs(grid.equipment) do
      local ghost = equipment.type == "equipment-ghost"
      pack.equipment = pack.equipment or {}
      local saved = {
        name = ghost and equipment.ghost_name or equipment.name, ghost = ghost or nil,
        quality = equipment.quality.name, position = equipment.position
      }
      pack.equipment[i] = saved
      if not ghost then
        saved.energy = equipment.energy
        saved.shield = equipment.max_shield > 0 and equipment.shield or nil
        local burner = equipment.burner
        if burner then
          saved.burning = burning(burner)
          for _, kind in ipairs{"inventory", "burnt_result_inventory"} do
            if not move_inventory(pack, burner[kind], {equipment = i, kind = kind}) then return false end
          end
        end
      end
    end
  end
  for index = 1, entity.fluids_count do
    local fluid = entity.get_fluid(index)
    if fluid then
      pack.fluids = pack.fluids or {}
      pack.fluids[index] = fluid
    end
  end
  return true
end

function contents.discard(pack)
  if not pack then return end
  for _, entry in pairs(pack.inventories or {}) do
    if entry.inventory.valid then entry.inventory.destroy() end
  end
  pack.inventories, pack.equipment, pack.fluids, pack.burning = nil, nil, nil, nil
end

-- On the ground where it stood: whole stacks and the unplaced equipment as items. Fluids can't be spilled.
function contents.spill(surface, position, pack)
  if not pack then return end
  if surface and surface.valid then
    for _, entry in pairs(pack.inventories or {}) do
      if entry.inventory.valid and not entry.inventory.is_empty() then
        surface.spill_inventory{position = position, inventory = entry.inventory, enable_looted = true, drop_full_stack = true, allow_belts = false}
      end
    end
    for _, saved in pairs(pack.equipment or {}) do
      local prototype = not saved.ghost and prototypes.equipment[saved.name]
      local item = prototype and prototype.take_result
      if item then
        local stack = {name = item.name, count = 1, quality = quality(saved.quality)}
        surface.spill_item_stack{position = position, stack = stack, enable_looted = true, drop_full_stack = true, allow_belts = false}
      end
    end
  end
  contents.discard(pack)
end

local function restore_inventory(target, source)
  if not (target and target.valid) then return end
  for slot = 1, #source do
    local stack = source[slot]
    if stack.valid_for_read then
      if slot <= #target and not target[slot].valid_for_read then target[slot].transfer_stack(stack) end
      if stack.valid_for_read then target.transfer_from_stack(stack) end
    end
  end
end

local function restore_items(entity, pack, equipment)
  for _, entry in pairs(pack.inventories or {}) do
    local source = entry.inventory
    if source.valid then
      if entry.hand then
        if entity.type == "inserter" and source[1].valid_for_read then entity.held_stack.transfer_stack(source[1]) end
      elseif entry.equipment then
        local put = equipment[entry.equipment]
        local burner = put and put.valid and put.burner
        if burner then restore_inventory(burner[entry.kind], source) end
      elseif entry.index and entry.index <= entity.get_max_inventory_index() then
        restore_inventory(entity.get_inventory(entry.index), source)
      end
    end
  end
  contents.spill(entity.surface, entity.position, pack)
end

-- A defect can shrink a chest. With spill=false the engine must not refund the building, but it would
-- also delete overflow. Move only the disappearing slots; return them to the original on failure.
function contents.fast_replace(entity, spec)
  local surface = entity.surface
  local pack = {}
  if entity.type == "container" or entity.type == "logistic-container" then
    local index = defines.inventory.chest
    local size = entity.prototype.get_inventory_size(index, spec.quality)
    local inventory = size and entity.get_inventory(index)
    if inventory and size < #inventory and not move_inventory(pack, inventory, {index = index}, size + 1) then
      restore_items(entity, pack, {})
      return nil
    end
  end
  local replacement = surface.create_entity(spec)
  if pack.inventories then
    local target = entity.valid and entity or replacement
    if target and target.valid then
      restore_items(target, pack, {})
    else
      contents.spill(surface, spec.position, pack)
    end
  end
  return replacement
end

-- A failed take must return just the stacks. The original grid, fluids and burning item never left the entity.
function contents.take(entity)
  if not (entity and entity.valid) then return false end
  local pack = {}
  if collect(entity, pack) and entity.destroy{raise_destroy = true} then
    return true, next(pack) and pack or nil
  end
  local original = entity.grid
  pack.equipment = nil
  restore_items(entity, pack, original and original.valid and original.equipment or {})
  return false
end

-- Restore the grid first: it may provide inventory space. Old packs have no burner entries.
function contents.restore(entity, pack)
  if not pack or not (entity and entity.valid) then return end
  local grid, installed, left = entity.grid, {}, {}
  for i, saved in ipairs(pack.equipment or {}) do
    local prototype = prototypes.equipment[saved.name]
    local put
    if grid and grid.valid and prototype and saved.name ~= "equipment-ghost" then
      local shape, at = prototype.shape, saved.position
      if at.x + shape.width <= grid.width and at.y + shape.height <= grid.height then
        put = grid.put{name = saved.name, position = at, quality = quality(saved.quality), ghost = saved.ghost}
      end
    end
    if not put then
      left[#left + 1] = saved
    elseif not saved.ghost then
      installed[i] = put
      if saved.energy then put.energy = math.min(saved.energy, put.max_energy) end
      if saved.shield and put.max_shield > 0 then put.shield = math.min(saved.shield, put.max_shield) end
      relight(put.burner, saved.burning)
    end
  end
  pack.equipment = left
  relight(entity.burner, pack.burning)
  for index, fluid in pairs(pack.fluids or {}) do
    if index <= entity.fluids_count and prototypes.fluid[fluid.name] then entity.set_fluid(index, fluid) end
  end
  restore_items(entity, pack, installed)
end

-- A carriage can come back directly, via a walker or from the depot. Only a raid launch has a health floor.
function contents.restore_body(entity, cargo, minimum_health)
  contents.restore(entity, cargo.contents)
  if cargo.color then entity.color = cargo.color end
  if cargo.health then entity.health = entity.max_health * math.max(minimum_health or 0, cargo.health) end
end

return contents

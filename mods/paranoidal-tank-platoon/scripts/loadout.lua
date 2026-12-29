-- The old vehicle is a read-only template. Only the character's main
-- inventory may supply a copy, never equipped armour, guns or the cursor.
local M = {}
local installing = {}
local inv = defines.inventory
local compartments = {
  car = {ammo = inv.car_ammo, trunk = inv.car_trunk},
  ["spider-vehicle"] = {ammo = inv.spider_ammo, trunk = inv.spider_trunk},
  locomotive = {}, ["fluid-wagon"] = {},
  ["cargo-wagon"] = {trunk = inv.cargo_wagon},
  ["artillery-wagon"] = {ammo = inv.artillery_wagon_ammo},
}

M.filters = {}
for kind in pairs(compartments) do
  M.filters[#M.filters + 1] = {filter = "type", type = kind}
end

local function count(stats, name, quality, n)
  local grades = stats[name]
  if not grades then grades = {}; stats[name] = grades end
  grades[quality] = (grades[quality] or 0) + n
end

local function unsupported(stack)
  return stack.grid or stack.is_blueprint or stack.is_blueprint_book or stack.is_armor
    or stack.is_item_with_tags or stack.is_item_with_label or stack.is_item_with_inventory
    or stack.is_item_with_entity_data or stack.is_deconstruction_item or stack.is_upgrade_item
end

-- A transfer can move only part of the requested amount. Never synthesize
-- a fresh stack (which would recharge magazines and repair damaged items).
local function fill_slot(template, slot, ctx)
  local name, quality = template.name, template.quality.name
  if unsupported(template) or not slot then ctx.failed[name] = true; return end
  local start = 0
  if slot.valid_for_read then
    if slot.name ~= name or slot.quality.name ~= quality or unsupported(slot) then
      ctx.failed[name] = true
      return
    end
    start = slot.count
  end
  local need = template.count - start
  if need <= 0 then return end
  local id = {name = name, quality = quality}
  local moved = 0
  while moved < need do
    local donor = ctx.main.find_item_stack(id)
    if not donor then break end
    if unsupported(donor) then ctx.failed[name] = true; break end
    local before = donor.count
    local wanted = math.min(before, need - moved)
    if slot.transfer_stack(donor, wanted) then
      moved = moved + wanted
    else
      -- Partial magazines can merge without adding a stack unit to the
      -- destination. Account for what actually left the character instead.
      local remaining = donor.valid_for_read and donor.count or 0
      moved = moved + math.max(0, math.min(wanted, before - remaining))
      ctx.failed[name] = true
      break
    end
  end
  if moved > 0 then count(ctx.used, name, quality, moved) end
end

local function copy_inventory(source, target, ctx, filters)
  if not (source and source.valid and target and target.valid) or source == target then return end
  local common = math.min(#source, #target)
  if filters and source.supports_filters() and target.supports_filters() then
    for i = 1, common do
      if not target.set_filter(i, source.get_filter(i)) then
        ctx.refused_filters = (ctx.refused_filters or 0) + 1
      end
    end
  end
  if source.is_empty() then return end
  -- Preserve the original priority when supplies run short.
  for i = #source, 1, -1 do
    local stack = source[i]
    if stack.valid_for_read then fill_slot(stack, i <= common and target[i], ctx) end
  end
end

function M.supply(player, main)
  return {player = player, index = player.index, character = player.character, controller = player.controller_type,
    main = main, force_index = player.force.index, surface = player.physical_surface,
    surface_index = player.physical_surface_index, position = player.physical_position}
end

function M.owns_supply(ctx)
  local player, body = ctx.player, ctx.character
  return player.valid and body.valid and player.character == body and player.controller_type == ctx.controller
    and player.force.index == ctx.force_index and player.physical_surface == ctx.surface
    and ctx.main.valid and body.get_main_inventory() == ctx.main
end

local function current(ctx)
  return M.owns_supply(ctx) and ctx.source.valid and ctx.target.valid
    and ctx.source.surface == ctx.source_surface and ctx.source.force == ctx.source_force
    and ctx.target.surface == ctx.surface and ctx.target.force == ctx.target_force
end

-- Hold a real item across grid.put: by_player raises a synchronous event.
-- A failed placement returns the very same item, including its quality.
local function install(grid, equipment, item, pos, quality, ctx)
  local result = item.place_as_equipment_result
  if not result or result.name ~= equipment.name then ctx.failed[item.name] = true; return end
  local donor = ctx.main.find_item_stack({name = item.name, quality = quality})
  if not donor then return end
  if unsupported(donor) then ctx.failed[item.name] = true; return end
  ctx.hold = ctx.hold or game.create_inventory(1)
  local held = ctx.hold[1]
  if not held.transfer_stack(donor, 1) then return end
  local number = ctx.target.unit_number
  installing[number] = true
  local placed = grid.put({name = equipment.name, position = pos, quality = quality, by_player = ctx.player})
  installing[number] = nil
  if not placed then
    ctx.failed[item.name] = true
    ctx.return_items(ctx, ctx.hold)
    return
  end
  held.clear()
  count(ctx.used, item.name, quality, 1)
  return placed
end

local function copy_grid(source, target, ctx)
  if not (source and source.valid and target and target.valid) or source == target then return end
  for _, equipment in ipairs(source.equipment) do
    if not (source.valid and target.valid and ctx.main.valid) then break end
    if equipment.valid and not equipment.to_be_removed then
      local item = equipment.prototype.take_result
      if item then
        local pos, quality, shape = equipment.position, equipment.quality.name, equipment.shape
        -- Do not withdraw a donor if only the origin fits the smaller grid.
        if pos.x + shape.width > target.width or pos.y + shape.height > target.height then
          ctx.failed[item.name] = true
        else
          local placed = target.get(pos)
          local existing = placed ~= nil
          if existing then
            -- get() also finds an overlapping piece with a different origin.
            local origin = placed.position
            if origin.x ~= pos.x or origin.y ~= pos.y or placed.name ~= equipment.name
                or placed.quality.name ~= quality or placed.to_be_removed then
              ctx.failed[item.name], placed = true, nil
            end
          else
            placed = install(target, equipment, item, pos, quality, ctx)
            if not current(ctx) or not source.valid or not target.valid then break end
          end
          if placed and placed.valid and equipment.valid and ctx.main.valid and not placed.to_be_removed
              -- Only install can raise an event that replaces a matching piece.
              and not equipment.to_be_removed and (existing or target.get(pos) == placed) then
            local from, to = equipment.burner, placed.burner
            if from and to then copy_inventory(from.inventory, to.inventory, ctx) end
          end
        end
      end
    end
  end
  if ctx.hold then ctx.hold.destroy() end
end

function M.copy(source, target, player, return_items)
  if not (source and source.valid and target and target.valid) or source == target then return end
  local from, to = compartments[source.type], compartments[target.type]
  if not (from and to and player.character and target.unit_number) or installing[target.unit_number]
      or player.physical_surface_index ~= target.surface_index then return end
  local main = player.character.get_main_inventory()
  if not (main and main.valid) then return end
  local ctx = M.supply(player, main)
  ctx.source, ctx.target = source, target
  ctx.source_surface, ctx.source_force, ctx.target_force = source.surface, source.force, target.force
  ctx.used, ctx.failed, ctx.return_items = {}, {}, return_items
  copy_grid(source.grid, target.grid, ctx)
  if not current(ctx) then return end
  copy_inventory(source.get_fuel_inventory(), target.get_fuel_inventory(), ctx)
  -- Inventory enum values are reused between entity types. Never request a
  -- car's trunk from a locomotive, spider or wagon (or the other way round).
  if from.ammo and to.ammo then
    copy_inventory(source.get_inventory(from.ammo), target.get_inventory(to.ammo), ctx)
  end
  if from.trunk and to.trunk then
    copy_inventory(source.get_inventory(from.trunk), target.get_inventory(to.trunk), ctx, true)
  end
  return ctx.used, ctx.failed, main, ctx.refused_filters
end

M.count = count
return M

-- Vehicle equipment recovery and loadout copying. Only undelivered returns persist.
local loadout = require("scripts.loadout")
local COLOR_EMPTY = {r = 1, g = 0.14, b = 0}

local function show(player, position, lines)
  for index, line in ipairs(lines) do
    player.create_local_flying_text({
      text = line.text, color = line.color,
      position = {position.x, position.y - 0.5 * index}, time_to_live = 120,
    })
  end
end

local function append_counts(lines, counts, inventory, returning)
  for name, grades in pairs(counts) do
    local label = prototypes.item[name].localised_name
    for quality, count in pairs(grades) do
      local left = inventory.get_item_count({name = name, quality = quality})
      local text = quality == "normal" and label or {"", "[quality=" .. quality .. "] ", label}
      lines[#lines + 1] = {
        text = {"paranoidal-tank-platoon.flying-text-item", text, returning and "+" or "", returning and count or -count, left},
        color = not returning and left == 0 and COLOR_EMPTY or nil,
      }
    end
  end
end

local function spill(ctx, stack, quality)
  if not ctx.surface.valid or ctx.surface.platform then return 0 end
  local drops = ctx.surface.spill_item_stack({
    position = ctx.position, stack = stack, enable_looted = true, drop_full_stack = true,
    allow_belts = false, use_start_position_on_failure = true,
  })
  local placed = 0
  for _, drop in ipairs(drops) do
    local item = drop.valid and drop.stack
    if item and item.valid_for_read and item.name == stack.name and item.quality.name == quality then
      placed = placed + item.count
    end
  end
  return math.min(placed, stack.count)
end

-- No automatic replay or alternate recipient for an unconfirmed return.
local function retain(ctx, inventory, item)
  local pending = storage.undelivered_returns or {}
  storage.undelivered_returns = pending
  pending[#pending + 1] = {tick = game.tick, player_index = ctx.index, force_index = ctx.force_index,
    surface_index = ctx.surface_index, position = ctx.position, inventory = inventory, item = item}
  log("Tank Platoon: undelivered return #" .. #pending .. " in storage.undelivered_returns")
  if not ctx.warned and ctx.player.valid then
    ctx.warned = true
    ctx.player.print({"paranoidal-tank-platoon.return-held"})
  end
end

-- Preserve the actual stacks (including partially used fuel) before removing
-- the burner or destroying the reservation. Debit only confirmed drops.
local function return_items(ctx, inventory)
  if not (inventory and inventory.valid) or inventory.is_empty() then return true end
  if loadout.owns_supply(ctx) then ctx.main.transfer_from_inventory(inventory) end
  for i = 1, #inventory do
    local stack = inventory[i]
    if stack.valid_for_read then
      local placed = spill(ctx, stack, stack.quality.name)
      if placed == stack.count then stack.clear()
      elseif placed > 0 then stack.count = stack.count - placed end
    end
  end
  if inventory.is_empty() then return true end
  if inventory == ctx.hold then
    ctx.hold = nil
    retain(ctx, inventory)
    return true
  end
  local saved = game.create_inventory(#inventory)
  saved.transfer_from_inventory(inventory)
  if not saved.is_empty() then retain(ctx, saved) else saved.destroy() end
  return inventory.is_empty()
end

local function on_pre_player_crafted_item(event)
  local player = game.get_player(event.player_index)
  local main = player and player.character and player.character.get_main_inventory()
  if not main then return end
  local ctx = loadout.supply(player, main)
  local taken, counts = 0, {}
  for index = 1, #event.items do
    local stack = event.items[index]
    local grid = stack.valid_for_read and stack.grid
    if grid and grid.valid then
      for _, equipment in ipairs(grid.equipment) do
        if equipment.valid and equipment.prototype.take_result then
          local burner = equipment.burner
          local emptied = not burner or (return_items(ctx, burner.inventory)
            and return_items(ctx, burner.burnt_result_inventory))
          local item = emptied and grid.take({equipment = equipment})
          if item then
            local n = item.count
            item.count = n - main.insert(item)
            if item.count > 0 then item.count = item.count - spill(ctx, item, item.quality) end
            if item.count > 0 then retain(ctx, nil, item) end
            if n > item.count then loadout.count(counts, item.name, item.quality, n - item.count) end
            taken = taken + n
          end
        end
      end
    end
  end
  if taken == 0 then return end
  if player.surface_index == player.physical_surface_index then
    local lines = {}
    append_counts(lines, counts, main, true)
    show(player, player.physical_position, lines)
  end
  player.print({"paranoidal-tank-platoon.precraft-take-equipment", taken})
end

local function clone_vehicle(source, target, player)
  local used, failed, main, refused = loadout.copy(source, target, player, return_items)
  if not used or not (refused or next(used) or next(failed)) or player.surface_index ~= target.surface_index then return end
  local lines = {}
  if next(used) then lines[1] = {text = {"paranoidal-tank-platoon.flying-text-place"}} end
  if refused then
    lines[#lines + 1] = {text = {"paranoidal-tank-platoon.flying-text-filters-refused", refused}, color = COLOR_EMPTY}
  end
  for name in pairs(failed) do
    local item = prototypes.item[name]
    lines[#lines + 1] = {text = {"paranoidal-tank-platoon.flying-text-insert-failed", item and item.localised_name or name}}
  end
  append_counts(lines, used, main, false)
  show(player, target.position, lines)
end

local function on_built_entity(event)
  local player = game.get_player(event.player_index)
  if not (player and player.mod_settings["tankplatoon-vehicle-clone-placement-built-enable"].value) then return end
  local source, target = player.physical_vehicle, event.entity
  if source and source.valid and target and target.valid and source.name == target.name then
    clone_vehicle(source, target, player)
  end
end

local function on_entity_settings_pasted(event)
  local player = game.get_player(event.player_index)
  if player and player.mod_settings["tankplatoon-vehicle-clone-placement-pasted-enable"].value then
    clone_vehicle(event.source, event.destination, player)
  end
end

script.on_event(defines.events.on_pre_player_crafted_item, on_pre_player_crafted_item)
script.on_event(defines.events.on_built_entity, on_built_entity, loadout.filters)
script.on_event(defines.events.on_entity_settings_pasted, on_entity_settings_pasted)

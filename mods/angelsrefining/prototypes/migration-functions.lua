local angelsmods = angelsmods or {}
angelsmods.migration = {}

function angelsmods.migration.replace_recipes(entities_to_check, recipe_replacements)
  -- recipe_replacements is a table of recipe_replacement
  -- recipe_replacement is a table with 2 entries, first entry is old recipe name
  -- and second entry is the new recipe name (or nil)
  for _, entity in pairs(entities_to_check or {}) do
    local recipe, quality = entity.get_recipe()
    if recipe then
      for _, recipe_replacement in pairs(recipe_replacements or {}) do
        if recipe.name == recipe_replacement[1] then
          local name = recipe_replacement[2]
          local removed = entity.set_recipe(name, name and quality or nil)
          for _, item in ipairs(removed) do
            local drops = entity.surface.spill_item_stack({position = entity.position, stack = item,
              allow_belts = false, drop_full_stack = true, use_start_position_on_failure = true})
            local placed = 0
            for _, drop in ipairs(drops) do
              local stack = drop.valid and drop.stack
              if stack and stack.valid_for_read and stack.name == item.name and stack.quality.name == item.quality then
                placed = placed + stack.count
              end
            end
            if placed < item.count then error("Angels recipe migration: incomplete return of " .. item.name) end
          end
          break
        end
      end
    end
  end
end

local function id_name(id)
  return type(id) == "string" and id or (id and id.name)
end

-- The empty migration marker clears an item filter, never the physical stock,
-- a fluid signal of the same name, or an arbitrary string in the circuit parameters.
local function new_item_name(old, map)
  local name = map[old]
  if name == "" then return nil, true end
  if name and old ~= name and prototypes.item[name] then return name, true end
end

local function rename_signals(value, map)
  if type(value) ~= "table" then return value, false end
  if value.name then
    if not value.type or value.type == "item" then
      local name, changed = new_item_name(value.name, map)
      if changed then
        if not name then return nil, true end
        value.name = name
        return value, true
      end
    end
    return value, false
  end
  local changed = false
  for k, v in pairs(value) do
    local replacement, edit = rename_signals(v, map)
    if edit then value[k], changed = replacement, true end
  end
  return value, changed
end

local function replace_control_behavior(name, controlBehavior, signals_to_replace)
  local value, changed = rename_signals(controlBehavior[name], signals_to_replace)
  if not changed then return end
  if name == "parameters" and controlBehavior.type == defines.control_behavior.type.decider_combinator then
    -- An output row without its mandatory signal is not a valid DeciderCombinatorOutput.
    for _, outputs in pairs({value.outputs, value.else_outputs}) do
      for i = #outputs, 1, -1 do if not outputs[i].signal then table.remove(outputs, i) end end
    end
  elseif name == "parameters" and value.operation == "quality-transfer" and not value.quality_destination_signal then
    -- This operation requires a destination. Don't submit an invalid parameter table.
    log("Angels signal migration: kept a quality-transfer operation with no replacement destination")
    return
  end
  controlBehavior[name] = value
end

function angelsmods.migration.replace_signals(entities_to_check, signals_to_replace)
  -- signals_to_replace is a table where the keys are the old signals, and
  -- the values are the new signals.
  signals_to_replace = signals_to_replace or {}

  for _, entity in pairs(entities_to_check or {}) do
    local controlBehavior = entity.valid and entity.get_control_behavior()
    if controlBehavior and controlBehavior.valid then
      -- circuit_condition
      if
        controlBehavior.type == defines.control_behavior.type.generic_on_off
        or controlBehavior.type == defines.control_behavior.type.inserter
        or controlBehavior.type == defines.control_behavior.type.lamp
        or controlBehavior.type == defines.control_behavior.type.train_stop
        or controlBehavior.type == defines.control_behavior.type.transport_belt
        or controlBehavior.type == defines.control_behavior.type.rail_signal
        or controlBehavior.type == defines.control_behavior.type.wall
        or controlBehavior.type == defines.control_behavior.type.mining_drill
        or controlBehavior.type == defines.control_behavior.type.programmable_speaker
        or controlBehavior.type == defines.control_behavior.type.loader
        or controlBehavior.type == defines.control_behavior.type.pump
        or controlBehavior.type == defines.control_behavior.type.turret
      then
        replace_control_behavior("circuit_condition", controlBehavior, signals_to_replace)
      end

      -- logistic condition
      if
        controlBehavior.type == defines.control_behavior.type.generic_on_off
        or controlBehavior.type == defines.control_behavior.type.inserter
        or controlBehavior.type == defines.control_behavior.type.lamp
        or controlBehavior.type == defines.control_behavior.type.train_stop
        or controlBehavior.type == defines.control_behavior.type.transport_belt
        or controlBehavior.type == defines.control_behavior.type.mining_drill
        or controlBehavior.type == defines.control_behavior.type.loader
        or controlBehavior.type == defines.control_behavior.type.pump
        or controlBehavior.type == defines.control_behavior.type.turret
      then
        replace_control_behavior("logistic_condition", controlBehavior, signals_to_replace)
      end

      -- stack control signal
      if controlBehavior.type == defines.control_behavior.type.inserter then
        replace_control_behavior("circuit_stack_control_signal", controlBehavior, signals_to_replace)
      end

      -- roboport stuffs
      if controlBehavior.type == defines.control_behavior.type.roboport then
        replace_control_behavior("available_logistic_output_signal", controlBehavior, signals_to_replace)
        replace_control_behavior("total_logistic_output_signal", controlBehavior, signals_to_replace)
        replace_control_behavior("available_construction_output_signal", controlBehavior, signals_to_replace)
        replace_control_behavior("total_construction_output_signal", controlBehavior, signals_to_replace)
        replace_control_behavior("roboport_count_output_signal", controlBehavior, signals_to_replace)
      end

      -- train stop signal
      if controlBehavior.type == defines.control_behavior.type.train_stop then
        replace_control_behavior("stopped_train_signal", controlBehavior, signals_to_replace)
        replace_control_behavior("trains_count_signal", controlBehavior, signals_to_replace)
        replace_control_behavior("trains_limit_signal", controlBehavior, signals_to_replace)
        replace_control_behavior("priority_signal", controlBehavior, signals_to_replace)
      end

      -- combinator parameters
      if
        controlBehavior.type == defines.control_behavior.type.decider_combinator
        or controlBehavior.type == defines.control_behavior.type.arithmetic_combinator
        or controlBehavior.type == defines.control_behavior.type.selector_combinator
      then
        replace_control_behavior("parameters", controlBehavior, signals_to_replace)
      end

      -- constant combinator parameters
      if controlBehavior.type == defines.control_behavior.type.constant_combinator then
        for _, section in ipairs(controlBehavior.sections) do
          if section.is_manual then
            for i = 1, section.filters_count do
              local slot = section.get_slot(i)
              local value, changed = rename_signals(slot.value, signals_to_replace)
              if changed then
                if value then slot.value = value; section.set_slot(i, slot) else section.clear_slot(i) end
              end
            end
          end
        end
      end

      -- output signal
      if
        controlBehavior.type == defines.control_behavior.type.accumulator
        or controlBehavior.type == defines.control_behavior.type.wall
      then
        replace_control_behavior("output_signal", controlBehavior, signals_to_replace)
      end

      -- rail signal colors
      if
        controlBehavior.type == defines.control_behavior.type.rail_signal
        or controlBehavior.type == defines.control_behavior.type.rail_chain_signal
      then
        replace_control_behavior("red_signal", controlBehavior, signals_to_replace)
        replace_control_behavior("green_signal", controlBehavior, signals_to_replace)
        replace_control_behavior("orange_signal", controlBehavior, signals_to_replace)
      end

      -- chain signal
      if controlBehavior.type == defines.control_behavior.type.rail_chain_signal then
        replace_control_behavior("blue_signal", controlBehavior, signals_to_replace)
      end

      -- reactor
      if controlBehavior.type == defines.control_behavior.type.reactor then
        replace_control_behavior("temperature_signal", controlBehavior, signals_to_replace)
      end

      -- splitter
      if controlBehavior.type == defines.control_behavior.type.splitter then
        replace_control_behavior("input_left_condition", controlBehavior, signals_to_replace)
        replace_control_behavior("input_right_condition", controlBehavior, signals_to_replace)
        replace_control_behavior("output_left_condition", controlBehavior, signals_to_replace)
        replace_control_behavior("output_right_condition", controlBehavior, signals_to_replace)
      end

      -- turret
      if controlBehavior.type == defines.control_behavior.type.turret then
        replace_control_behavior("ignore_unlisted_targets_condition", controlBehavior, signals_to_replace)
      end
    end
  end
end

-- These migration maps rename ordinary materials, fuel and machines. Never rebuild a
-- numbered item, tool, equipment grid or tagged item as a plain stack of the same name.
local function replacement_for(stack, replacements)
  if not (stack and stack.valid and stack.valid_for_read) then return end
  local name = replacements[stack.name]
  if not name or name == "" or name == stack.name then return end
  local target = prototypes.item[name]
  if not target or target.type ~= "item" or stack.prototype.type ~= "item" or stack.item_number then return end
  return {name = name, count = stack.count, quality = stack.quality.name,
    health = stack.health, spoil_percent = stack.spoil_percent}, target.stack_size
end

local function replace_in_place(stack, replacements)
  local item, limit = replacement_for(stack, replacements)
  if item and item.count <= limit and stack.can_set_stack(item) then return stack.set_stack(item) end
end

function angelsmods.migration.replace_inventory_content(entities_to_check, items_to_replace)
  local replacements = items_to_replace or {}
  local indices = {}
  for _, index in pairs(defines.inventory) do indices[index] = true end
  for _, entity in pairs(entities_to_check) do
    if entity.valid then
      for index in pairs(indices) do
        local inv = entity.get_inventory(index)
        if inv and inv.valid then
          local filtered = inv.is_filtered()
          for i = 1, #inv do
            local stack = inv[i]
            local item, limit = replacement_for(stack, replacements)
            local old = item and stack.name
            local replaced = item and not (filtered and inv.get_filter(i)) and item.count <= limit
                and stack.can_set_stack(item) and stack.set_stack(item)
            if item and not replaced then
              local inserted = inv.insert(item)
              if inserted > 0 then
                -- If a storage rearranges the source under us, do not debit a different stack.
                if not stack.valid_for_read or stack.name ~= old or stack.quality.name ~= item.quality
                    or stack.count ~= item.count or stack.health ~= item.health or stack.spoil_percent ~= item.spoil_percent then
                  error("Angels inventory migration: source moved during replacement of " .. old)
                end
                stack.count = item.count - inserted
              end
            end
          end
        end
      end
    end
  end
end

function angelsmods.migration.replace_inserter_content(entities_to_check, items_to_replace)
  -- items_to_replace is a table where the keys are the old item, and
  -- the values are the new item.
  items_to_replace = items_to_replace or {}
  for _, entity in pairs(entities_to_check) do
    if entity.valid and entity.type == "inserter" then replace_in_place(entity.held_stack, items_to_replace) end
  end
end

function angelsmods.migration.replace_belt_content(entities_to_check, items_to_replace)
  -- items_to_replace is a table where the keys are the old item, and
  -- the values are the new item.
  items_to_replace = items_to_replace or {}

  for _, entity in pairs(entities_to_check) do
    if entity.type == "transport-belt" or entity.type == "underground-belt" or entity.type == "splitter" then
      local maxLines = entity.get_max_transport_line_index()
      for lineIndex = 1, maxLines do
        local transportLine = entity.get_transport_line(lineIndex)
        if transportLine and transportLine.valid then
          -- Keep the exact belt position. If the indexed stack refuses a write, leave it alone.
          for i = 1, #transportLine do replace_in_place(transportLine[i], items_to_replace) end
        end
      end
    end
  end
end

function angelsmods.migration.replace_entity(entities_to_check, items_to_replace)
  -- items_to_replace is a table where the keys are the old item, and
  -- the values are the new item.
  items_to_replace = items_to_replace or {}

  for i, entity in pairs(entities_to_check) do
    for oldItem, newItem in pairs(items_to_replace) do
      local oldItemPrototype = prototypes.item[oldItem]
      local oldEntityPrototype = oldItemPrototype and oldItemPrototype.place_result or nil
      local newItemPrototype = newItem ~= "" and prototypes.item[newItem]
      local newEntityPrototype = newItemPrototype and newItemPrototype.place_result or nil
      if
        oldEntityPrototype
        and newEntityPrototype
        and (entity.name == oldEntityPrototype.name)
        and oldEntityPrototype.fast_replaceable_group and oldEntityPrototype.fast_replaceable_group ~= ""
        and (oldEntityPrototype.fast_replaceable_group == newEntityPrototype.fast_replaceable_group)
      then
        local replacement = entity.surface.create_entity({
          name = newEntityPrototype.name,
          position = entity.position,
          force = entity.force,
          direction = entity.direction,
          quality = entity.quality,
          fast_replace = true,
          spill = true,
        })
        if not entity.valid then
          if not (replacement and replacement.valid) then error("Angels migration: lost replacement for " .. oldItem) end
          entities_to_check[i] = replacement
        elseif replacement and replacement.valid and replacement ~= entity then
          -- No replacement actually occurred. Keep the existing owner for the remaining passes.
          if not replacement.destroy() then error("Angels migration: could not undo overlapping " .. newItem) end
        end
        break
      end
    end
  end
end

function angelsmods.migration.replace_currently_burning(entities_to_check, items_to_replace)
  -- items_to_replace is a table where the keys are the old item, and
  -- the values are the new item.
  items_to_replace = items_to_replace or {}

  for _, entity in pairs(entities_to_check) do
    if entity.burner and entity.burner.currently_burning then
      local burner = entity.burner
      local burning = burner.currently_burning
      local name = items_to_replace[burning.name.name]
      local target = name and name ~= "" and prototypes.item[name]
      if target and target.fuel_value > 0 then
        burner.currently_burning = {name = name, quality = burning.quality}
      end
    end
  end
end

function angelsmods.migration.replace_item(entities_to_check, items_to_replace)
  -- items_to_replace is a table where the keys are the old item, and
  -- the values are the new item.
  angelsmods.migration.replace_inventory_content(entities_to_check, items_to_replace)
  angelsmods.migration.replace_belt_content(entities_to_check, items_to_replace)
  angelsmods.migration.replace_inserter_content(entities_to_check, items_to_replace)
  angelsmods.migration.replace_signals(entities_to_check, items_to_replace)
  angelsmods.migration.replace_entity(entities_to_check, items_to_replace)
  angelsmods.migration.replace_currently_burning(entities_to_check, items_to_replace)
  angelsmods.migration.replace_logistics_slot(entities_to_check, items_to_replace)
  angelsmods.migration.replace_filter(entities_to_check, items_to_replace)
end

function angelsmods.migration.replace_quick_bar_slot(items_to_replace)
  -- items_to_replace is a table of item_to_replace
  -- item_to_replace is a table with 2 entries, first entry is old item name
  -- and second entry is the new item name (or nil)

  items_to_replace = items_to_replace or {}

  -- Factorio 2.1: get/set_quick_bar_slot take (page_index, slot_index) and the slot is a QuickBarSlot
  -- ({type = "filter", filter = {name, quality}}) instead of (index 1-100) and an item filter.
  -- Pages and columns are distinct; each player supplies their actual row width.
  for _, player in pairs(game.players) do
    for page = 1, 10 do
      for index = 1, player.quick_bar_width do
        for _, item_to_replace in pairs(items_to_replace) do
          local slot = player.get_quick_bar_slot(page, index)
          local filter = slot and slot.type == "filter" and slot.filter
          if filter and id_name(filter.name) == item_to_replace[1] then
            local new_name = item_to_replace[2]
            -- A table is read as a QuickBarSlot (its type is required), so the new filter keeps the old quality.
            player.set_quick_bar_slot(page, index, new_name and new_name ~= "" and {
              type = "filter",
              filter = { name = new_name, quality = filter.quality, comparator = filter.comparator },
            } or nil)
          end
        end
      end
    end
  end
end

local function same_request(a, b)
  local x, y = a.value, b.value
  return x and y and x.name == y.name and (x.type or "item") == (y.type or "item")
    and id_name(x.quality) == id_name(y.quality) and x.comparator == y.comparator
    and a.import_from == b.import_from and a.request_from == b.request_from
    and a.minimum_delivery_count == b.minimum_delivery_count
end

local function merge_slot(section, old_index, to, slot)
  local target = section.get_slot(to)
  if not same_request(slot, target) then
    log("Angels logistics migration: kept slot " .. old_index .. "; different constraints in slot " .. to)
    return
  end
  local old_min, old_max = target.min, target.max
  local minimum = (old_min or 0) + (slot.min or 0)
  local maximum = old_max and slot.max and old_max + slot.max
  if minimum < -2147483648 or minimum > 2147483647 or (maximum and maximum > 4294967295) then
    log("Angels logistics migration: kept slot " .. old_index .. "; combined amount does not fit")
    return
  end
  target.min, target.max = minimum, maximum
  section.set_slot(to, target)
  local result = section.get_slot(to)
  if same_request(result, target) and (result.min or 0) == minimum and result.max == maximum then
    section.clear_slot(old_index)
    if not section.get_slot(old_index).value then return end
  end
  -- A setter can silently refuse. Restore a partial write rather than counting both demands.
  log("Angels logistics migration: kept slot " .. old_index .. "; merged write or clear refused")
  if same_request(result, target) and result.min == old_min and result.max == old_max then return end
  target.min, target.max = old_min, old_max
  section.set_slot(to, target)
  result = section.get_slot(to)
  if not (same_request(result, target) and result.min == old_min and result.max == old_max) then
    error("Angels logistics migration: could not restore slot " .. to)
  end
end

local function slot_matches(actual, intended)
  return same_request(actual, intended) and (actual.min or 0) == (intended.min or 0) and actual.max == intended.max
end

function angelsmods.migration.replace_logistics_slot(entities_to_check, items_to_replace)
  for _, entity in pairs(entities_to_check) do
    local point = entity.valid and entity.get_requester_point()
    if point then
      for _, section in ipairs(point.sections) do
        if section.is_manual then
          for i = 1, section.filters_count do
            local slot = section.get_slot(i)
            local value, changed = rename_signals(slot.value, items_to_replace or {})
            if changed then
              local original = section.get_slot(i)
              local existing
              if value then
                slot.value = value
                existing = section.set_slot(i, slot)
              else
                section.clear_slot(i)
              end
              if existing and existing ~= i then
                merge_slot(section, i, existing, slot)
              else
                local result = section.get_slot(i)
                if not (value and slot_matches(result, slot) or not value and not result.value) then
                  log("Angels logistics migration: refused rename/clear of slot " .. i)
                  if not slot_matches(result, original) then
                    section.set_slot(i, original)
                    if not slot_matches(section.get_slot(i), original) then error("Angels logistics migration: could not restore slot " .. i) end
                  end
                end
              end
            end
          end
        end
      end
    end
  end
end

local function renamed_item_filter(filter, items_to_replace)
  if not filter then return end
  local name, changed = new_item_name(type(filter) == "string" and filter or id_name(filter.name), items_to_replace)
  if not changed or not name then return nil, changed end
  if type(filter) == "string" then return name, true end
  return {name = name, quality = filter.quality, comparator = filter.comparator}, true
end

function angelsmods.migration.replace_filter(entities_to_check, items_to_replace)
  -- items_to_replace is a table where the keys are the old item, and
  -- the values are the new item.

  local types_to_check = {
    ["asteroid-collector"] = true,
    ["inserter"] = true,
    ["loader"] = true,
    ["loader-1x1"] = true,
    ["mining-drill"] = true,
  }

  items_to_replace = items_to_replace or {}
  for _, entity in pairs(entities_to_check) do
    if types_to_check[entity.type] then
      -- find used slots
      for i = 1, entity.filter_slot_count do
        local filter = entity.get_filter(i)
        if entity.type == "mining-drill" or entity.type == "asteroid-collector" then
          local name = filter and items_to_replace[id_name(filter)]
          local group = entity.type == "mining-drill" and prototypes.entity or prototypes.asteroid_chunk
          if name and name ~= "" and group[name] then entity.set_filter(i, name) end
        else
          local replacement, changed = renamed_item_filter(filter, items_to_replace)
          if changed then entity.set_filter(i, replacement) end
        end
      end
    elseif entity.type == "splitter" then
      local replacement, changed = renamed_item_filter(entity.splitter_filter, items_to_replace)
      if changed then entity.splitter_filter = replacement end
    elseif entity.type == "logistic-container" and entity.prototype.logistic_mode == "storage" then
      local filter = entity.storage_filter
      if filter then
        local name, changed = new_item_name(id_name(filter.name), items_to_replace)
        if changed then entity.storage_filter = name and {name = name, quality = filter.quality} or nil end
      end
    end

    -- inventory slot filter
    for _, inventory_index in pairs({
      defines.inventory.car_trunk,
      defines.inventory.cargo_wagon,
      defines.inventory.character_main,
      defines.inventory.editor_main,
      defines.inventory.god_main,
      defines.inventory.spider_trunk,
    }) do
      local inventory = entity.get_inventory(inventory_index)
      if inventory and inventory.is_filtered() then
        for i = 1, #inventory do
          local replacement, changed = renamed_item_filter(inventory.get_filter(i), items_to_replace)
          -- A refused/partial rename may have left the original item under this filter.
          local stack = inventory[i]
          if changed and (not replacement or not stack.valid_for_read or stack.name == id_name(replacement.name or replacement)) then
            inventory.set_filter(i, replacement)
          end
        end
      end
    end
  end
end

return angelsmods

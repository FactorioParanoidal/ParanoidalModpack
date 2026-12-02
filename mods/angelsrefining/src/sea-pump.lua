require("util")

-- Create class ---------------------------------------------------------------
local sea_pump = {}

-------------------------------------------------------------------------------
-- Initiation of the class
-------------------------------------------------------------------------------
function sea_pump:on_init()
  if not storage.SP_data then
    storage.SP_data = self:init_storage_data()
  end
end

function sea_pump:init_storage_data()
  local SP_data = {
    ["version"] = 3, -- version of the storage data

    ["prototype_data"] = self:init_prototype_data(), -- data storing info about the prototypes
    ["entity_modules_data_tag"] = "sea-pump-modules_request", -- the tag name where the data is stored in the entity
  }
  return SP_data
end

function sea_pump:init_prototype_data()
  return {
    ["sea_pump_name"] = "angels-sea-pump", -- the actual pump
    ["sea_pump_placeable"] = "angels-sea-pump-placeable", -- the name of the entity being placed
    ["sea_pump_resource"] = "angels-sea-pump-resource", -- the resource the actual pump is placed on
  }
end

-------------------------------------------------------------------------------
-- Setter functions to alter data into the data structure
-------------------------------------------------------------------------------

-------------------------------------------------------------------------------
-- Getter functions to extract data from the data structure
-------------------------------------------------------------------------------
function sea_pump:get_pump_name()
  if storage.SP_data then
    return storage.SP_data.prototype_data.sea_pump_name
  else
    return "angels-void"
  end
end

function sea_pump:get_placeable_name()
  if storage.SP_data then
    return storage.SP_data.prototype_data.sea_pump_placeable
  else
    return "angels-void"
  end
end

function sea_pump:get_resource_name()
  if storage.SP_data then
    return storage.SP_data.prototype_data.sea_pump_resource
  else
    return "angels-void"
  end
end

function sea_pump:get_ghost_tag_name()
  if storage.SP_data then
    return storage.SP_data.entity_modules_data_tag
  else
    return "angels-void"
  end
end

-------------------------------------------------------------------------------
-- Behaviour functions, mostly event handlers
-------------------------------------------------------------------------------
local function pump_module_plan(insert_plan)
  local result = {}
  for _, request in ipairs(insert_plan or {}) do
    local item = request.id and prototypes.item[request.id.name]
    if item and item.type == "module" then
      local positions = {}
      for _, position in ipairs(request.items.in_inventory or {}) do
        if position.inventory == defines.inventory.mining_drill_modules then
          positions[#positions + 1] = position
        end
      end
      if #positions > 0 then result[#result + 1] = { id = request.id, items = { in_inventory = positions } } end
    end
  end
  return result
end

-- A valid proxy is not a receipt for its contents. Compare the addresses and amounts,
-- not array order: the engine can group rows or omit the normal grade / unit count.
local function same_plan(expected, actual)
  local counts = {}
  local function add(plan, sign)
    for _, row in ipairs(plan) do
      local id = string.format("%q/%q/", row.id.name, row.id.quality or "normal")
      local function count(key, n)
        n = (counts[key] or 0) + sign * n
        counts[key] = n ~= 0 and n or nil
      end
      count(id .. "grid", row.items.grid_count or 0)
      for _, pos in ipairs(row.items.in_inventory or {}) do
        count(id .. pos.inventory .. "/" .. pos.stack, pos.count or 1)
      end
    end
  end
  add(expected, 1)
  add(actual, -1)
  return not next(counts)
end

local function circuit_wires(entity)
  local result = {}
  for _, id in ipairs({ defines.wire_connector_id.circuit_red, defines.wire_connector_id.circuit_green }) do
    local connector = entity.get_wire_connector(id, false)
    if connector then result[id] = connector.connections end
  end
  return result
end

local function restore_wires(entity, wires)
  for id, connections in pairs(wires) do
    if #connections > 0 then
      local connector = entity.get_wire_connector(id, true)
      if not connector then return false end
      for _, wire in ipairs(connections) do
        if wire.target.valid then
          local connected = false
          for _, existing in ipairs(connector.connections) do
            if existing.target == wire.target and existing.origin == wire.origin then
              connected = true
              break
            end
          end
          if not connected and not connector.connect_to(wire.target, false, wire.origin) then return false end
        end
      end
    end
  end
  return true
end

local function remember_request(entity, request)
  local held = storage.SP_data.held_module_requests or {}
  storage.SP_data.held_module_requests = held
  held[entity.unit_number] = {entity = entity, request = request, registration = script.register_on_object_destroyed(entity)}
end

function sea_pump:on_object_destroyed(event)
  local held = storage.SP_data and storage.SP_data.held_module_requests
  local record = held and held[event.useful_id]
  if record and record.registration == event.registration_number then
    held[event.useful_id] = nil
    if not next(held) then storage.SP_data.held_module_requests = nil end
  end
end

function sea_pump:on_build_entity(created_entity, entity_tags)
  if not (created_entity and created_entity.valid) then
    return
  end

  if created_entity.name == self:get_placeable_name() then
    local surface = created_entity.surface
    local position = created_entity.position
    local force = created_entity.force
    local direction = created_entity.direction
    local wires = circuit_wires(created_entity)
    local shell_id = created_entity.unit_number
    local held = storage.SP_data.held_module_requests
    local previous = held and held[shell_id]
    local stored_request = entity_tags[self:get_ghost_tag_name()] or (previous and previous.request)
    local modules = pump_module_plan(stored_request)
    local legacy = stored_request and next(stored_request) and not stored_request[1]
    if stored_request and next(stored_request) then
      if not previous or previous.request ~= stored_request then remember_request(created_entity, stored_request) end
      -- An addressed payload has to be delivered in full, even if a module
      -- from the blueprint is no longer installed. Do not mistake the filtered
      -- subset (or an empty subset) for the complete request.
      if not legacy then
        if not same_plan(stored_request, modules) then return end
        for _, module in ipairs(modules) do
          if not prototypes.quality[module.id.quality or "normal"] then return end
        end
      end
    end

    local new_resource
    if not surface.find_entity(self:get_resource_name(), position) then
      new_resource = surface.create_entity({
        name = self:get_resource_name(), position = position, force = "neutral",
        enable_tree_removal = false, enable_cliff_removal = false,
      })
      if not (new_resource and new_resource.valid) then return end
    end
    local worker = surface.create_entity({
      name = self:get_pump_name(),
      position = position,
      direction = direction,
      force = force,
      quality = created_entity.quality,
      preserve_ghosts_and_corpses = true,
      create_build_effect_smoke = true,
      raise_built = false,
    })
    if not (worker and worker.valid) then
      if new_resource and new_resource.valid then new_resource.destroy() end
      return
    end

    local proxy
    if #modules > 0 then
      proxy = surface.create_entity({
        name = "item-request-proxy", position = position, force = force, target = worker, modules = modules,
      })
    end
    if (#modules > 0 and not (proxy and proxy.valid and proxy.proxy_target == worker and same_plan(modules, proxy.insert_plan)))
        or not restore_wires(worker, wires)
        or not created_entity.destroy({ raise_destroy = true }) then
      if proxy and proxy.valid then proxy.destroy() end
      worker.destroy()
      if new_resource and new_resource.valid then new_resource.destroy() end
      return
    end
    if legacy then
      -- Keep the original data on this worker. It is not an addressed robot order.
      remember_request(worker, stored_request)
      log("Angels sea pump: retained a legacy module request without slot addresses")
    end
    -- Retirement of the shell removes only its own record, never the surviving worker's.
    script.raise_script_built({ entity = worker })
  elseif created_entity.name == self:get_pump_name() then
    -- make sure the sea pump (miner) cannot be rotated
    created_entity.rotatable = false
  elseif created_entity.name == "entity-ghost" then
    if created_entity.ghost_name == self:get_placeable_name() then
      -- item_requests gives totals only; the insert plan specifies the inventory and the slot.
      local modules = pump_module_plan(created_entity.insert_plan)
      if #modules > 0 then
        local created_entity_tags = created_entity.tags or {}
        created_entity_tags[self:get_ghost_tag_name()] = modules
        created_entity.tags = created_entity_tags
      end
    elseif created_entity.ghost_name == self:get_pump_name() then
      local surface = created_entity.surface
      local position = created_entity.position
      local force = created_entity.force
      local direction = created_entity.direction
      local quality = created_entity.quality
      local tags = created_entity.tags
      local insert_plan = created_entity.insert_plan
      local wires = circuit_wires(created_entity)
      local modules = pump_module_plan(insert_plan)
      if #modules > 0 then
        tags = tags or {}
        tags[self:get_ghost_tag_name()] = modules
      end

      -- Retain the original ghost until its replacement is ready.
      local created_entity_2 = surface.create_entity({
        name = "entity-ghost",
        inner_name = self:get_placeable_name(),
        position = position,
        direction = direction,
        force = force,
        quality = quality,
        tags = tags,
        preserve_ghosts_and_corpses = true,
        create_build_effect_smoke = false,
        raise_built = false, -- raise manually after transferring the insert plan
      })
      if not (created_entity_2 and created_entity_2.valid) then
        return
      end
      local wrote = pcall(function() created_entity_2.insert_plan = insert_plan end)
      if not wrote or not same_plan(insert_plan, created_entity_2.insert_plan) or not restore_wires(created_entity_2, wires)
          or not created_entity.destroy({ raise_destroy = true }) then
        created_entity_2.destroy()
        return
      end
      script.raise_script_built({ entity = created_entity_2 })
    end
  end
end

function sea_pump:on_remove_entity(removed_entity)
  if not removed_entity then
    return
  end
  if removed_entity.name ~= self:get_pump_name() then
    return
  end

  -- remove the resource that was being mined by the sea pump (miner)
  local surface = removed_entity.surface
  local position = removed_entity.position
  local resource_entity = surface.find_entity(self:get_resource_name(), position)
  if resource_entity ~= nil then
    resource_entity.destroy({ raise_destroy = false })
  end
end

function sea_pump:on_blueprint_setup(player_index)
  -- obtain the blueprint from the player
  local player = game.get_player(player_index)
  if not player then
    return
  end

  local blueprint = player.blueprint_to_setup
  if not blueprint or not blueprint.valid_for_read then
    blueprint = player.cursor_stack
    if not blueprint or not blueprint.valid_for_read then
      return
    end
  end

  while blueprint.type == "blueprint-book" do
    local blueprint_inventory = blueprint.get_inventory(defines.inventory.item_main)
    if blueprint_inventory then
      blueprint = blueprint_inventory[blueprint.active_index]
    else
      return
    end
  end

  -- type may be 'upgrade-item'
  if blueprint.type ~= "blueprint" then
    return
  end

  -- obtain all blueprint entitites
  local entities = blueprint.get_blueprint_entities()
  if entities == nil then
    return
  end

  -- replace the sea pump (miner) with sea pump (placeable)
  local pump_mining_name = self:get_pump_name()
  local pump_place_name = self:get_placeable_name()
  local entities_replaced = false
  -- The setup event's index-to-entity mapping stops being reliable once another
  -- mod edits the blueprint. Only copy requests captured in this blueprint row.
  for _, entity in pairs(entities) do
    if entity.name == pump_mining_name or entity.name == pump_place_name then
      local modules = pump_module_plan(entity.items)
      if #modules > 0 then
        entity.tags = entity.tags or {}
        entity.tags[self:get_ghost_tag_name()] = modules
        entities_replaced = true
      end
      if entity.name == pump_mining_name then entity.name, entities_replaced = pump_place_name, true end
    end
  end
  if entities_replaced then
    blueprint.set_blueprint_entities(entities)
  end
end

-- Return class ---------------------------------------------------------------
return sea_pump

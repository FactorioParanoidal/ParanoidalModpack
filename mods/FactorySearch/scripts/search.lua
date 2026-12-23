math2d = require "math2d"

local Search = {}

---@return SurfaceData
local function get_default_surface_data()
  return {
    consumers = {}, producers = {}, storage = {}, logistics = {}, modules = {}, requesters = {}, ground_items = {}, entities = {}, signals = {}, map_tags = {},
  }
end

-- A query intersects collision boxes, but every position belongs to just one chunk.
local function owns_position(box, p)
  return p.x >= box.left_top.x and p.x < box.right_bottom.x
    and p.y >= box.left_top.y and p.y < box.right_bottom.y
end

---@param sig1 SignalID
---@param sig2 SignalID
---@return boolean
local function signal_eq(sig1, sig2)
  if not (sig1 and sig2) then return false end
  if (sig1.type or "item") ~= (sig2.type or "item") then return false end
  if sig1.quality ~= "any" and sig2.quality ~= "any" and (sig1.quality or "normal") ~= (sig2.quality or "normal") then return false end
  return sig1.name == sig2.name
end

---@param target SignalID
---@param other {name: string, type: string?}
---@return boolean
local function target_eq(target, other)
  return target.name == other.name and (target.type or "item") == (other.type or "item")
end

local quality_names = {}
for name, _ in pairs(prototypes.quality) do
  table.insert(quality_names, name)
end

-- Logistic counts are signed. A negative reservation in one quality must not
-- cancel a nonzero reading of the same item in another quality.
local function network_has_signal(network, target)
  if target.quality ~= "any" then return network.get_item_count(target) ~= 0 end
  local item = {name = target.name}
  for _, quality in ipairs(quality_names) do
    item.quality = quality
    if network.get_item_count(item) ~= 0 then return true end
  end
  return false
end

---@param control_behavior LuaCombinatorControlBehavior
---@param target_item SignalID
---@return boolean
local function sends_signal(control_behavior, target_item)
  if target_item.quality == "any" then
    for _, reading in ipairs(control_behavior.signals_last_tick) do
      if reading.count ~= 0 and signal_eq(target_item, reading.signal) then return true end
    end
    return false
  end
  local count = control_behavior.get_signal_last_tick(target_item)
  return count ~= nil and count ~= 0
end

-- Mod-specific overrides for "Entity" search
local mod_placeholder_entities = {
  ['ff-ferrous-nodule'] = {'ff-seamount'},  -- Freight Forwarding
  ['ff-cupric-nodule'] = {'ff-seamount'},
  ['ff-cobalt-crust'] = {'ff-seamount'},

  ['ff-hot-titansteel-plate'] =  -- Freight Forwarding
    {'ff-lava-pool', 'ff-lava-pool-small'},

  ['se-core-fragment-omni'] = {'se-core-fragment-omni', 'se-core-fragment-omni-sealed'},  -- space-exploration
  ['se-core-fragment-iron-ore'] = {'se-core-fragment-iron-ore', 'se-core-fragment-iron-ore-sealed'},
  ['se-core-fragment-copper-ore'] = {'se-core-fragment-copper-ore', 'se-core-fragment-copper-ore-sealed'},
  ['se-core-fragment-coal'] = {'se-core-fragment-coal', 'se-core-fragment-coal-sealed'},
  ['se-core-fragment-stone'] = {'se-core-fragment-stone', 'se-core-fragment-stone-sealed'},
  ['se-core-fragment-uranium-ore'] = {'se-core-fragment-uranium-ore', 'se-core-fragment-uranium-ore-sealed'},
  ['se-core-fragment-crude-oil'] = {'se-core-fragment-crude-oil', 'se-core-fragment-crude-oil-sealed'},
  ['se-core-fragment-se-beryllium-ore'] = {'se-core-fragment-beryllium-ore', 'se-core-fragment-beryllium-ore-sealed'},
  ['se-core-fragment-se-cryonite'] = {'se-core-fragment-se-cryonite', 'se-core-fragment-se-cryonite-sealed'},
  ['se-core-fragment-se-holmium-ore'] = {'se-core-fragment-se-holmium-ore', 'se-core-fragment-se-holmium-ore-sealed'},
  ['se-core-fragment-se-iridium-ore'] = {'se-core-fragment-se-iridium-ore', 'se-core-fragment-se-iridium-ore-sealed'},
  ['se-core-fragment-se-vulcanite'] = {'se-core-fragment-se-vulcanite', 'se-core-fragment-se-vulcanite-sealed'},
  ['se-core-fragment-se-vitemelange'] = {'se-core-fragment-se-vitemelange', 'se-core-fragment-se-vitemelange-sealed'},
}

local list_to_map = util.list_to_map
local ingredient_entities = list_to_map{ "assembling-machine", "furnace", "rocket-silo", "mining-drill", "boiler", "burner-generator", "generator", "fusion-reactor", "fusion-generator", "reactor", "inserter", "lab", "car", "spider-vehicle", "locomotive", "thruster" } -- TODO agricultural tower
local item_ammo_ingredient_entities = list_to_map{ "artillery-turret", "artillery-wagon", "ammo-turret" }  -- spider-vehicle, character
local fluid_ammo_ingredient_entities = list_to_map { "fluid-turret" }
local product_entities = list_to_map{ "assembling-machine", "furnace", "rocket-silo", "offshore-pump", "mining-drill", "fusion-generator" }
local item_storage_entities = list_to_map{ "container", "logistic-container", "linked-container", "temporary-container", "roboport", "character", "car", "artillery-wagon", "cargo-wagon", "spider-vehicle", "cargo-landing-pad", "space-platform-hub" }
local neutral_item_storage_entities = list_to_map{ "character-corpse" }  -- force = "neutral"
local fluid_storage_entities = list_to_map{ "storage-tank", "fluid-wagon" }
local modules_entities = list_to_map{ "assembling-machine", "furnace", "rocket-silo", "mining-drill", "lab", "beacon", "agricultural-tower" }
local request_entities = list_to_map{ "logistic-container", "character", "spider-vehicle", "space-platform-hub", "cargo-landing-pad", "item-request-proxy" }
local item_logistic_entities = list_to_map{ "transport-belt", "splitter", "underground-belt", "linked-belt", "lane-splitter", "loader", "loader-1x1", "inserter", "logistic-robot", "construction-robot" }
local fluid_logistic_entities = list_to_map{ "pipe", "pipe-to-ground", "pump", "valve" }
local ground_entities = list_to_map{ "item-entity" }  -- force = "neutral"
local single_fluid_box = list_to_map{ "storage-tank", "pipe", "pipe-to-ground" }
local signal_entities = list_to_map{ "assembling-machine", "furnace", "space-platform-hub", "roboport", "train-stop", "arithmetic-combinator", "decider-combinator", "selector-combinator", "constant-combinator", "accumulator", "reactor", "rail-signal", "rail-chain-signal", "wall", "container", "logistic-container", "inserter", "storage-tank", "pipe", "pipe-to-ground", "mining-drill" }

-- Do not allocate a signal list per machine or evaluate optional outputs on a
-- different kind of control behaviour. A single device contributes at most once.
local function configured_output(kind, behavior, target)
  if kind == "accumulator" then
    return behavior.read_charge and signal_eq(target, behavior.output_signal)
  elseif kind == "assembling-machine" or kind == "furnace" then
    return behavior.circuit_read_recipe_finished and signal_eq(target, behavior.circuit_recipe_finished_signal)
      or behavior.circuit_read_working and signal_eq(target, behavior.circuit_working_signal)
  elseif kind == "rail-signal" or kind == "rail-chain-signal" then
    return behavior.read_signal and (signal_eq(target, behavior.red_signal) or signal_eq(target, behavior.orange_signal)
      or signal_eq(target, behavior.green_signal) or kind == "rail-chain-signal" and signal_eq(target, behavior.blue_signal))
  elseif kind == "reactor" or single_fluid_box[kind] then
    return behavior.read_temperature and signal_eq(target, behavior.temperature_signal)
  elseif kind == "roboport" then
    return behavior.read_robot_stats and (signal_eq(target, behavior.available_logistic_output_signal)
      or signal_eq(target, behavior.total_logistic_output_signal) or signal_eq(target, behavior.available_construction_output_signal)
      or signal_eq(target, behavior.total_construction_output_signal) or signal_eq(target, behavior.roboport_count_output_signal))
  elseif kind == "space-platform-hub" then
    return behavior.read_speed and signal_eq(target, behavior.speed_signal)
      or behavior.read_damage_taken and signal_eq(target, behavior.damage_taken_signal)
      or behavior.read_empty_slots and signal_eq(target, behavior.empty_slots_signal)
  elseif kind == "train-stop" then
    return behavior.read_stopped_train and signal_eq(target, behavior.stopped_train_signal)
      or behavior.read_trains_count and signal_eq(target, behavior.trains_count_signal)
  elseif kind == "wall" then
    return behavior.read_sensor and signal_eq(target, behavior.output_signal)
  end
end

local function sends_fluid(entity, behavior, name)
  local modes = defines.control_behavior.single_fluid_box.exclusive_mode
  local mode = behavior.circuit_exclusive_mode_of_operation
  if mode == modes.send_contents then return entity.get_fluid_count(name) > 0 end
  if mode == modes.send_segment_contents and entity.fluids_count > 0 then
    local contents = entity.get_fluid_segment_fluid(1)
    return contents and contents.name == name and contents.amount > 0
  end
  return false
end

local function yields(resource, target)
  if target.type ~= "fluid" and target.quality ~= "any" then
    local quality = resource.quality
    if (target.quality or "normal") ~= (quality and quality.name or "normal") then return false end
  end
  for _, product in pairs(resource.prototype.mineable_properties.products or {}) do
    if target_eq(target, product) then return true end
  end
  return false
end

local function add_entity_type(type_list, to_add_list)
  for name, _ in pairs(to_add_list) do
    type_list[name] = true
  end
end

---@param surface_data SurfaceData
---@param player_position MapPosition
local function generate_distance_data(surface_data, player_position)
  local distance = math2d.position.distance
  for _, groups in pairs(surface_data) do
    for _, group in pairs(groups) do
      group.distance = distance(group.avg_position, player_position)
    end
  end
end

local function to_chunk_position(map_position)
  return { math.floor(map_position.x / 32), math.floor(map_position.y / 32) }
end

---@param entity LuaEntity
---@param entity_type string
---@return boolean
local function is_wire_connected(entity, entity_type)
  if entity_type == "arithmetic-combinator" or entity_type == "decider-combinator" then
    return not not (entity.get_circuit_network(defines.wire_connector_id.combinator_output_red) or entity.get_circuit_network(defines.wire_connector_id.combinator_output_green))
  else
    return not not (entity.get_circuit_network(defines.wire_connector_id.circuit_red) or entity.get_circuit_network(defines.wire_connector_id.circuit_green))
  end
end

local function matches_ingredient(recipe, quality, target)
  if not recipe then return false end
  if target.type ~= "fluid" and target.quality ~= "any"
      and (target.quality or "normal") ~= (quality and quality.name or "normal") then return false end
  for _, ingredient in pairs(recipe.ingredients) do
    if target_eq(target, ingredient) then return true end
  end
  return false
end

local function active_recipe(entity, kind)
  if kind == "assembling-machine" or kind == "furnace" or kind == "rocket-silo" then
    return entity.get_recipe()
  end
end

---@param entities LuaEntity[]
---@param state SearchGuiState
---@param surface_data SurfaceData
---@param surface_statistics SurfaceStatistics
---@param target_item SignalID
---@param force LuaForce
---@param area? BoundingBox Already charted chunk; nil for a surface-wide query.
function Search.process_found_entities(entities, state, surface_data, surface_statistics, target_item, force, area)
  if not next(entities) then return end
  local target_name = target_item.name  ---@cast target_name -?
  local target_type = target_item.type or "item"
  local target_is_item = target_type == "item"
  local target_is_fluid = target_type == "fluid"
  local target_is_virtual = not target_is_item and not target_is_fluid  -- Includes all other SignalIDType, e.g "virtual", "entity"

  local target_quality = target_item.quality --[[@as string]] or "normal"
  local target_quality_is_any = target_quality == "any"

  ---@type ItemFilter
  local target_item_filter = {name = target_name, quality = not target_quality_is_any and target_quality or nil}
  ---@type ItemIDAndQualityIDPair
  local target_item_and_quality = {name = target_name, quality = target_quality}

  local network_signals -- only valid for this query, never across ticks
  for _, entity in pairs(entities) do
    if area then
      if not owns_position(area, entity.position) then goto continue end
    elseif not force.is_chunk_charted(entity.surface, to_chunk_position(entity.position)) then
      goto continue
    end

    local entity_type = entity.type
    local recipe, quality_prototype, ingredient_match
    if not target_is_virtual and (state.consumers or state.producers) then
      recipe, quality_prototype = active_recipe(entity, entity_type)
    end

    -- Signals
    if state.signals then
      if signal_entities[entity_type] then
        local control_behavior = entity.get_control_behavior()
        if control_behavior then
          if configured_output(entity_type, control_behavior, target_item) then
            SearchResults.add_entity(entity, surface_data.signals)
            SearchResults.add_surface_statistics("signal_count", 1, surface_statistics)
            goto signal_done
          end

          if entity_type == "assembling-machine" or entity_type == "furnace" then
            -- Recipe ingredients are configured signals, not inventory contents.
            if not target_is_virtual and control_behavior.circuit_read_ingredients then
              if not (state.consumers or state.producers) then
                recipe, quality_prototype = entity.get_recipe()
              end
              ingredient_match = matches_ingredient(recipe, quality_prototype, target_item)
            end
            if ingredient_match or (control_behavior.circuit_read_contents and (
                (target_is_item and entity.get_item_count(target_item_filter) > 0) or
                (target_is_fluid and entity.get_fluid_count(target_name) > 0))) then
              SearchResults.add_entity(entity, surface_data.signals)
              SearchResults.add_surface_statistics("signal_count", 1, surface_statistics)
            end
          elseif entity_type == "constant-combinator" then
            ---@cast control_behavior LuaConstantCombinatorControlBehavior
            for _, section in ipairs(control_behavior.sections) do
              if section.active then
                for _, filter in ipairs(section.filters) do
                  local signal = filter.value  --[[@as SignalID]]
                  if (filter.min or 0) ~= 0 and signal_eq(target_item, signal) then
                    SearchResults.add_entity(entity, surface_data.signals)
                    SearchResults.add_surface_statistics("signal_count", 1, surface_statistics)
                    goto break_both
                  end
                end
              end
            end
            ::break_both::
          elseif entity_type == "arithmetic-combinator" or entity_type == "decider-combinator" or entity_type == "selector-combinator" then
            ---@cast control_behavior LuaCombinatorControlBehavior
            if sends_signal(control_behavior, target_item) then
              SearchResults.add_entity(entity, surface_data.signals)
              SearchResults.add_surface_statistics("signal_count", 1, surface_statistics)
            end
          elseif entity_type == "reactor" and target_is_item then  -- TODO reactors can also burn fluids
            local burner = entity.burner
            if control_behavior.read_fuel and burner then
              local currently_burning = burner.currently_burning
              if burner.inventory.get_item_count_filtered(target_item_filter) > 0 or
                (currently_burning and target_name == currently_burning.name.name and
                  (target_quality_is_any or target_quality == currently_burning.quality.name)) then
                SearchResults.add_entity(entity, surface_data.signals)
                SearchResults.add_surface_statistics("signal_count", 1, surface_statistics)
              end
            end
          elseif entity_type == "roboport" and target_is_item then
            if control_behavior.read_items_mode == defines.control_behavior.roboport.read_items_mode.logistics and is_wire_connected(entity, entity_type) then
              local logistic_network = entity.logistic_network
              if logistic_network then
                network_signals = network_signals or {}
                local id = logistic_network.network_id
                if network_signals[id] == nil then
                  network_signals[id] = network_has_signal(logistic_network, target_item_and_quality)
                end
                if network_signals[id] then
                  SearchResults.add_entity(entity, surface_data.signals)
                  SearchResults.add_surface_statistics("signal_count", 1, surface_statistics)
                end
              end
            elseif control_behavior.read_items_mode == defines.control_behavior.roboport.read_items_mode.missing_requests then
              -- TODO not possible right now
            end
          elseif entity_type == "space-platform-hub" and target_is_item then
            if control_behavior.read_contents then
              local signal_count = entity.get_item_count(target_item_filter)
              if signal_count > 0 then
                SearchResults.add_entity(entity, surface_data.signals)
                SearchResults.add_surface_statistics("signal_count", 1, surface_statistics)
              end
            elseif control_behavior.read_moving_from then
              -- TODO would be really hacky to get
            elseif control_behavior.read_moving_to then
              -- TODO would be really hacky to get
            end
          elseif entity_type == "train-stop" then
            if control_behavior.read_from_train then
              local train = entity.get_stopped_train()
              if train then
                if target_is_item then
                  local signal_count = train.get_item_count(target_item_filter)
                  if signal_count > 0 then
                    SearchResults.add_entity(entity, surface_data.signals)
                    SearchResults.add_surface_statistics("signal_count", 1, surface_statistics)
                  end
                elseif target_is_fluid then
                  local signal_count = train.get_fluid_count(target_name)
                  if signal_count > 0 then
                    SearchResults.add_entity(entity, surface_data.signals)
                    SearchResults.add_surface_statistics("signal_count", 1, surface_statistics)
                  end
                end
              end
            end
          elseif (entity_type == "container" or entity_type == "logistic-container") and target_is_item then
            -- Read contents and set requests are independent in 2.1.
            if control_behavior.read_contents then
              local signal_count = entity.get_item_count(target_item_filter)
              if signal_count > 0 then
                SearchResults.add_entity(entity, surface_data.signals)
                SearchResults.add_surface_statistics("signal_count", 1, surface_statistics)
              end
            end
          elseif entity_type == "inserter" and target_is_item then
            ---@cast control_behavior LuaInserterControlBehavior
            -- Doesn't check inserter if in pulse mode
            if control_behavior.circuit_read_hand_contents and control_behavior.circuit_hand_read_mode == defines.control_behavior.inserter.hand_read_mode.hold then
              local held_stack = entity.held_stack
              if held_stack and held_stack.valid_for_read and held_stack.name == target_name and (target_quality_is_any or held_stack.quality.name == target_quality) then
                SearchResults.add_entity(entity, surface_data.signals)
                SearchResults.add_surface_statistics("signal_count", 1, surface_statistics)
              end
            end
          elseif single_fluid_box[entity_type] and target_is_fluid then
            if sends_fluid(entity, control_behavior, target_name) then
              SearchResults.add_entity(entity, surface_data.signals)
              SearchResults.add_surface_statistics("signal_count", 1, surface_statistics)
            end
          elseif entity_type == "mining-drill" and not target_is_virtual then
            ---@cast control_behavior LuaMiningDrillControlBehavior
            if control_behavior.circuit_read_resources then
              for _, resource in pairs(control_behavior.resource_read_targets) do
                if resource.valid and resource.amount > 0 and yields(resource, target_item) then
                  SearchResults.add_entity(entity, surface_data.signals)
                  SearchResults.add_surface_statistics("signal_count", 1, surface_statistics)
                  break
                end
              end
            end
          end
        end
      end
    end
    ::signal_done::
    if target_is_virtual then
      -- We've done all processing that there is to be done on virtual signals
      goto continue
    end

    -- An idle furnace can still be found by its last recipe, but that recipe
    -- must not masquerade as an active ingredient signal.
    if not recipe and entity_type == "furnace" and (state.consumers or state.producers) then
      local prev = entity.previous_recipe
      if prev then
        recipe, quality_prototype = prev.name, prev.quality
        if type(recipe) == "string" then recipe = prototypes.recipe[recipe] end
        if type(quality_prototype) == "string" then quality_prototype = prototypes.quality[quality_prototype] end
        ingredient_match = nil
      end
    end

    if state.consumers then
      local consumed = false
      if recipe then
        if ingredient_match == nil then ingredient_match = matches_ingredient(recipe, quality_prototype, target_item) end
        if ingredient_match then
          SearchResults.add_entity_product(entity, surface_data.consumers, recipe)
          SearchResults.add_surface_statistics("consumers_count", 1, surface_statistics)
          consumed = true
        end
      elseif target_is_item and entity_type == "lab" then
        local item_count = entity.get_item_count(target_item_filter)
        if item_count > 0 then
          SearchResults.add_entity(entity, surface_data.consumers)
          SearchResults.add_surface_statistics("consumers_count", 1, surface_statistics)
          consumed = true
        end
      elseif target_is_fluid then
        local consumes_fluid = false
        if entity_type == "generator" or entity_type == "thruster" or fluid_ammo_ingredient_entities[entity_type] then
          consumes_fluid = entity.get_fluid_count(target_name) > 0
        elseif ingredient_entities[entity_type] then
          -- The shared entity query also includes producers, storage and logistics.
          for _, box in pairs(entity.prototype.fluidbox_prototypes) do
            if box.production_type ~= "output" and box.filter and box.filter.name == target_name then
              consumes_fluid = true
              break
            end
          end
        end
        if consumes_fluid then
          SearchResults.add_entity(entity, surface_data.consumers)
          SearchResults.add_surface_statistics("consumers_count", 1, surface_statistics)
        end
      end

      local burner = not consumed and target_is_item and entity.burner
      if burner then
        local currently_burning = burner.currently_burning
        if currently_burning and target_name == currently_burning.name.name and (target_quality_is_any or target_quality == currently_burning.quality.name) then
          SearchResults.add_entity(entity, surface_data.consumers)
          SearchResults.add_surface_statistics("consumers_count", 1, surface_statistics)
        end
      end

      -- Consuming ammo
      if target_is_item and (entity_type == "artillery-turret" or entity_type == "artillery-wagon" or entity_type == "ammo-turret") then
        local item_count = entity.get_item_count(target_item_filter)
        if item_count > 0 then
          SearchResults.add_entity(entity, surface_data.consumers)
          SearchResults.add_surface_statistics("consumers_count", 1, surface_statistics)
        end
      end
    end

    -- Producers
    if state.producers then
      local products = recipe and recipe.products
      if products then
        local quality = quality_prototype and quality_prototype.name or "normal"
        for _, product in pairs(products) do
          if target_eq(target_item, product) and (target_is_fluid or target_quality_is_any or target_quality == quality) then
            SearchResults.add_entity_product(entity, surface_data.producers, recipe)
            SearchResults.add_surface_statistics("producers_count", 1, surface_statistics)
            break
          end
        end
      elseif entity_type == "mining-drill" then
        local mining_target = entity.mining_target
        if mining_target and mining_target.valid and yields(mining_target, target_item) then
          SearchResults.add_entity(entity, surface_data.producers)
          SearchResults.add_surface_statistics("producers_count", 1, surface_statistics)
        end
      elseif target_is_fluid and entity_type == "offshore-pump" then
        if entity.get_fluid_source_fluid() == target_name then
          SearchResults.add_entity(entity, surface_data.producers)
          SearchResults.add_surface_statistics("producers_count", 1, surface_statistics)
        end
      elseif target_is_fluid and (entity_type == "fusion-generator") then
        for _, box in pairs(entity.prototype.fluidbox_prototypes) do
          if box.production_type == "output" and box.filter and box.filter.name == target_name then
            SearchResults.add_entity(entity, surface_data.producers)
            SearchResults.add_surface_statistics("producers_count", 1, surface_statistics)
            break
          end
        end
      end
    end

    -- Storage
    if state.storage then
      if target_is_fluid and (entity_type == "storage-tank" or entity_type == "fluid-wagon") then
        local fluid_count = entity.get_fluid_count(target_name)
        if fluid_count > 0 then
          SearchResults.add_entity_storage_fluid(entity, surface_data.storage, fluid_count)
          SearchResults.add_surface_statistics("fluid_count", fluid_count, surface_statistics)
        end
      elseif target_is_item and (entity_type == "character-corpse" or item_storage_entities[entity_type]) then
        -- Entity is an inventory entity
        local item_count = entity.get_item_count(target_item_filter)
        if item_count > 0 then
          SearchResults.add_entity_storage(entity, surface_data.storage, item_count, surface_statistics)
        end
      end
    end

    -- Modules
    if state.modules then
      if target_is_item and modules_entities[entity_type] then
        local inventory = entity.get_module_inventory()
        if inventory then
          local item_count = inventory.get_item_count_filtered(target_item_filter)
          if item_count > 0 then
            SearchResults.add_entity_module(entity, surface_data.modules, item_count)
            SearchResults.add_surface_statistics("module_count", item_count, surface_statistics)
          end
        end
      end
    end

    -- Requesters
    if target_is_item and state.requesters then
      local requester, amount = entity, 0
      if entity_type == "item-request-proxy" then
        requester = entity.proxy_target
        for _, item in pairs(entity.item_requests or {}) do
          if item.name == target_name and (target_quality_is_any or (item.quality or "normal") == target_quality) then
            amount = amount + item.count
          end
        end
      elseif request_entities[entity_type] then
        for _, point in pairs(entity.get_logistic_point() or {}) do
          for _, filter in pairs(point.filters or {}) do
            -- A nonzero logistic minimum requires exact quality; range/any filters are auto-trash only.
            if filter.count > 0 and filter.name == target_name and (not filter.type or filter.type == "item")
                and (target_quality_is_any or (filter.quality or "normal") == target_quality) then
              amount = amount + filter.count
            end
          end
        end
      end
      if amount > 0 and requester and requester.valid and requester.surface == entity.surface and requester.force == entity.force then
        SearchResults.add_entity_request(requester, surface_data.requesters, amount)
        SearchResults.add_surface_statistics("request_count", amount, surface_statistics)
      end
    end

    -- Ground
    if target_is_item and state.ground_items then
      if entity_type == "item-entity" then
        local stack = entity.stack
        if stack and stack.valid_for_read and stack.name == target_name and (target_quality_is_any or stack.quality.name == target_quality) then
          -- The button counts locations. Keep actual dropped items separate from stored stock.
          SearchResults.add_entity_storage(entity, surface_data.ground_items, stack.count)
          SearchResults.add_surface_statistics("ground_count", 1, surface_statistics)
          SearchResults.add_surface_statistics("ground_items", stack.count, surface_statistics)
        end
      end
    end

    -- Logistics
    if state.logistics then
      -- Other enabled categories can add inserters and pumps to the same query.
      if target_is_item and item_logistic_entities[entity_type] then
        if entity_type == "inserter" then
          local held_stack = entity.held_stack
          if held_stack and held_stack.valid_for_read and held_stack.name == target_name and (target_quality_is_any or held_stack.quality.name == target_quality) then
            SearchResults.add_entity_storage(entity, surface_data.logistics, held_stack.count)
            SearchResults.add_surface_statistics("item_count", held_stack.count, surface_statistics)
          end
        else
          local item_count = entity.get_item_count(target_item_filter)
          if item_count > 0 then
            SearchResults.add_entity_storage(entity, surface_data.logistics, item_count)
            SearchResults.add_surface_statistics("item_count", item_count, surface_statistics)
          end
        end
      elseif target_is_fluid and fluid_logistic_entities[entity_type] then
        local fluid_count = entity.get_fluid_count(target_name)
        if fluid_count > 0 then
          SearchResults.add_entity_storage_fluid(entity, surface_data.logistics, fluid_count)
          SearchResults.add_surface_statistics("fluid_count", fluid_count, surface_statistics)
        end
      end
    end
    ::continue::
  end
end

---@param target_item SignalID
---@return EntityName[]?
local function get_target_entity_names(target_item)
  local target_name = target_item.name

  local kind = target_item.type or "item"
  if kind == "entity" then
    if prototypes.entity[target_name] then return {target_name} end
    return
  end
  if kind == "fluid" then
    return storage.fluid_to_entities and storage.fluid_to_entities[target_name]
  end
  if kind ~= "item" then return end

  -- Check hardcoded mod overrides
  local placeholders = mod_placeholder_entities[target_name]
  if placeholders then
    local names = {}
    for _, name in ipairs(placeholders) do
      if prototypes.entity[name] then names[#names + 1] = name end
    end
    if #names > 0 then return names end
  end

  -- Get all associated items from entity.items_to_place_this,
  -- entity.mineable_properties, item.place_result, item.plant_result
  local associations = storage.item_to_entities
  if associations[target_name] then return associations[target_name] end

  -- Or just try an entity with the same name as the item
  if prototypes.entity[target_name] then
    return {target_name}
  end
end

-- A fluid has no quality. For an exact ordinary item, resource and corpse
-- prototypes may have no native quality filter match. Keep the name query
-- and apply the exact comparison below rather than dropping those locations.
local function entity_query(state, target)
  if not state.entities then return end
  local names = get_target_entity_names(target)
  if not names or #names == 0 then return end
  local quality = target.quality or "normal"
  if target.type == "fluid" or not script.feature_flags.quality or quality == "any" then return names end
  if quality == "normal" then
    for _, name in ipairs(names) do
      local proto = prototypes.entity[name]
      if proto and (proto.type == "resource" or proto.type == "character-corpse" or proto.type == "corpse") then
        return names, nil, true
      end
    end
  end
  return names, quality
end

local function record_entity(entity, surface_data, statistics, ordinary)
  if ordinary and entity.quality and entity.quality.name ~= "normal" then return end
  if entity.type == "resource" then
    local amount, unit = SearchResults.add_entity_resource(entity, surface_data.entities)
    if unit then SearchResults.add_surface_statistics(unit, amount, statistics) end
  else
    SearchResults.add_entity(entity, surface_data.entities)
    SearchResults.add_surface_statistics("entity_count", 1, statistics)
  end
end

-- The scan unit is either one charted chunk or a whole surface. Keep the two
-- entity queries separate: corpses and dropped items have no player force.
local function scan_area(job, surface, data, stats, area)
  local force, target, state = job.force, job.target_item, job.state
  if next(job.type_list) then
    local entities = surface.find_entities_filtered{area = area, type = job.type_list, force = force}
    Search.process_found_entities(entities, state, data, stats, target, force, area)
  end
  if next(job.neutral_type_list) then
    local entities = surface.find_entities_filtered{area = area, type = job.neutral_type_list}
    Search.process_found_entities(entities, state, data, stats, target, force, area)
  end
  if state.map_tags then
    for _, tag in pairs(force.find_chart_tags(surface, area)) do
      if signal_eq(target, tag.icon) and (area and owns_position(area, tag.position)
          or not area and force.is_chunk_charted(surface, to_chunk_position(tag.position))) then
        SearchResults.add_tag(tag, data.map_tags)
        SearchResults.add_surface_statistics("tag_count", 1, stats)
      end
    end
  end
  if not job.entity_names then return end
  local entities = surface.find_entities_filtered{area = area, name = job.entity_names,
    quality = job.entity_quality, force = {force, "neutral"}}
  for _, entity in pairs(entities) do
    local p = entity.position
    if area and owns_position(area, p) or not area and force.is_chunk_charted(surface, to_chunk_position(p)) then
      record_entity(entity, data, stats, job.ordinary_only)
    end
  end
end

local function finish_surface(job, player, surface, data, stats)
  SearchResults.finish_surface(data)
  if surface == player.surface then generate_distance_data(data, player.position) end
  local id = surface.index
  job.data[id], job.statistics[id], job.result_surfaces[id] = data, stats, surface
  job.current_surface_search_data = nil
  return id
end

local function finish_search(job, player_data)
  SearchGui.build_results(job.data, job.statistics, player_data, job.force, job.result_surfaces)
  SearchGui.hide_search_progress(player_data.refs)
  player_data.refs.sort_results_dropdown.enabled = true
  storage.current_searches[job.player.index] = nil
end

local function requested_surfaces(player, state)
  return state.all_surfaces and filtered_surfaces() or {player.surface}
end

local function reset_scan(search_data, player)
  -- Old saved jobs lack the full original scope. Restart those from the current view.
  -- A previous force's surface list is not a request from its replacement.
  -- In particular a local query must follow the new player's actual world.
  if search_data.force ~= player.force then search_data.surfaces = nil end
  search_data.surfaces = search_data.surfaces or requested_surfaces(player, search_data.state)
  search_data.force = player.force
  search_data.data = {}
  search_data.statistics = {}
  search_data.result_surfaces = {}
  search_data.current_surface_search_data = nil
  search_data.stock_version = 3
  search_data.entity_names, search_data.entity_quality, search_data.ordinary_only = entity_query(search_data.state, search_data.target_item)
  search_data.search_complete = false
  search_data.not_started_surfaces = {}
  for i, surface in ipairs(search_data.surfaces) do
    search_data.not_started_surfaces[i] = surface
  end
end

local function advance_search(player, player_data, search_data)
  local refs = player_data.refs
  local force = player.force
  if search_data.stock_version ~= 3 or not search_data.surfaces or not search_data.force or not search_data.force.valid or search_data.force ~= force then
    if not search_data.force_results_cleared then SearchGui.invalidate_force_results(player, player_data) end
    search_data.force_results_cleared = nil
    reset_scan(search_data, player)
  end

  player_data.result_all_surfaces = search_data.state.all_surfaces
  if search_data.blocking then
    for _, surface in ipairs(search_data.not_started_surfaces) do
      if surface.valid then
        local data, stats = get_default_surface_data(), {}
        scan_area(search_data, surface, data, stats)
        finish_surface(search_data, player, surface, data, stats)
      end
    end
    return finish_search(search_data, player_data)
  end

  if search_data.search_complete then return finish_search(search_data, player_data) end

  local current_surface_search_data = search_data.current_surface_search_data
  if not current_surface_search_data or not current_surface_search_data.surface.valid then
    -- Start next surface
    local next_surface = table.remove(search_data.not_started_surfaces)
    if not next_surface then
      -- All surfaces are complete
      search_data.search_complete = true
      return
    end

    if not next_surface.valid then return end  -- Will try another surface next tick

    -- Setup next surface data
    search_data.current_surface_search_data = {
      surface = next_surface,
      surface_data = get_default_surface_data(),
      surface_statistics = {},
      chunk_iterator = next_surface.get_chunks(),
    }

    local total = #search_data.surfaces
    if total > 1 then
      refs.searching_label.caption = {"search-gui.searching-surface", total - #search_data.not_started_surfaces, total,
        SearchGui.build_surface_name(true, next_surface).caption}
    else
      refs.searching_label.caption = {"search-gui.searching"}
    end
    return  -- Start next surface processing on next tick
  end


  local chunk_iterator = current_surface_search_data.chunk_iterator
  if not chunk_iterator.valid then
    -- This surface was popped before the first slice. A lost iterator is
    -- not completion: discard only the private partial totals, then acquire
    -- a fresh iterator for the same live surface on its next turn.
    local unfinished = current_surface_search_data.surface
    search_data.current_surface_search_data = nil
    if unfinished.valid then
      local pending = search_data.not_started_surfaces
      pending[#pending + 1] = unfinished
    end
    return
  end

  local current_surface = current_surface_search_data.surface
  local chunks_processed = 0
  -- Zero was permitted by older settings, but must not stall a search.
  local chunks_per_tick = math.max(1, settings.global["fs-chunks-per-tick"].value)
  local data, stats = current_surface_search_data.surface_data, current_surface_search_data.surface_statistics
  while chunks_processed < chunks_per_tick do
    local chunk = chunk_iterator()
    if not chunk then
      local index = finish_surface(search_data, player, current_surface, data, stats)
      SearchGui.build_results(search_data.data, search_data.statistics, player_data, force, search_data.result_surfaces, index)
      return
    end

    chunks_processed = chunks_processed + 1
    if force.is_chunk_charted(current_surface, chunk) then
      scan_area(search_data, current_surface, data, stats, chunk.area)
    end
  end
end

-- This is the mod's only tick consumer. Derive the subscription from saved jobs on load.
local ticking, on_tick = false, nil
function Search.sync_tick()
  local active = storage.fs_renamed ~= nil or (storage.fs_draws ~= nil and next(storage.fs_draws) ~= nil)
    or (storage.current_searches ~= nil and next(storage.current_searches) ~= nil)
  if active == ticking then return end
  script.on_event(defines.events.on_tick, active and on_tick or nil)
  ticking = active
end

on_tick = function()
  if storage.fs_renamed then Control.refresh_renamed_surfaces() end
  if storage.fs_draws and next(storage.fs_draws) then ResultLocation.draw_next() end
  local jobs = storage.current_searches
  local index = storage.next_search_player
  if not (index and jobs[index]) then index = next(jobs) end
  local first_waiter
  while index and index ~= first_waiter do
    local search_data = jobs[index]
    -- Capture the successor while the key exists: advancement or cancellation can retire it.
    local following = next(jobs, index) or next(jobs)
    if following == index then following = nil end
    local player = game.get_player(index)
    local player_data = storage.players[index]
    if not player or not player.valid or not search_data.player.valid or player ~= search_data.player or
      not player_data or not player_data.refs.frame.valid then
      jobs[index] = nil
    elseif not search_data.blocking or search_data.tick_triggered + DEBOUNCE_TICKS < game.tick then
      storage.next_search_player = following
      advance_search(player, player_data, search_data)
      if not jobs[index] then Search.sync_tick() end
      return -- One ready search per tick, then give the next player a turn.
    else
      first_waiter = first_waiter or index
    end
    index = following
  end
  if not first_waiter then Search.sync_tick() end
end

---@param target_item SignalID
---@param state SearchGuiState
---@param player LuaPlayer
---@param immediate? boolean
---@return boolean
function Search.find_machines(target_item, state, player, immediate)
  local target_name = target_item.name
  if target_name == nil then
    -- 'Unknown signal selected'
    return false
  end

  -- Crafting Combinator adds signals for recipes, which players sometimes mistake for items/fluids
  if target_item.type == "virtual" and not state.signals and not state.map_tags
    and (script.active_mods["crafting_combinator"] or script.active_mods["crafting_combinator_xeraph"]) then
    local recipe = prototypes.recipe[target_name]
    if recipe then
      player.print({"search-gui.recipe-signal"})
      return false
    end
  end

  local target_type = target_item.type or "item"
  local target_is_item = target_type == "item"
  local target_is_fluid = target_type == "fluid"

  local entity_types = {}
  local neutral_entity_types = {}
  if (target_is_item or target_is_fluid) and state.consumers then
    add_entity_type(entity_types, ingredient_entities)

    -- Only add turrets if target is ammo
    if target_is_item and prototypes.item[target_name] and prototypes.item[target_name].type == "ammo" then
      add_entity_type(entity_types, item_ammo_ingredient_entities)
    elseif target_is_fluid then
      add_entity_type(entity_types, fluid_ammo_ingredient_entities)
    end
  end
  if (target_is_item or target_is_fluid) and state.producers then
    add_entity_type(entity_types, product_entities)
  end
  if target_is_item and state.storage then
    add_entity_type(entity_types, item_storage_entities)
    add_entity_type(neutral_entity_types, neutral_item_storage_entities)
  end
  if target_is_fluid and state.storage then
    add_entity_type(entity_types, fluid_storage_entities)
  end
  if target_is_item and state.requesters then
    add_entity_type(entity_types, request_entities)
  end
  if target_is_item and state.modules then
    add_entity_type(entity_types, modules_entities)
  end
  if target_is_item and state.logistics then
    add_entity_type(entity_types, item_logistic_entities)
  end
  if target_is_fluid and state.logistics then
    add_entity_type(entity_types, fluid_logistic_entities)
  end
  if target_is_item and state.ground_items then
    add_entity_type(neutral_entity_types, ground_entities)
  end
  if state.signals then
    add_entity_type(entity_types, signal_entities)
  end
  local type_list = map_to_list(entity_types)
  local neutral_type_list = map_to_list(neutral_entity_types)

  local non_blocking_setting = settings.global["fs-non-blocking-search"].value
  local non_blocking_search = non_blocking_setting == "on" or (non_blocking_setting == "multiplayer" and game.is_multiplayer())
  local search_data = {
    blocking = not non_blocking_search,
    tick_triggered = game.tick - (immediate and DEBOUNCE_TICKS or 0),
    state = state,
    target_item = target_item,
    type_list = type_list,
    neutral_type_list = neutral_type_list,
    player = player,
  }
  reset_scan(search_data, player)
  storage.current_searches[player.index] = search_data
  if not ticking then Search.sync_tick() end
  return true
end

Search.on_load = Search.sync_tick

return Search
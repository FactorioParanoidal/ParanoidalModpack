beltutil = require("beltutil")
pipeutil = require("pipeutil")
autodeconstruct = {}

local math2d = require("math2d")

local blacklist_surface_prefixes = prototypes.mod_data["autodeconstruct-blacklist"].data.surfaces
local RESOURCE_CHECK_TIME = 15
local RESOURCE_EJECT_TIME = 30
local DECONSTRUCT_TIMEOUT = 1800
local BELT_CHECK_TIME = 15
local BELT_INACTIVITY_TIME = 180
local BELT_TIMEOUT = 1800


local cancelling_pipe_order

local function describe(entity)
  return {name=entity.name, position=entity.position, surface={name=entity.surface.name}}
end

local function find_all_entities(entity_type)
  local entities = {}
  for _, surface in pairs(game.surfaces) do
    if surface and surface.valid then
      for _,entity in pairs(surface.find_entities_filtered{type = entity_type}) do
        table.insert(entities, entity)
      end
    end
  end
  return entities
end


local function check_drill(drill)
  if storage.blacklist[drill.name] then return end

  local target = drill.mining_target
  if target and target.valid and target.amount > 0 then
    return -- this should also filter out pumpjacks and infinite resources
  end

  -- Skip a repeated order probe only for a check already accepted this tick.
  -- A previously ineligible drill can still become eligible within the tick.
  local tick, unit = game.tick, drill.unit_number
  local batch = storage.drill_check_batch
  if unit and batch and batch.tick == tick and batch.units[unit] then return end
  if drill.to_be_deconstructed() then return end
  if not batch or batch.tick ~= tick then
    batch = {tick = tick, units = {}}
    storage.drill_check_batch = batch
  end
  if unit then batch.units[unit] = true end
  local queue, due = storage.drill_queue, tick + RESOURCE_CHECK_TIME
  local tail = queue[#queue]
  -- Only adjacent checks due together may share a FIFO. Never jump a belt or drill job.
  if tail and tail.tick == due and (tail.check_drill or tail.checks) then
    if not tail.checks then
      tail.checks, tail.first, tail.last = {tail.check_drill}, 1, 1
      tail.check_drill = nil
    end
    tail.last = tail.last + 1
    tail.checks[tail.last] = drill
  else
    queue[#queue + 1] = {tick=due, check_drill=drill}
  end
end


function autodeconstruct.init_globals()
  -- Update the blacklist with the current setting value (whitespace, comma, and semicolon are valid separators)
  storage.blacklist = {}
  for token in string.gmatch(settings.global["autodeconstruct-blacklist"].value,"([^%s,;]+)") do
    if prototypes.entity[token] then
      storage.blacklist[token] = true
    end
  end
  
  -- Update the ore blacklist with the current setting value (whitespace, comma, and semicolon are valid separators)
  storage.ore_blacklist = {}
  for token in string.gmatch(settings.global["autodeconstruct-ore-blacklist"].value,"([^%s,;]+)") do
    if prototypes.entity[token] then
      storage.ore_blacklist[token] = true
    end
  end
  
  -- Find largest-range miner in the game (only check drills not on the blacklist)
  -- New in 2.0.57: Check quality-provided bonus to mining radius
  local max_quality_radius_bonus = -math.huge
  local max_quality = nil
  for _,q in pairs(prototypes.quality) do
    if q.mining_drill_mining_radius_bonus > max_quality_radius_bonus then
      max_quality_radius_bonus = q.mining_drill_mining_radius_bonus
      max_quality = q
    end
  end
  log("Found quality mining radius bonus of "..tostring(max_quality_radius_bonus))
  local new_max_radius = 1
  local drill_prototypes = prototypes.get_entity_filtered{{filter="type",type="mining-drill"}}
  for _, p in pairs(drill_prototypes) do
    if not storage.blacklist[p.name] then
      if p.mining_drill_radius then
        local this_offset = p.radius_visualisation_specification.offset
        local this_max_offset = math.max(math.abs(this_offset.x or this_offset[1]), math.abs(this_offset.y or this_offset[2]))
        local this_max_radius = p.get_mining_drill_radius(max_quality) + this_max_offset
        if this_max_radius > new_max_radius then
          new_max_radius = this_max_radius
          log("New max radius found with radius "..tostring(p.get_mining_drill_radius(max_quality)).." and offset "..serpent.line(this_offset).." for total radius of "..tostring(this_max_radius))
        end
      end
    end
  end
  storage.max_radius = math.ceil(new_max_radius*2)+1
  log("storage.max_radius updated to " .. tostring(storage.max_radius))
  if storage.debug then msg_all({"autodeconstruct-debug", "Максимальный радиус обновлён: " .. storage.max_radius}) end

  -- Find the largest drop-distance in the game to search for targeting entities
  local new_target_radius = 1
  local targeter_prototypes = prototypes.get_entity_filtered{{filter="type",type={"mining-drill","inserter","assembling-machine","furnace","loader","loader-1x1"}}}
  for _,p in pairs(targeter_prototypes) do
    local drop_distance = 0
    if p.type == "inserter" then
      local drop_pos = p.inserter_drop_position or {0,0}
      drop_distance = math.max(math.abs(drop_pos.x or drop_pos[1]), math.abs(drop_pos.y or drop_pos[2]))
    elseif p.type == "loader" or p.type == "loader-1x1" then
      drop_distance = math.abs(p.container_distance)
    else
      local drop_pos = p.vector_to_place_result or {0,0}
      drop_distance = math.max(math.abs(drop_pos.x or drop_pos[1]), math.abs(drop_pos.y or drop_pos[2]))
    end
    if drop_distance > new_target_radius then
      new_target_radius = drop_distance
      log("New target found of "..p.name.." for radius of "..tostring(new_target_radius))
    end
  end
  storage.target_radius = math.ceil(new_target_radius*2)+1
  log("storage.target_radius updated to " .. tostring(storage.target_radius))
  if storage.debug then msg_all({"autodeconstruct-debug", "Радиус поиска обновлён: " .. storage.target_radius}) end

  pipeutil.cache_pipe_categories()
  
  -- Clear existing deconstruction work and the corresponding same-tick deduplication set.
  storage.drill_queue = {}
  storage.drill_check_batch = nil

  -- Look for existing depleted miners based on current settings, and re-add them to the queue
  local drill_entities = find_all_entities('mining-drill')
  for _, drill_entity in pairs(drill_entities) do
    check_drill(drill_entity)
  end
end


-- Find the target entity the miner/inserter/assembler/furnace/loader is dropping in, if any
local function find_target(entity)
  if (entity.type == "loader" or entity.type == "loader-1x1") and entity.loader_type == "input" then
    -- Only care about chests that loaders are filling
    local container = entity.loader_container
    if container and container.valid then
      return container
    else
      -- Look for a ghost
      local ghost = entity.surface.find_entity("entity-ghost", util.moveposition(entity.position, entity.direction, 0.5*math.floor(entity.prototype.radius*4)))
      if ghost and ghost.valid then
        return ghost
      end
    end
  elseif entity.drop_target then  -- works when target is a chest
    if storage.debug then msg_all({"autodeconstruct-debug", "Найдено: " .. entity.drop_target.name .. "; координаты: " .. util.positiontostr(entity.drop_target.position)}) end
    return entity.drop_target
  else
    local entities = entity.surface.find_entities_filtered{position=entity.drop_position, limit=1}  -- works when target is a belt, or when entity is a ghost or hasn't started dropping in chest yet
    if #entities > 0 then
      if storage.debug then msg_all({"autodeconstruct-debug", "Найдено: " .. entities[1].name .. "; координаты: " .. util.positiontostr(entities[1].position)}) end
      return entities[1]
    end
  end
end

local function find_targeting(entity, types)
  local targeting = {}
  local surface = entity.surface
  local area = math2d.bounding_box.create_from_centre(entity.position, storage.target_radius)
  local found_entities = surface.find_entities_filtered{area=area, type=types}
  for _, e in pairs(found_entities) do
    if find_target(e) == entity then
      table.insert(targeting, e)
    end
  end
  local found_ghosts = surface.find_entities_filtered{area=area, ghost_type=types}
  for _, e in pairs(found_ghosts) do
    if find_target(e) == entity then
      table.insert(targeting, e)
    end
  end
  if entity.type == 'loader' or entity.type == 'loader-1x1' then
    if entity.loader_type == "output" then
      if entity.loader_container and entity.loader_container.valid then
        table.insert(targeting, entity.loader_container)
      else -- Check for any ghost in the pickup spot
        local ghost = entity.surface.find_entity("entity-ghost", util.moveposition(entity.position, entity.direction, -0.5*math.floor(entity.prototype.radius*4)))
        if ghost and ghost.valid then
          table.insert(targeting, ghost)
        else -- Just assume something is there, checking for all possible rails and rail ghosts is annoying
          table.insert(targeting, entity)
        end
      end
    end
  end

  if storage.debug then msg_all({"autodeconstruct-debug", "Объектов, направленных к цели: " .. #targeting}) end

  return targeting
end

local function has_extractor(entity)
  local debug_enabled = storage.debug
  local count = 0
  for _, e in pairs(entity.surface.find_entities_filtered{area=math2d.bounding_box.create_from_centre(entity.position, storage.target_radius), type="inserter"}) do
    if e.pickup_target == entity then
      if not debug_enabled then return true end
      count = count + 1
    end
  end
  if debug_enabled then msg_all({"autodeconstruct-debug", "Объектов, забирающих предметы: " .. count}) end
  return count > 0
end

local function queue_deconstruction(drill)
  storage.drill_queue = storage.drill_queue or {}
  local decon_tick = game.tick + RESOURCE_EJECT_TIME  -- by default, wait just long enough to eject the last item
  local timeout_tick = decon_tick + DECONSTRUCT_TIMEOUT  -- wait at most 30 seconds for items to clear out
  -- Drill to deconstruct
  local target = find_target(drill)
  -- Belt to deconstruct
  local target_line = beltutil.find_target_line(drill, target)
  if target_line then
    target = nil  -- Don't look for chest stuff if we have a transport line
  end
  local lp = nil
  -- Chest to deconstruct
  if target then
    if target.type == "logistic-container" then
      lp = target.get_logistic_point(defines.logistic_member_index.logistic_container)  -- logistic container means keep target and store logistic point
    elseif target.type ~= "container" and target.type ~= "linked-container" then
      target = nil  -- not logistic container and not container means don't keep target, it's something we can't deconstruct
    end
  end
  if target and not lp and not has_extractor(target) then
    target = nil  -- No inserters removing from this chest and no logistics, so no point in waiting to deconstruct
  end
  table.insert(storage.drill_queue, {tick=decon_tick, timeout=timeout_tick, drill=drill, target=target, target_lp=lp, target_line=target_line})
end


function autodeconstruct.on_resource_depleted(event)
  local resource = event.entity
  if storage.ore_blacklist[resource.name] or resource.prototype.infinite_resource then
    if storage.debug then
      msg_all({"autodeconstruct-debug", "Тик: ".. tostring(game.tick) .. ", количество: " .. resource.amount .. ", категория ресурса: " .. resource.prototype.resource_category .. ", бесконечный ресурс: " .. tostring(resource.prototype.infinite_resource) .. ", ресурс в исключениях: " .. tostring(storage.ore_blacklist[resource.name])})
    end
    return
  end
  local drills = resource.surface.find_entities_filtered{area=math2d.bounding_box.create_from_centre(resource.position, storage.max_radius), type='mining-drill'}
  
  if storage.debug then msg_all({"autodeconstruct-debug", "Тик: ".. tostring(game.tick) .. ", найдено буров: " .. #drills}) end

  for _, drill in pairs(drills) do
    check_drill(drill)
  end
end

function autodeconstruct.on_cancelled_deconstruction(event)
  if event.player_index ~= nil or event.entity == cancelling_pipe_order then return end

  if storage.debug then msg_all({"autodeconstruct-debug", util.positiontostr(event.entity.position) .. " — время ожидания сноса истекло, повторная проверка"}) end
  -- If another mod cancelled deconstruction of a miner, check this miner again
  check_drill(event.entity)
end


local function deconstruct_tiles(entity, pipe_plan)
  if entity.valid and settings.global["autodeconstruct-remove-tiles"].value then
    local area = entity.bounding_box
    if not pipe_plan or not pipeutil.plan_uses_area(pipe_plan, area) then
      entity.surface.deconstruct_area{area=area, force=entity.force, super_forced=true}
    end
  end
end


local function deconstruct_beacons(beacons, drill, pipe_plan)
  if not beacons then return end
  for _,beacon in pairs(beacons) do
    if beacon.valid and not beacon.to_be_deconstructed() and not storage.blacklist[beacon.name] then
      local beacon_busy = false
      -- Receiving entities still show up if they are marked for deconstruction, so we have to check them all
      for _,receiver in pairs(beacon.get_beacon_effect_receivers()) do
        if receiver ~= drill then
          if not receiver.to_be_deconstructed() then
            beacon_busy = true
            break
          end
        end
      end
      if not beacon_busy then
        local ent_dat = describe(beacon)
        if beacon.order_deconstruction(beacon.force) then
          deconstruct_tiles(beacon, pipe_plan)
          if beacon and beacon.valid then
            debug_message_with_position(beacon, "помечено для сноса")
          else
            debug_message_with_position(ent_dat, "снесено немедленно")
          end
        end
      end
    end
  end
end


-- Returns true if the belt is safe to deconstruct and the only targeter (if any) is the to-be-deconstructed drill
local function check_is_belt_deconstructable(target, drill, deconstruct_wired)
  if target and target.valid and target.minable and target.prototype.selectable_in_game and
     (not storage.blacklist[target.name]) and beltutil.belt_type_check[target.type] and 
     (deconstruct_wired or not target.get_control_behavior()) then
    -- This belt is safe to deconstruct if necessary
    local targeting = find_targeting(target, {'mining-drill', 'inserter', 'assembling-machine', 'furnace'})
    
    if #targeting == 0 then
      if storage.debug then
        debug_message_with_position(target, "Проверена цель "..tostring(target.unit_number).."; направленных к ней объектов: "..tostring(#targeting)..". Действующих связей нет.")
      end
      return true
    else
    
      for _,targeter in pairs(targeting) do
        if targeter ~= drill and not targeter.to_be_deconstructed() then
          if storage.debug then
            debug_message_with_position(target, "Проверена цель "..tostring(target.unit_number).."; направленных к ней объектов: "..tostring(#targeting)..". Есть новая связь: конвейер используется.")
          end
          return false  -- targeted by a different drill or inserter that is not marked for deconstruction, so it is in use
        end
      end
      
      if storage.debug then
        debug_message_with_position(target, "Проверена цель "..tostring(target.unit_number)..": к ней направлен только прежний бур.")
      end
      return true
    end
  else
    return false
  end
end


local function belt_string(belt)
  return string.format("[%d] %s %s",belt.unit_number, belt.name , util.positiontostr(belt.position))
end

local function log_belts(belts, label)
  local log_list = {}
  for k=1,#belts do
    log_list[k] = belt_string(belts[k])
  end
  log(label..":\n"..serpent.block(log_list))
end

local function deconstruct_belts(target, drill)
  local to_deconstruct_list = {}
  local to_deconstruct_map = {}
  local deconstruct_wired = settings.global["autodeconstruct-remove-wired-belts"].value

  -- Check if the saved target of this drill is a belt.
  if not target or not target.valid or not (target.type == "transport-belt" or target.type == "underground-belt" or target.type == "splitter") then
    return
  end
  local starting_belt = target
  
  --    Start at the first belt and deconstruct and its upstream belts it if possible.
  --    Then check the belt downstream of that one in case it has another upstream path, and so on.
  --    Luckily, once a belt is marked for deconstruction, it no longer appears in belt_neighbours for anything
  
  -- 3. Go to each downstream belt and see if everything upstream of it can be removed
  local downstream_belts_to_check = {starting_belt}
  while downstream_belts_to_check[1] do
    local next_start_belt = table.remove(downstream_belts_to_check)
    if check_is_belt_deconstructable(next_start_belt, drill, deconstruct_wired) then
      local upstream_belts_to_check = beltutil.get_belt_inputs(next_start_belt, to_deconstruct_map)  -- List of belts upstream of the first safe belt
      local upstream_belts_to_deconstruct = {}
      local upstream_belts_checked = {}
      upstream_belts_checked[next_start_belt.unit_number] = true
      
      -- 3a. Check if deconstructing this belt will interfere with sideloading downstream
      --  v
      -- >>>  bad to remove leftmost but okay to remove upper (input count = 2)  type 2A
      --
      --  v
      -- >>>  okay to remove any one belt  (input count = 3)  type 3
      --  ^ 
      --
      -- >>>  okay to remove any one belt (input count = 1)  type 1A
      --
      --  v
      --  >>  okay to remove any one belt (input count = 1)  type1B
      --
      --  v
      --  >>  bad to remove any belt (input count = 2)  type 2B
      --  ^
      --
      -- Conclusion: If input_count == 2, to be safe don't remove the last belt. It may be removed safely once more miners in the patch are exhausted.
      local sideload_safe = true
      local next_start_outputs = beltutil.get_belt_outputs(next_start_belt, to_deconstruct_map)
      for _,belt in pairs(next_start_outputs) do
        if belt.type == "transport-belt" and #belt.belt_neighbours.inputs == 2 then
          -- Check if it's type 2A or 2B
          -- If the other input belt is directly opposite from the original belt, then it is side-load unsafe
          for _,input in pairs(belt.belt_neighbours.inputs) do
            if input ~= next_start_belt then
              if input.position.x == next_start_belt.position.x or input.position.y == next_start_belt.position.y then
                sideload_safe = false  -- one of the output belts from this is side-loaded and might reconnect incorrectly if this start_belt were removed
                break
              end
            end
          end
          if not sideload_safe then
            break
          end
        end
      end
      if sideload_safe then
        table.insert(upstream_belts_to_deconstruct, next_start_belt)
      else
        debug_message_with_position(next_start_belt, "Боковая загрузка небезопасна")
      end
      
      -- 3b. Follow the tree upstream, make a list of all the belts we travel and stop if we find another dropping entity
      local belt_in_use = false
      while upstream_belts_to_check[1] do
        local next_belt = table.remove(upstream_belts_to_check)
        if not check_is_belt_deconstructable(next_belt, drill, deconstruct_wired) then
          -- Found a belt that has another target.  We can't remove any belts up this tree, including this next_start_belt.
          -- Also don't check any belts that are downstream of our current next_start_belt because something upstream is in use
          belt_in_use = true
          break
        end
        
        -- This belt does not have any other targets
        table.insert(upstream_belts_to_deconstruct, next_belt)
        upstream_belts_checked[next_belt.unit_number] = true
      
        -- Check if it has any upstream belts to keep traveling on
        for _,belt in pairs(beltutil.get_belt_inputs(next_belt, to_deconstruct_map)) do
          -- This is a new one, add it to check in a future iteration
          if not upstream_belts_checked[belt.unit_number] then
            table.insert(upstream_belts_to_check, belt)
          end
        end
      end
      
      -- 3c. If no other users were found, deconstruct all the upstream belts, 
      --   including the one we started at if it's sideload-safe, since if we got here we did not find any other users attached
      --   ALSO need to account for any new downstream belts from splitters found upstream
      if not belt_in_use then
        for _,belt in pairs(upstream_belts_to_deconstruct) do
          if not to_deconstruct_map[belt.unit_number] then
            table.insert(to_deconstruct_list, belt)
            to_deconstruct_map[belt.unit_number] = true
          end
          
        end
        -- Once all the upstream belts are added to the list of already-checked belts,
        -- look at their downstream belts to see if there are any new ones
        
        for _,belt in pairs(upstream_belts_to_deconstruct) do
          local outputs = beltutil.get_belt_outputs(belt, to_deconstruct_map)
          for _,downstreambelt in pairs(outputs) do
            if downstreambelt ~= next_start_belt then
              table.insert(downstream_belts_to_check,downstreambelt)
            end
          end
        end
        
        -- SKIP THIS PART since we ALWAYS find the belts downstream of the starting belt (it's included in the upstream belts we look downstream from)
        -- Keep looking downstream, even if this particular isn't sideload safe. If the next belt can be deconstructed then it doesn't matter.
        --for counter,belt in pairs(next_start_outputs) do
        --  if belt ~= next_start_belt then
        --    local found = false
        --    for _,downstreambelt in pairs(downstream_belts_to_check) do
        --      if belt == downstreambelt then
        --        found = true
        --        break
        --      end
        --    end
        --    if found == false then
        --      for _,upstreambelt in pairs(upstream_belts_to_deconstruct) do
        --        if belt == upstreambelt then
        --          found = true
        --          break
        --        end
        --      end
        --    end
        --    if found == false then
        --      log(string.format("Loop %d Adding downstream belt from next_start_outputs %s",loopcounter,belt_string(belt)))
        --      table.insert(downstream_belts_to_check, belt)
        --    end
        --  end
        --end
        
      end
    end
  end
  
  -- After all that, we have a list of belts we "virtually deconstructed".
  -- Add this to the global queue as an entry that gets checked.
  -- The idea is that we only deconstruct belts before the timeout if they are empty and have no inputs.
  -- If there are loops or items stuck behind underground belts, those will wait for the timeout.
  -- Every time we successfully deconstruct an empty belt, extend the timeout a bit.
  -- Is there any sorting we can do to make it easier to find the next one that will be empty?
  table.insert(storage.drill_queue, {tick=game.tick+BELT_CHECK_TIME, timeout=game.tick+BELT_TIMEOUT, belt_list=to_deconstruct_list})
  
end
  

local function deconstruct_target(target, drill, pipe_plan)
  if target and target.valid and target.minable and target.prototype.selectable_in_game and not storage.blacklist[target.name] then
    if target.type == "logistic-container" or target.type == "container" or target.type == "linked-container" then
      local targeting = find_targeting(target, {'mining-drill', 'inserter', 'assembling-machine', 'furnace', 'loader', 'loader-1x1'})

      if targeting ~= nil then
        local chest_is_idle = true
        for _, e in pairs(targeting) do
          if not e.to_be_deconstructed(e.force) and e ~= drill then
            chest_is_idle = false
            break
          end
        end

        if chest_is_idle then
          -- we are the only one targeting
          local ent_dat = describe(target)
          if target.to_be_deconstructed() then
            target.cancel_deconstruction(target.force)
          end
          if target.valid and target.order_deconstruction(target.force) then
            deconstruct_tiles(target, pipe_plan)
            if target and target.valid then
              debug_message_with_position(target, "помечено для сноса")
            else
              debug_message_with_position(ent_dat, "снесено немедленно")
            end
          else
            msg_all({"autodeconstruct-err-specific", util.positiontostr(ent_dat.position) .. " — не удалось пометить цель для сноса: " .. ent_dat.name})
          end
        end
      end
    end
  end
end


local function order_deconstruction(drill)
  -- The initial depletion check and the removal can be minutes apart. A new
  -- resource/filter can change the active target in the meantime.
  local target = drill.mining_target
  if drill.status ~= defines.entity_status.no_minable_resources or (target and target.valid and target.amount > 0) then
    return
  end
  if drill.to_be_deconstructed(drill.force) then
    debug_message_with_position(drill, "уже помечено для сноса, пропуск")
    return
  end
  
  local surface_name = drill.surface.name
  for _,pfx in pairs(blacklist_surface_prefixes) do
    if string.match(surface_name, pfx) then
      debug_message_with_position(drill, "поверхность в исключениях: "..surface_name..", пропуск")
      return
    end
  end
  
  
  local has_fluid = drill.fluids_count > 0
  if has_fluid and not settings.global['autodeconstruct-remove-fluid-drills'].value then
    debug_message_with_position(drill, "есть жидкостное хранилище, снос таких буров выключен, пропуск")
    return
  end


  if not settings.global['autodeconstruct-remove-wired'].value then
    if drill.get_circuit_network(defines.wire_connector_id.circuit_red) or drill.get_circuit_network(defines.wire_connector_id.circuit_green) then
      debug_message_with_position(drill, "подключено к логической сети, снос таких объектов выключен, пропуск")
      return
    end
  end

  if not drill.minable then
    debug_message_with_position(drill, "нельзя разобрать, пропуск")
    return
  end

  if not drill.prototype.selectable_in_game then
    debug_message_with_position(drill, "нельзя выбрать в игре, пропуск")
    return
  end

  if drill.has_flag("not-deconstructable") then
    debug_message_with_position(drill, "снос запрещён, пропуск")
    return
  end

  if settings.global['autodeconstruct-preserve-inserter-chains'].value and drill.burner and has_extractor(drill) then
    debug_message_with_position(drill, "входит в цепочку манипуляторов, пропуск")
    return
  end

  local ent_dat = describe(drill)
  local pipe_plan
  if has_fluid and settings.global['autodeconstruct-build-pipes'].value then
    local connections = pipeutil.find_pipes_to_build(drill)
    if #connections >= 2 then
      local pipe = pipeutil.choose_pipe(drill, connections)
      if not pipe then return end
      pipe_plan = pipeutil.build_pipes(drill, pipe, connections)
      if not pipe_plan then
        debug_message_with_position(ent_dat, "не удалось соединить все точки планом труб, бур оставлен")
        return
      end
      if not drill.valid or drill.to_be_deconstructed(drill.force) then return end
      local mining_target = drill.mining_target
      if drill.status ~= defines.entity_status.no_minable_resources or (mining_target and mining_target.valid and mining_target.amount > 0) then
        pipeutil.discard_plan(pipe_plan)
        return
      end
    end
  end

  -- Marking the drill can remove its drop target or the drill itself. Only read these now;
  -- do not issue auxiliary orders until the drill order has been accepted.
  local remove_target = settings.global['autodeconstruct-remove-target'].value
  local remove_belts = settings.global['autodeconstruct-remove-belts'].value
  local drop = (remove_target or remove_belts) and find_target(drill)
  local beacons = settings.global['autodeconstruct-remove-beacons'].value and drill.get_beacons()
  local force = drill.force
  if not drill.order_deconstruction(force) or (drill.valid and not drill.to_be_deconstructed(force)) then
    if pipe_plan then pipeutil.discard_plan(pipe_plan) end
    msg_all({"autodeconstruct-err-specific", util.positiontostr(ent_dat.position) .. " " .. ent_dat.name .. " — не удалось пометить для сноса" })
    return
  end

  if pipe_plan and not pipeutil.plan_is_connected(pipe_plan) then
    -- A synchronous listener can disturb even an accepted plan during marking.
    if drill.valid then
      cancelling_pipe_order = drill
      drill.cancel_deconstruction(force)
      cancelling_pipe_order = nil
      if drill.valid and not drill.to_be_deconstructed(force) then pipeutil.discard_plan(pipe_plan) end
    end
    debug_message_with_position(ent_dat, "план труб нарушен при заказе на снос, дополнительные заказы не выданы")
    return
  end

  if remove_target then deconstruct_target(drop, drill.valid and drill or nil, pipe_plan) end
  deconstruct_beacons(beacons, drill.valid and drill or nil, pipe_plan)
  if remove_belts then deconstruct_belts(drop, drill.valid and drill or nil) end

  if not drill.valid then
    debug_message_with_position(ent_dat, "бур снесён немедленно")
    return
  end
  if not pipe_plan then deconstruct_tiles(drill) end
  if not drill.valid then return end
  debug_message_with_position(drill, "помечено для сноса")
  if drill.burner then
    for _,e in pairs(find_targeting(drill, {'inserter'})) do
      if e.valid and e.order_deconstruction(e.force) then deconstruct_tiles(e, pipe_plan) end
    end
  end
end


local function belt_eligible(belt, deconstruct_wired)
  -- No drill exemption here: the original drill must still be marked (or gone).
  return belt and belt.valid and not belt.to_be_deconstructed(belt.force)
    and check_is_belt_deconstructable(belt, nil, deconstruct_wired)
end

local function mark_belt(belt)
  if not belt.order_deconstruction(belt.force) then return false end
  if belt.valid then deconstruct_tiles(belt) end
  return true
end

-- At timeout, stock on the belt can be ignored, but a newly active or protected
-- input (including one outside the plan) and its downstream path must survive.
local function finish_belt_plan(belts, deconstruct_wired)
  local eligible, dependents, blocked = {}, {}, {}
  for _,belt in pairs(belts) do
    if belt_eligible(belt, deconstruct_wired) then eligible[belt.unit_number] = belt end
  end
  for id,belt in pairs(eligible) do
    for _,input in pairs(beltutil.get_belt_inputs(belt)) do
      if input.valid and not input.to_be_deconstructed(input.force) then
        local upstream = input.unit_number
        if eligible[upstream] then
          dependents[upstream] = dependents[upstream] or {}
          table.insert(dependents[upstream], id)
        elseif eligible[id] then
          table.insert(blocked, id)
          eligible[id] = nil
        end
      end
    end
  end
  local i = 1
  while blocked[i] do
    for _,id in pairs(dependents[blocked[i]] or {}) do
      if eligible[id] then
        eligible[id] = nil
        table.insert(blocked, id)
      end
    end
    i = i + 1
  end
  for _,belt in pairs(belts) do
    if belt.valid and eligible[belt.unit_number] and belt_eligible(belt, deconstruct_wired) then mark_belt(belt) end
  end
end

-- Queue contents:
-- Drill: {tick=decon_tick, timeout=timeout_tick, drill=drill, target=target, target_lp=lp, target_line=target_line}
function autodeconstruct.process_queue()
  local tick = game.tick
  local batch = storage.drill_check_batch
  if batch and batch.tick < tick then storage.drill_check_batch = nil end
  if storage.drill_queue and next(storage.drill_queue) then
    for i, entry in pairs(storage.drill_queue) do
      
      if entry.check_drill or entry.checks then
        -- Also prune an invalid head before the due tick; do not probe the entire future batch.
        local drill = entry.check_drill or entry.checks[entry.first]
        if not drill.valid then
          if storage.debug then msg_all({"autodeconstruct-debug", "Недействительный бур удалён из очереди проверки"}) end
        elseif tick < entry.tick then
          goto next_entry
        elseif drill.status == defines.entity_status.no_minable_resources then
          if storage.debug then msg_all({"autodeconstruct-debug", util.positiontostr(drill.position) .. " — подходящих ресурсов нет, снос"}) end
          queue_deconstruction(drill)
        elseif storage.debug then
          msg_all({"autodeconstruct-debug", util.positiontostr(drill.position) .. " — ресурсы ещё есть"})
        end
        if entry.checks and entry.first < entry.last then
          entry.checks[entry.first] = nil
          entry.first = entry.first + 1
        else
          table.remove(storage.drill_queue, i)
        end
        break
        
      elseif entry.drill then
        local deconstruct_drill = false
        
        if not entry.drill.valid then
          -- The owner no longer exists.
          table.remove(storage.drill_queue, i)
          break
        
        elseif tick >= entry.timeout then
          -- When timeout occurs, deconstruct everything
          deconstruct_drill = true

        elseif tick >= entry.tick then
          -- Check conditions to see if we can deconstruct early
          if entry.target then
            if entry.target.valid then
              local inv = entry.target.get_inventory(defines.inventory.chest)
              if not inv or inv.is_empty() then
                deconstruct_drill = true  -- chest is empty
              elseif entry.target_lp and entry.target_lp.valid and table_size(entry.target_lp.targeted_items_pickup)==0 then
                deconstruct_drill = true  -- no robots coming to pick up
              end
            else
              -- Target is not valid, deconstruct anyways
              deconstruct_drill = true
            end
          elseif entry.target_line then
            if entry.target_line.valid then
              if #entry.target_line == 0 then
                deconstruct_drill = true  -- belt transport line is empty
              end
            else
              deconstruct_drill = true
            end
          else
            deconstruct_drill = true -- no output chest or belt needs to be checked, deconstruct immediately
          end
        end
        
        if deconstruct_drill then
          order_deconstruction(entry.drill)
          table.remove(storage.drill_queue, i)
          break
        end
      
      elseif entry.belt_list then
        if not settings.global['autodeconstruct-remove-belts'].value then
          table.remove(storage.drill_queue, i)
          break
        elseif tick >= entry.tick then
          local deconstruct_wired = settings.global['autodeconstruct-remove-wired-belts'].value
          if tick >= entry.timeout then
            finish_belt_plan(entry.belt_list, deconstruct_wired)
            table.remove(storage.drill_queue, i)
            break
          end
          for k,belt in pairs(entry.belt_list) do
            if not belt or not belt.valid or belt.to_be_deconstructed(belt.force) then
              table.remove(entry.belt_list, k)
              break
            elseif #beltutil.get_belt_inputs(belt) == 0 and beltutil.is_belt_empty(belt) then
              if belt_eligible(belt, deconstruct_wired) and mark_belt(belt) then
                entry.timeout = math.max(entry.timeout, tick + BELT_INACTIVITY_TIME)
              end
              table.remove(entry.belt_list, k)
              break
            end
          end
          if #entry.belt_list == 0 then
            table.remove(storage.drill_queue, i)
            break
          end
        end
      
      else
        -- Corrupted queue entry
        table.remove(storage.drill_queue, i)
        break
      end
      ::next_entry::
    end
  end
end

require "util"
local math2d = require("math2d")
local vectorAdd = math2d.position.add
local vectorSub = math2d.position.subtract

pipeutil = {}

local function position_key(x, y)
  return x .. ':' .. y
end

local function build_arm(place, offset, origin)
  local x, y = offset.x or offset[1], offset.y or offset[2]
  local endpoint = position_key(origin.x + x, origin.y + y)
  place(origin.x + x, origin.y + y)
  -- Walk in X first, then Y; stop short if the drill center is off-grid.
  while math.abs(x) >= 0.75 do
    x = x + (x > 0 and -1 or 1)
    place(origin.x + x, origin.y + y)
  end
  while math.abs(y) >= 0.75 do
    y = y + (y > 0 and -1 or 1)
    place(origin.x + x, origin.y + y)
  end
  return endpoint
end

local steps = {{1,0}, {-1,0}, {0,1}, {0,-1}}

local function ghost_position(plan, key, ghost)
  if ghost and ghost.valid and ghost.type == "entity-ghost" and ghost.ghost_name == plan.name and ghost.force == plan.force then
    local pos = ghost.position
    if position_key(pos.x, pos.y) == key then return pos end
  end
end

-- All endpoints must join the same component, not several separate pairs.
local function count_connected_endpoints(plan)
  local first = plan.endpoints[1]
  local origin = ghost_position(plan, first, plan.nodes[first])
  if not origin then return 0 end
  local seen, queue, i = {[first] = true}, {origin}, 1
  while queue[i] do
    local pos = queue[i]
    for _,step in ipairs(steps) do
      local key = position_key(pos.x + step[1], pos.y + step[2])
      if not seen[key] then
        local neighbor = ghost_position(plan, key, plan.nodes[key])
        if neighbor then
          seen[key] = true
          queue[#queue+1] = neighbor
        end
      end
    end
    i = i + 1
  end
  local connected = 0
  for _,key in ipairs(plan.endpoints) do
    if seen[key] then connected = connected + 1 end
  end
  return connected
end

function pipeutil.plan_is_connected(plan)
  return count_connected_endpoints(plan) == #plan.endpoints
end

function pipeutil.discard_plan(plan)
  for _,ghost in ipairs(plan.created) do
    if ghost.valid then ghost.destroy() end
  end
end

function pipeutil.plan_uses_area(plan, box)
  for _,key in ipairs(plan.order) do
    local p = ghost_position(plan, key, plan.nodes[key])
    if p and p.x + 0.5 > box.left_top.x and p.x - 0.5 < box.right_bottom.x
      and p.y + 0.5 > box.left_top.y and p.y - 0.5 < box.right_bottom.y then return true end
  end
  return false
end

-- Round selection box to nearest integer coordinates
local function snap_box_to_grid(box)
  box.left_top.x = math.floor(box.left_top.x*2+0.5)/2
  box.left_top.y = math.floor(box.left_top.y*2+0.5)/2
  box.right_bottom.x = math.floor(box.right_bottom.x*2+0.5)/2
  box.right_bottom.y = math.floor(box.right_bottom.y*2+0.5)/2
  return box
end


function pipeutil.build_pipes(drill, pipeType, pipesToBuild)
  if #pipesToBuild < 2 then return end

  local origin, surface, force = drill.position, drill.surface, drill.force
  local context = {name=drill.name, position=origin, surface={name=surface.name}}
  local box = snap_box_to_grid(drill.selection_box)
  local plan = {name=pipeType.name, force=force, nodes={}, order={}, endpoints={}, created={}}
  local function place(x, y)
    local key = position_key(x, y)
    if plan.nodes[key] ~= nil then return end
    local position = {x=x, y=y}
    -- Do not overwrite another plan; compatible ghosts can be used but are not ours to destroy.
    local existing = surface.find_entities_filtered{position=position, type="entity-ghost"}
    local ghost
    if #existing == 0 then
      ghost = surface.create_entity{
        name="entity-ghost", position=position, force=force,
        inner_name=pipeType.name, quality=pipeType.quality, raise_built=true,
      }
      if ghost and ghost.valid then plan.created[#plan.created+1] = ghost end
    elseif #existing == 1 then
      ghost = existing[1]
    end
    if ghost_position(plan, key, ghost) then
      plan.nodes[key] = ghost
      plan.order[#plan.order+1] = key
    else
      plan.nodes[key] = false
    end
  end

  for i,target in ipairs(pipesToBuild) do
    plan.endpoints[i] = build_arm(place, target.offset, origin)
  end

  -- Preserve the diagonal join for the two central ghosts of even-sized drills.
  if (box.right_bottom.x - box.left_top.x) % 2 == 0 and
     (box.right_bottom.y - box.left_top.y) % 2 == 0 then
    local center = {}
    for _,key in ipairs(plan.order) do
      local p = ghost_position(plan, key, plan.nodes[key])
      if p and (p.x-origin.x)^2 + (p.y-origin.y)^2 <= 1.1^2 then center[#center+1] = p end
    end
    if #center == 2 and center[1].x ~= center[2].x and center[1].y ~= center[2].y then
      place(center[1].x, center[2].y)
    end
  end

  -- Recheck after all synchronous build handlers. This is a connected blueprint, not built pipes.
  local connected = count_connected_endpoints(plan)
  if storage.debug then
    local refused = 0
    for key,ghost in pairs(plan.nodes) do
      if not ghost_position(plan, key, ghost) then refused = refused + 1 end
    end
    debug_message_with_position(context, ("План труб: в общем контуре %d из %d, отклонено позиций: %d"):format(connected, #pipesToBuild, refused))
  end
  if connected == #plan.endpoints then return plan end
  pipeutil.discard_plan(plan)
end

-- Cache available pipe prototypes
-- Ignore hidden entities, ones with other than 4 normal pipe connections, and ones with dissimilar connection_categories
function pipeutil.cache_pipe_categories()
  storage.category_to_pipe_map = {} -- [category_name] = {list of pipe names}
  storage.pipe_to_category_map = {} -- [pipe_name] = {map of category names=true}
  for name,p in pairs(prototypes.get_entity_filtered{{filter="type",type="pipe"}}) do
    if not p.hidden and p.fluidbox_prototypes and #p.fluidbox_prototypes == 1 then
      local pconns = p.fluidbox_prototypes[1].pipe_connections
      if #pconns == 4 and pconns[1].connection_type == "normal" then
        local good = true
        local cat1 = pconns[1].connection_category
        for k=2,4 do
          if pconns[k].connection_type ~= "normal" or not table.compare(cat1, pconns[k].connection_category) then
            good = false
            break
          end
        end
        if good then
          storage.pipe_to_category_map[name] = util.list_to_map(cat1)
          for _,category in pairs(cat1) do
            storage.category_to_pipe_map[category] = storage.category_to_pipe_map[category] or {}
            table.insert(storage.category_to_pipe_map[category], name)
          end
        end
      end
    end
  end
  storage.default_pipes = {}
  for _,name in pairs(util.split(settings.global['autodeconstruct-pipe-name'].value,",")) do
    if storage.pipe_to_category_map[name] then
      table.insert(storage.default_pipes, name)
    else
      msg_all({"autodeconstruct-err-pipe-name", name})
    end
  end
end



function pipeutil.find_pipes_to_build(drill)
  -- With the new API, only one check is needed to get the coordinates of each fluidbox that is connected to any fluidbox (including ghosts and undergrounds!)
  local pipes_to_build = {}
  -- Factorio 2.1: LuaEntity::fluidbox removed; PipeConnection::target is the connected LuaEntity.
  for k, connection in pairs(drill.get_fluid_box_pipe_connections(1) or {}) do
    if connection.connection_type == "normal" and connection.target then
      -- Determine the connection categories of the other pipe connection
      -- Find which pipe_connection prototype in the connected entity is connected to this one.
      local target_fluidbox_prototypes = connection.target.get_fluid_box_prototype(connection.target_fluidbox_index) or {}
      local merged_connection_definition_list = {}
      if target_fluidbox_prototypes.object_name then
        merged_connection_definition_list = target_fluidbox_prototypes.pipe_connections
      else
        for n=1,#target_fluidbox_prototypes do
          local conns = target_fluidbox_prototypes[n].pipe_connections
          for m=1,#conns do
            table.insert(merged_connection_definition_list, conns[m])
          end
        end
      end
      local target_connection_definition = merged_connection_definition_list[connection.target_pipe_connection_index]
      local target_pipe_categories = target_connection_definition and target_connection_definition.connection_category or {"default"}
      --log(string.format("Connection between %s and %s has category %s", drill.name, connection.target.owner.name, serpent.line(target_pipe_categories)))
      table.insert(pipes_to_build, {offset=vectorSub(connection.position, drill.position), categories=target_pipe_categories})
    end
  end
  
  return pipes_to_build
end

local function list_intersection(inputs)
  local c = {}
  for _,v in pairs(inputs[1]) do
    -- see if this value is in all the other tables
    local exclude = false
    for k=2,#inputs do
      local found = false
      for _,v2 in pairs(inputs[k]) do
        if v2 == v then
          found = true
          break
        end
      end
      if not found then
        exclude = true
        break
      end
    end
    if not exclude then
      table.insert(c, v)
    end
  end
  return c
end

function pipeutil.choose_pipe(drill, pipes_to_build)

  --log(serpent.line(pipes_to_build))

  if (not drill) or (not drill.valid) or (not pipes_to_build) or (not next(pipes_to_build)) then
    return nil
  end

  -- STEP 1: Find which pipe categories can be used by each connector
  local target_cat_sets = {}
  for k=1,#pipes_to_build do
    target_cat_sets[k] = pipes_to_build[k].categories
  end
  --log(serpent.line(target_cat_sets))
  
  -- Find all the pipes that have at least one category from each set in cats
  local valid_pipes = {}
  -- For each pipe prototype
  for this_name,this_cat_map in pairs(storage.pipe_to_category_map) do
    local found_match_for_all_targets = true
    -- Check its category map against each set
    for _,target_cat_set in pairs(target_cat_sets) do
      -- Check against each category in this set
      local found_match_for_this_target = false
      for _,target_cat in pairs(target_cat_set) do
        if this_cat_map[target_cat] then
          found_match_for_this_target = true
          break
        end
      end
      if not found_match_for_this_target then
        found_match_for_all_targets = false
        break
      end
    end
    if found_match_for_all_targets then
      valid_pipes[this_name] = true
    end
  end
  --log(serpent.line(valid_pipes))

  -- Make sure the resulting list of pipes includes something real
  if not next(valid_pipes) then
    debug_message_with_position(drill, "Не найден подходящий тип трубы для постройки")
    return nil
  end
  
  -- STEP 2: Check surface build conditions
  local surface = drill.surface
  local tile = surface.get_tile(vectorAdd(drill.position, pipes_to_build[1].offset))
  for pipe_name,_ in pairs(valid_pipes) do
    local pipe_layers = prototypes.entity[pipe_name].collision_mask.layers
    for layer,_ in pairs(pipe_layers) do
      if tile.collides_with(layer) then
        --game.print("can't build "..pipe_name.." on "..tile.name)
        valid_pipes[pipe_name] = nil
        break
      end
    end
  end

  -- Make sure the resulting list of pipes includes something real
  if not next(valid_pipes) then
    debug_message_with_position(drill, "Не найден подходящий тип трубы для постройки")
    return nil
  end
  
  -- STEP 3: Pick the first applicable default pipe
  local chosen_default = nil
  for _,name in pairs(storage.default_pipes) do
    if valid_pipes[name] then
      chosen_default = name
      break
    end
  end
  -- If priority pipes aren't available, use any valid pipe as the default
  if not chosen_default then
    chosen_default = next(valid_pipes)
  end
  
  local default_pipe = {name=chosen_default, quality="normal", count=0}
  local available_pipe = {quality="normal", count=0}
  
  local pipes_needed = #pipes_to_build
  
  -- Find the networks that cover the whole drill
  local box = snap_box_to_grid(drill.selection_box)
  local area_left_top = vectorAdd(box.left_top, {0.5,0.5})
  local area_right_bottom = vectorSub(box.right_bottom, {0.5,0.5})
  local networks = list_intersection{ drill.surface.find_logistic_networks_by_construction_area(area_left_top, drill.force), 
                                      drill.surface.find_logistic_networks_by_construction_area(area_right_bottom, drill.force)}
  --debug_message_with_position(drill, "Area {"..util.positiontostr(area_left_top)..","..util.positiontostr(area_right_bottom).." is covered by "..tostring(#networks).." construction networks")
  -- Now see what pipes are available in each network
  -- Only stationary networks of this force, so there should only be one
  -- Choose whichever pipe has the most available and at least the right amount
  for _,network in pairs(networks) do
    if #network.cells > 1 or network.cells[1].mobile == false then
      local contents = network.get_contents()
      for _,item in pairs(contents) do
        if valid_pipes[item.name] and item.count > available_pipe.count and item.count >= pipes_needed then
          available_pipe = table.deepcopy(item)
        end
        if item.name == default_pipe.name and item.quality == default_pipe.quality and item.count >= pipes_needed then
          default_pipe.count = item.count
        end
      end
    end
  end
  
  if default_pipe.name and default_pipe.count > 0 then
    if storage.debug then debug_message_with_position(drill, "Выбрана доступная труба по умолчанию "..serpent.line(default_pipe).." из списка "..serpent.line(valid_pipes).." для соединения соседей") end
    return default_pipe
  elseif available_pipe.name then
    if storage.debug then debug_message_with_position(drill, "Выбрана доступная труба "..serpent.line(available_pipe).." из списка "..serpent.line(valid_pipes).." для соединения соседей") end
    return available_pipe
  elseif default_pipe.name then
    if storage.debug then debug_message_with_position(drill, "Выбран призрак трубы по умолчанию "..serpent.line(default_pipe).." из списка "..serpent.line(valid_pipes).." для соединения соседей") end
    return default_pipe
  else
    debug_message_with_position(drill, "Не найден подходящий тип трубы для замены истощённого жидкостного бура.")
    return nil
  end
end

return pipeutil

-- Drop pods. Loading: the "Load" button of a squad in the army window writes up to
-- shared.pod.capacity droids of the squad (rank prototype, quality, health share, kills, land mines)
-- into the tags of an empty drop pod in the player's cursor or inventory; the droids leave the map.
-- The squad must be within shared.pod.load_range tiles of the player; garrisons cannot be loaded.
--
-- Landing: a placed pod with a squad cannot be mined; after shared.pod.open_ticks it opens, the
-- droids appear around it as one squad that holds the landing site (until released or sent with
-- the tool), and the empty pod can be mined back. A pod destroyed before it opens loses its squad.
--
-- storage.pods[unit_number] = {entity, droids = {...}, open_tick}
-- storage.pod_prebuild[player_index] = {tags, tick}: tags of the pod in the cursor when the player
--   starts building it (fallback if the consumed item of the built event carries no tags)
local shared = require("lib.shared")
local state = require("script.state")
local Squad = require("script.squad")
local droids = require("script.droids")
local compat = require("script.compat")
local ranks = require("script.ranks")
local util = require("script.util")
local custody = require("script.custody")

local P = shared.pod
local pods = {}

local function is_empty_pod(stack)
  return stack and stack.valid and stack.valid_for_read and stack.name == P.item
    and stack.count == 1 and stack.get_tag(P.tag) == nil
end

local function empty_pod_of(player)
  if is_empty_pod(player.cursor_stack) then return player.cursor_stack end
  local inventory = player.get_main_inventory()
  if not inventory then return nil end
  for i = 1, #inventory do
    if is_empty_pod(inventory[i]) then return inventory[i] end
  end
  return nil
end

--- LocalisedString of many parts (at most 20 parameters per level).
local function join(parts)
  if #parts <= 19 then
    local out = {""}
    for i = 1, #parts do out[i + 1] = parts[i] end
    return out
  end
  local out, chunk = {""}, {}
  for i = 1, #parts do
    chunk[#chunk + 1] = parts[i]
    if #chunk == 19 then
      out[#out + 1] = join(chunk)
      chunk = {}
    end
  end
  if #chunk > 0 then out[#out + 1] = join(chunk) end
  return join({table.unpack(out, 2)})
end

--- Item tooltip: the droid kinds in the pod, how many of each and how many veterans.
local function describe(list)
  local counts, veterans, order = {}, {}, {}
  for _, d in pairs(list) do
    local kind = droids.kind[d.name] or d.name
    if not counts[kind] then order[#order + 1] = kind end
    counts[kind] = (counts[kind] or 0) + 1
    if (droids.rank[d.name] or 0) > 0 then veterans[kind] = (veterans[kind] or 0) + 1 end
  end
  local lines = {}
  for _, kind in pairs(order) do
    local icon = prototypes.item[kind] and ("[item=" .. kind .. "]") or ""
    lines[#lines + 1] = {"robotarmy-pod.line", icon, {"entity-name." .. kind}, counts[kind], veterans[kind] or 0}
  end
  return {"robotarmy-pod.description", #list, join(lines)}
end

--- Loads up to P.capacity droids of `squad` (veterans first) into `stack`, an empty drop pod.
--- Returns the number of droids loaded.
function pods.load(squad, stack, player)
  if not is_empty_pod(stack) or squad.deleted or squad.loading or Squad.is_guard(squad) then return 0 end
  local actor = player and custody.actor(player)
  local members = {}
  for number, member in pairs(squad.members) do
    if Squad.owns(squad, member) and not custody.busy(number) and storage.unit_squad[number] == squad.id then
      members[#members + 1] = member
    end
  end
  table.sort(members, function(a, b)
    local ra, rb = droids.rank[a.name] or 0, droids.rank[b.name] or 0
    if ra ~= rb then return ra > rb end
    return a.unit_number < b.unit_number
  end)
  local count = math.min(#members, P.capacity)
  if count == 0 then return 0 end
  -- Isolate the actual pod (including its quality and unrelated tags) until
  -- the destruction callbacks have settled. A callback can change later
  -- candidates, the squad, or even the slot which used to contain the pod.
  local holder = game.create_inventory(1)
  local pod = holder[1]
  if not pod.swap_stack(stack) then holder.destroy(); return 0 end
  local list = {}
  local surface, position = squad.surface, util.copy_position(squad.pos)
  local origin = {surface_index = squad.surface_index, force_index = squad.force_index, position = position,
    squad_id = squad.id, player_index = player and player.index}
  squad.loading = true
  for i = 1, count do
    if squad.deleted or not surface.valid or squad.surface ~= surface or squad.force_index ~= origin.force_index
        or Squad.is_guard(squad) or (actor and not custody.current(actor)) then break end
    local member = members[i]
    if Squad.owns(squad, member) and storage.unit_squad[member.unit_number] == squad.id then
      local number = member.unit_number
      local row = {
        name = member.name, quality = member.quality.name,
        health = math.min(1, member.health / member.max_health),
        kills = storage.kills[number], mines = storage.mines[number],
        cooldown = storage.mine_tick[number] and math.max(0, storage.mine_tick[number] - game.tick),
      }
      if custody.destroy(member) then
        list[#list + 1] = row
        local owner = storage.squads[storage.unit_squad[number]]
        if owner then Squad.remove(owner, number, true) end
        custody.forget(number)
      end
    end
  end
  squad.loading = nil
  if #list > 0 then
    pod.set_tag(P.tag, list)
    pod.custom_description = describe(list)
  end
  if (not actor or custody.current(actor)) and stack.valid and not stack.valid_for_read and stack.swap_stack(pod) then
    holder.destroy()
  else
    custody.spill_pod(surface, origin, holder)
  end
  return #list
end

--- The "Load" button: checks and messages for the player.
function pods.player_load(player, squad)
  local function say(text) player.create_local_flying_text({text = text, create_at_cursor = true}) end
  if squad.deleted or squad.force ~= player.force then return end
  if Squad.is_guard(squad) then
    say({"robotarmy-gui.pod-garrison"})
    return
  end
  local character = player.character
  local surface_index = character and character.surface_index or player.surface_index
  local position = character and character.position or player.position
  if squad.surface_index ~= surface_index or util.distance2(Squad.position(squad), position) > P.load_range ^ 2 then
    say({"robotarmy-gui.pod-too-far", P.load_range})
    return
  end
  local stack = empty_pod_of(player)
  if not stack then
    say({"robotarmy-gui.pod-none"})
    return
  end
  local left = squad.size
  local count = pods.load(squad, stack, player)
  say({"robotarmy-gui.pod-loaded", count, math.max(0, left - count)})
end

--- A pod is on the ground; `tags` are the tags of the item it was placed from.
function pods.placed(entity, tags)
  if storage.pods[entity.unit_number] then return end
  local list = tags and tags[P.tag]
  if type(list) ~= "table" or #list == 0 then return end -- an empty pod is only a container
  entity.minable_flag = false
  script.register_on_object_destroyed(entity)
  storage.pods[entity.unit_number] = {entity = entity, droids = list, open_tick = game.tick + P.open_ticks}
end

--- on_pre_build: remember the tags of a pod about to be placed from the cursor.
function pods.on_pre_build(event)
  local player = game.get_player(event.player_index)
  local stack = player and player.cursor_stack
  storage.pod_prebuild[event.player_index] = nil
  if stack and stack.valid_for_read and stack.name == P.item and stack.get_tag(P.tag) then
    storage.pod_prebuild[event.player_index] = {tags = stack.tags, tick = event.tick,
      position = event.position, surface_index = player.surface_index}
  end
end

function pods.on_built(event)
  local entity = event.entity or event.destination
  if event.source then
    -- Cloning the shell is not another paid payload. A clone of a locked
    -- pod must not be left permanently unminable.
    if storage.pods[event.source.unit_number] then entity.minable_flag = true end
    return
  end
  local tags
  local consumed = event.consumed_items
  if consumed and consumed.valid then
    for i = 1, #consumed do
      local stack = consumed[i]
      if stack.valid_for_read and stack.name == P.item then
        tags = stack.tags
        break
      end
    end
  end
  local stack = event.stack
  if not tags and stack and stack.valid_for_read and stack.name == P.item then
    tags = stack.tags
  end
  local index = event.player_index
  local pre = index and storage.pod_prebuild[index]
  if index then storage.pod_prebuild[index] = nil end
  if not tags and pre and pre.tick == event.tick and pre.surface_index == entity.surface_index
    and util.distance2(pre.position, entity.position) <= 1 then tags = pre.tags end
  pods.placed(entity, tags)
end

local function droid_name(name)
  if droids.is_droid[name] then return name end
  local kind = type(name) == "string" and name:gsub("%-rank%-%d+$", "")
  return kind and droids.is_droid[kind] and kind or nil -- the rank prototype is gone: its kind
end

local function open(record)
  local pod = record.entity
  local event_id = compat.unit_control and compat.spawn_event()
  if compat.unit_control and (not event_id or not pod.valid) then return end
  local surface, force = pod.surface, pod.force
  local fd = state.force_data(force)
  local squad = record.squad_id and storage.squads[record.squad_id]
  if squad and (squad.deleted or squad.force_index ~= force.index or squad.surface_index ~= surface.index) then
    squad = nil
  end
  local landed = record.landed or 0
  local i, attempts = 1, 0
  while pod.valid and pod.surface == surface and pod.force == force and i <= #record.droids and attempts < P.capacity do
    attempts = attempts + 1
    local row = record.droids[i]
    local d = type(row) == "table" and row or {}
    local name = droid_name(d.name)
    local quality = type(d.quality) == "string" and prototypes.quality[d.quality] and d.quality or "normal"
    local position = name and surface.find_non_colliding_position(name, pod.position, 15, 0.5)
    local droid = position and surface.create_entity({name = name, position = position, force = force, quality = quality})
    if droid then
      -- Consume only successful rows, before any integration can raise another event.
      table.remove(record.droids, i)
      droid.health = math.max(1, droid.max_health * math.min(1, tonumber(d.health) or 1))
      local unit_number = droid.unit_number
      storage.kills[unit_number] = math.max(0, math.floor(tonumber(d.kills) or 0))
      if droids.role[name] == "miner" and d.mines then
        storage.mines[unit_number] = math.min(shared.miner_mines, math.max(0, math.floor(tonumber(d.mines) or 0)))
        if d.cooldown then storage.mine_tick[unit_number] = game.tick + math.max(0, tonumber(d.cooldown) or 0) end
      end
      state.track_unit(droid)
      if compat.unit_control then
        compat.unit_spawned(event_id, droid, pod)
      else
        if not squad or squad.deleted then
          squad = Squad.create(fd, droid)
          squad.hold = true
          squad.hold_pos = util.copy_position(pod.position)
          record.squad_id = squad.id
        end
        Squad.add(squad, droid)
      end
      landed = landed + 1
      record.landed = landed
      if droid.valid then
        ranks.mark(droid)
        script.raise_script_built({entity = droid})
      end
    else
      i = i + 1 -- keep this row for a later retry
    end
  end
  if pod.valid and squad and not squad.deleted then
    squad.order.dirty = true
  end
  if pod.valid and #record.droids == 0 then
    pod.minable_flag = true
    if squad and not squad.deleted then
      util.squad_message(force, {"robotarmy-message.pod-landed", squad.id, landed, util.gps(pod.position, surface)})
    end
  end
end

--- Pods that are due open; destroyed ones lose their squad.
function pods.on_nth_tick(tick)
  for unit_number, record in pairs(storage.pods) do
    if not record.entity.valid then
      storage.pods[unit_number] = nil
    elseif tick >= record.open_tick then
      local before = #record.droids
      open(record)
      if storage.pods[unit_number] == record then
        if #record.droids == 0 or not record.entity.valid then
          storage.pods[unit_number] = nil
        else
          -- A completely blocked site or a missing provider must not run
          -- thirty-two collision searches twice a second forever.
          record.retries = #record.droids < before and 0 or math.min(4, (record.retries or 0) + 1)
          record.open_tick = tick + 30 * 2 ^ record.retries
        end
      end
    end
  end
end

--- Places a pod from an item stack (remote interface: scenarios and tests).
function pods.place_from_stack(stack, surface, position, force)
  if not (stack and stack.valid and stack.valid_for_read and stack.name == P.item and stack.count == 1) then return nil end
  local entity = surface.create_entity({name = P.entity, position = position, force = force, quality = stack.quality})
  if not entity then return nil end
  pods.placed(entity, stack.tags)
  stack.clear()
  return entity
end

return pods

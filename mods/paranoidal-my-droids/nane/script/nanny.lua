-- НЯН-Я herself: one per engineer. She is a unit of her player's force that hovers over buildings (only water stops
-- her), keeps a few tiles from him, catches up when left far behind, waits outside other surfaces (factories) and,
-- knocked out, becomes a switched-off husk that wakes up when repaired. Errands, abilities and her memory live in their own files.
local shared = require("nane.shared")
local state = require("nane.script.state")
local speech = require("nane.script.speech")
local chatter = require("nane.script.chatter")
local errands = require("nane.script.errands")
local abilities = require("nane.script.abilities")
local memory = require("nane.script.memory")
local motion = require("nane.script.motion")
local sandbox = require("nane.script.sandbox")

local nanny = {}

local minute = 3600
local catch_up_distance = 64        -- tiles: farther than that she takes the vents
local surface_wait = 2 * minute     -- on another surface that long, she follows (factories never)
local boot_ticks = 150              -- a new one boots up this long after she is placed
local alert_interval = 600

nanny.get = function(player_index)
  return state.s.players[player_index]
end

local new_data = function(player)
  return
  {
    player_index = player.index,
    status = "offline",
    journal = {},
    said = {},
    trail = {objects = {}},
    next_chatter = game.tick + 5 * minute,
    next_errand = game.tick + 3 * minute,
    created = game.tick
  }
end

nanny.data_for = function(player)
  local data = state.s.players[player.index]
  if not data then
    data = new_data(player)
    state.s.players[player.index] = data
  end
  return data
end

-- Any switched-off husk on record, by entity.
local husk_record = function(entity)
  local number = entity and entity.valid and entity.unit_number
  return number and state.s.husks[number]
end

function nanny.known(player_index)
  local data = nanny.get(player_index)
  return data and (data.met or data.discovered) or false
end

-- Seeing a reachable found husk is personal; spawning it or charting its chunk is not a discovery.
function nanny.on_selected_entity_changed(event)
  if nanny.known(event.player_index) then return end
  local player = game.get_player(event.player_index)
  if not (player and sandbox.character(player) and player.controller_type == defines.controllers.character) then return end
  local husk = player.selected
  local record = husk_record(husk)
  if record and record.kind == "found" and husk.force == player.force and not sandbox.entity(husk)
      and husk.surface == player.physical_surface and player.can_reach_entity(husk) then
    nanny.data_for(player).discovered = true
  end
end

-- quality: carried over from her (and back to her when she wakes up), as from the item she was placed from.
nanny.spawn_husk = function(surface, position, force, kind, owner, health_ratio, quality)
  if sandbox.surface(surface) or sandbox.force(force) then return nil end
  local spot = surface.find_non_colliding_position(shared.husk, position, 12, 0.5) or position
  local husk = surface.create_entity{name = shared.husk, position = spot, force = force, quality = quality,
    create_build_effect_smoke = false}
  if not husk then return nil end
  husk.health = math.max(1, husk.max_health * (health_ratio or 0))
  husk.destructible = false
  state.s.husks[husk.unit_number] = {entity = husk, kind = kind, owner = owner, boot_tick = kind == "new" and game.tick + boot_ticks or nil}
  return husk
end

local forget_husk = function(husk)
  local number = husk and husk.valid and husk.unit_number
  if number then state.s.husks[number] = nil end
end

-- A public husk can only be claimed in person by its present team. A repairer index is not ownership.
local function can_claim(player, husk)
  local data = player and nanny.get(player.index)
  local record = husk_record(husk)
  return player and player.connected and record and (record.repairer == player.index or player.selected == husk)
    and player.force == husk.force and player.controller_type == defines.controllers.character
    and sandbox.character(player) and sandbox.allowed(player, data) and player.physical_surface == husk.surface
    and player.can_reach_entity(husk) and not (data and (data.status == "active" or data.boot_quality or data.husk and data.husk.valid))
end

-- She wakes up next to the husk (which goes) for that player.
nanny.activate = function(player, husk, kind)
  if sandbox.entity(husk) or not sandbox.allowed(player, nanny.get(player.index))
      or kind == "first" and not can_claim(player, husk) then return false end
  local data = nanny.data_for(player)
  if data.unit and data.unit.valid or kind ~= "first" and data.husk ~= husk then return false end
  local surface, position = husk.surface, husk.position
  local health_ratio = husk.health / husk.max_health
  local spot = surface.find_non_colliding_position(shared.unit, position, 10, 0.5) or position
  local unit = surface.create_entity{name = shared.unit, position = spot, force = player.force, quality = husk.quality,
    create_build_effect_smoke = false}
  if not unit then return false end
  if kind == "revived" then
    unit.health = unit.max_health * math.max(0.5, health_ratio)
  end
  player.remove_alert{type = defines.alert_type.custom, icon = {type = "item", name = shared.item}}
  forget_husk(husk)
  husk.destroy()
  if data.husk and data.husk.valid and data.husk ~= husk then
    forget_husk(data.husk)
    data.husk.destroy()
  end
  data.husk, data.boot_quality = nil, nil
  data.unit = unit
  data.quality = unit.quality.name
  data.status = "active"
  errands.cancel(data)
  memory.unlock_first(player.force)
  speech.sound(data, shared.sounds.boot)
  local line = kind == "revived" and "boot-revived" or (data.met and "boot-new" or "boot-first")
  speech.say(data, {"nan-e." .. line}, {mood = kind == "revived" and "happy" or "sleepy", ticks = 480, silent = true})
  local axiom = state.s.axiom6.state
  if kind == "first" and not data.axiom6_told and (axiom == "placed" or axiom == "stocking") then
    data.axiom6_pending = true
  end
  if not data.met then
    data.met = true
    data.first_tip = game.tick + 600
    if nanny.on_first_meeting then
      nanny.on_first_meeting(player)
    end
  end
  return true
end

-- She is down: a husk where she fell, repaired she comes back with all her memory.
nanny.on_unit_died = function(event)
  local unit = event.entity
  for _, data in pairs(state.s.players) do
    if data.unit == unit then
      local player = game.get_player(data.player_index)
      speech.clear(data)
      abilities.clear(data)
      data.unit = nil
      data.status = "offline"
      errands.cancel(data)
      if sandbox.surface(unit.surface) then data.lab_body = true end
      if player and not data.lab_body then
        data.husk = nanny.spawn_husk(unit.surface, unit.position, unit.force, "knocked", data.player_index, 0, unit.quality)
        if data.husk and sandbox.allowed(player, data) then
          speech.say(data, {"nan-e.offline"}, {mood = "sleepy"})
          player.play_sound{path = shared.sounds.shutdown, position = unit.position}
        end
        data.next_alert = 0
      end
      return
    end
  end
end

local remove_render = function(object)
  if object and object.valid then
    object.destroy()
  end
end

nanny.remove = function(player_index)
  state.s.gui[player_index] = nil
  for _, record in pairs(state.s.husks) do
    if record.repairer == player_index then record.repairer, record.told = nil, nil end
  end
  local data = state.s.players[player_index]
  if not data then return end
  speech.clear(data)
  abilities.clear(data)
  for _, object in pairs(data.trail.objects) do
    remove_render(object)
  end
  if data.unit and data.unit.valid then
    data.unit.destroy()
  end
  if data.husk and data.husk.valid then
    forget_husk(data.husk)
    data.husk.destroy()
  end
  state.s.players[player_index] = nil
end

local distance = function(a, b)
  local dx, dy = a.x - b.x, a.y - b.y
  return math.sqrt(dx * dx + dy * dy)
end
nanny.distance = distance

local function suspend(data)
  if data.sandbox_wait then return end
  data.sandbox_wait = true
  errands.cancel(data) -- A card already found stays pending for the real engineer.
  motion.stop(data)
  abilities.clear(data)
end

local function reconcile_force(player, data, changed)
  if sandbox.lab_body(data) then data.lab_body = true end
  if data.lab_body or sandbox.player(player) then suspend(data); return false end
  local unit = data.unit and data.unit.valid and data.unit
  local husk = data.husk and data.husk.valid and data.husk
  if sandbox.entity(unit) or sandbox.entity(husk) then
    -- Older saves can have a real-world body with a temporary force. Wait for the real character.
    local char = sandbox.character(player)
    if not (char and char.force == player.force) then suspend(data); return false end
  end
  if changed or data.sandbox_wait or (unit and unit.force ~= player.force) or (husk and husk.force ~= player.force) then
    data.sandbox_wait = nil
    errands.cancel(data)
    if unit then
      abilities.clear(data)
      if unit.force ~= player.force then unit.force = player.force end
      motion.stop(data)
    end
    if husk and husk.force ~= player.force then husk.force = player.force end
  end
  return true
end

nanny.teleport_near = function(data, char, gap)
  local unit = data.unit
  if sandbox.entity(unit) or sandbox.entity(char) then return false end
  local target = motion.offset(unit.position, char.position, gap or 3)
  local spot = char.surface.find_non_colliding_position(shared.unit, target, 8, 0.5)
  if not spot then return false end
  if unit.surface ~= char.surface then
    -- Units don't change surfaces by teleport: a new body with the same health takes over.
    local health = unit.health
    local new = char.surface.create_entity{name = shared.unit, position = spot, force = unit.force, quality = unit.quality,
      create_build_effect_smoke = false}
    if not new then return false end
    new.health = health
    speech.clear(data)
    abilities.clear(data)
    unit.destroy()
    data.unit = new
  elseif not unit.teleport(spot) then
    return false
  end
  motion.stop(data, 30)
  return true
end

local function is_factory(surface)
  if surface.name:find("factory-floor", 1, true) then return true end
  local api = remote.interfaces.factorissimo
  return api and api.is_factorissimo_surface and remote.call("factorissimo", "is_factorissimo_surface", surface.index)
end

-- Following, waiting and catching up; returns whether she is free (near him, on his surface) for anything else.
local follow = function(data, player, char)
  local unit = data.unit
  if unit.surface ~= char.surface then
    if not data.away_since then
      if data.task or data.moving then errands.abort(data) end
      data.away_since = game.tick
      chatter.occasion(data, player, "wait-surface", {"nan-e.wait-surface"}, "neutral", 10 * minute)
    elseif game.tick - data.away_since > surface_wait and not is_factory(char.surface) then
      if nanny.teleport_near(data, char) then
        data.away_since = nil
        chatter.occasion(data, player, "catch-up", {"nan-e.catch-up-" .. math.random(3)}, "happy", 5 * minute)
      end
    end
    return false
  end
  if data.away_since then
    data.away_since = nil
    chatter.occasion(data, player, "back-surface", {"nan-e.back-surface"}, "happy", 10 * minute)
  end
  local position, anchor = unit.position, char.position
  local d = distance(position, anchor)
  if d > catch_up_distance then
    if data.task then errands.abort(data) end
    local vehicle = player.physical_vehicle
    -- Not while he speeds along in a car or a train: she catches up when he stops.
    if vehicle and math.abs(vehicle.speed or 0) > 0.05 then return false end
    if nanny.teleport_near(data, char) then
      chatter.occasion(data, player, "catch-up", {"nan-e.catch-up-" .. math.random(3)}, "happy", 5 * minute)
    end
    return false
  end
  if data.task then
    return false
  end
  if data.pending_cards then
    if d > 4 then motion.track(data, anchor, 2); data.moving = true
    else errands.deliver_pending(data, player, char) end
    return false
  end
  local gap = player.mod_settings[shared.settings.distance].value
  if d > gap + 1.5 then
    motion.track(data, anchor, 1, gap, position)
    data.moving = true
    return d < gap + 6
  elseif data.moving then
    data.moving = nil
    motion.stop(data, 120)
  end
  return true
end

local function recover_husk(data, player, char)
  if not char then return end
  data.husk = nanny.spawn_husk(char.surface, char.position, player.force, "knocked", player.index, 0, data.quality)
  if data.husk then
    data.next_alert = 0
    speech.say(data, {"nan-e.crawled"}, {mood = "worried"})
  end
end

-- Every 30 ticks for every nanny.
nanny.update = function(event)
  local tick = event.tick
  for player_index, data in pairs(state.s.players) do
    local player = game.get_player(player_index)
    if not player then
      nanny.remove(player_index)
    elseif reconcile_force(player, data) and data.status == "active" then
      local unit = data.unit
      if not (unit and unit.valid) then
        -- Gone without dying (another mod, a cleared surface): she crawls back as a husk to her engineer.
        data.unit = nil
        data.status = "offline"
        errands.cancel(data)
        abilities.clear(data)
        speech.clear(data)
        recover_husk(data, player, sandbox.character(player))
      elseif player.connected then
        local char = sandbox.character(player)
        if char then
          local free = follow(data, player, char)
          if data.task then
            errands.update(data, player, char)
          elseif free then
            if not errands.maybe_start(data, player, char) and not data.moving then
              chatter.think(data, player)
            end
          end
          if data.unit and data.unit.valid then
            abilities.update(data, player, char, tick)
          end
          local axiom = state.s.axiom6.state
          if data.axiom6_pending and axiom ~= "stocking" then
            data.axiom6_pending = nil
            if axiom == "placed" then data.axiom6_tip = tick + 1200 end
          end
          if data.first_tip and tick >= data.first_tip then
            data.first_tip = nil
            speech.say(data, {"nan-e.first-tip"}, {mood = "happy"})
          elseif data.axiom6_tip and tick >= data.axiom6_tip then
            data.axiom6_tip = nil
            if axiom == "placed" then
              data.axiom6_told = true
              speech.say(data, {"nan-e.card-axiom6"}, {mood = "worried"})
            end
          end
        end
      end
    end
  end
end

-- Every 60 ticks: husks booting up, repaired or lost; alerts for switched-off ones.
nanny.poll_husks = function(event)
  local tick = event.tick
  for id, record in pairs(state.s.husks) do
    local husk = record.entity
    if not (husk and husk.valid) then
      state.s.husks[id] = nil
    elseif sandbox.entity(husk) then
      -- A simulated or legacy lab husk does not boot into anybody's real personal slot.
    elseif record.kind == "new" then
      if tick >= record.boot_tick then
        local player = record.owner and game.get_player(record.owner)
        if player then
          nanny.activate(player, husk, "new")
        end
      end
    elseif husk.health >= husk.max_health - 0.5 then
      local player = record.kind == "knocked" and record.owner and game.get_player(record.owner)
      if record.kind == "found" then
        local repairer = record.repairer and game.get_player(record.repairer)
        if can_claim(repairer, husk) then player = repairer else
          for _, other in pairs(husk.force.connected_players) do
            if can_claim(other, husk) then player = other; break end
          end
        end
        if not player and repairer and repairer.force == husk.force and not record.told then
          local owner = nanny.get(repairer.index)
          if owner and (owner.status == "active" or owner.husk and owner.husk.valid) then
            record.told = true
            repairer.print({"", "[item=" .. shared.item .. "] ", {"nan-e.found-busy"}}, {color = {1, 0.82, 0.9}})
          end
        end
      end
      if player then
        nanny.activate(player, husk, record.kind == "knocked" and "revived" or "first")
      end
    end
  end
  -- Her player's alert while she is switched off; a lost husk crawls back to him.
  for player_index, data in pairs(state.s.players) do
    if data.status == "boot" and not (data.husk and data.husk.valid) and not data.lab_body then
      -- Only a paid placement carries a replacement entitlement. Never turn a lab/unknown grade into a real unit.
      local player = game.get_player(player_index)
      local char = player and player.connected and sandbox.character(player)
      if data.boot_quality and char and sandbox.allowed(player, data) then
        data.husk = nanny.spawn_husk(char.surface, char.position, player.force, "new", player_index, 1, data.boot_quality)
      elseif not data.boot_quality then data.status, data.husk = "unplaced", nil end
    elseif data.status == "offline" and data.met then
      local player = game.get_player(player_index)
      if player and player.connected and sandbox.allowed(player, data) then
        if not (data.husk and data.husk.valid) then
          recover_husk(data, player, sandbox.character(player))
        elseif tick >= (data.next_alert or 0) then
          data.next_alert = tick + alert_interval
          player.add_custom_alert(data.husk, {type = "item", name = shared.item}, {"nan-e.offline-alert"}, true)
        end
      end
    end
  end
end

local function payment(event, husk)
  local consumed = event.consumed_items
  for i = 1, consumed and #consumed or 0 do
    local stack = consumed[i]
    if stack.valid_for_read and stack.name == shared.item and stack.count == 1 and stack.quality.name == husk.quality.name then return stack end
  end
end

local function refuse(husk, stack, recipient)
  if stack and not (recipient and recipient.insert(stack) == 1) then
    local ground = husk.surface.spill_item_stack{position = husk.position, stack = stack, allow_belts = false, drop_full_stack = true}
    if #ground == 0 then
      -- Keep the physical deployment claimable, not an untracked unminable husk.
      if not sandbox.entity(husk) then
        husk.destructible = false
        state.s.husks[husk.unit_number] = {entity = husk, kind = "found"}
      end
      return
    end
  end
  husk.destroy()
end

-- A new one placed from the item: she boots up for whoever placed her, if he has no nanny yet.
nanny.on_built = function(event)
  local husk = event.entity
  if not (husk and husk.valid and husk.name == shared.husk) then return end
  if husk_record(husk) then return end -- a repeated build notification cannot take over an existing body
  local player = event.player_index and game.get_player(event.player_index)
  local data = player and nanny.get(player.index)
  local paid = player and payment(event, husk)
  local replace_lab = data and data.lab_body and paid and not (data.husk and data.husk.valid or data.unit and data.unit.valid)
    and sandbox.character(player) and player.physical_surface == husk.surface and player.force == husk.force
  if sandbox.entity(husk) or (player and not replace_lab and not sandbox.allowed(player, data)) then
    if player then player.print{"nan-e.sandbox-disabled"}; refuse(husk, paid) end
    return
  end
  if not player then
    -- Built by a robot or a script: switched off, waiting for a repair like the one at the Axiom-6.
    husk.destructible = false
    state.s.husks[husk.unit_number] = {entity = husk, kind = "found"}
    return
  end
  if data and not replace_lab and (data.status == "active" or data.boot_quality or data.husk and data.husk.valid) then
    player.print({"", "[item=" .. shared.item .. "] ", {"nan-e.already-have"}}, {color = {1, 0.82, 0.9}})
    refuse(husk, paid, player)
    return
  end
  husk.health = husk.max_health
  husk.destructible = false
  state.s.husks[husk.unit_number] = {entity = husk, kind = "new", owner = player.index, boot_tick = game.tick + boot_ticks}
  data = nanny.data_for(player)
  if replace_lab then
    -- Keep any unverified legacy lab cargo separate; never pay it out of the new real body.
    data.retired_lab_cards = (data.retired_lab_cards or 0) + (data.pending_cards or 0) + (data.task and data.task.carrying and 1 or 0)
    data.lab_body, data.sandbox_wait, data.unit, data.pending_cards = nil, nil, nil, nil
    data.task, data.motion, data.moving = nil, nil, nil
  end
  data.husk, data.boot_quality = husk, paid and paid.quality.name or nil
  data.status = "boot"
  data.discovered = true
end

nanny.on_player_repaired = function(event)
  local record = husk_record(event.entity)
  if not record or sandbox.entity(event.entity) then return end
  local player = game.get_player(event.player_index)
  if player and player.force == event.entity.force and player.physical_surface == event.entity.surface
      and sandbox.allowed(player, nanny.get(player.index)) then
    if record.repairer ~= event.player_index then record.told = nil end
    record.repairer = event.player_index
    if record.kind == "found" then nanny.data_for(player).discovered = true end
  end
end

-- The companion belongs to the engineer, not the temporary lab force.
function nanny.on_player_changed_force(event)
  local player = game.get_player(event.player_index)
  local data = nanny.get(event.player_index)
  if player and data then reconcile_force(player, data, true) end
end

function nanny.on_surface_retiring(surface)
  if not sandbox.surface(surface) then return end
  for _, data in pairs(state.s.players) do
    local unit, husk = data.unit, data.husk
    if (unit and unit.valid and unit.surface == surface) or (husk and husk.valid and husk.surface == surface) then
      data.lab_body = true
    end
  end
end

-- "Come here": she drops her errand.
nanny.call = function(player)
  local data = state.s.players[player.index]
  if not (data and data.unit and data.unit.valid and sandbox.allowed(player, data)) then return end
  errands.cancel(data)
  data.next_errand = game.tick + 5 * minute
  local char = sandbox.character(player)
  if char and data.unit.surface == char.surface then
    motion.go(data, char.position, 2)
    data.moving = true
  end
  speech.say(data, {"nan-e.call"}, {mood = "happy", ticks = 120})
end

nanny.toggle_quiet = function(player)
  local data = state.s.players[player.index]
  if not data or not sandbox.allowed(player, data) then return end
  if data.quiet_until and game.tick < data.quiet_until then
    data.quiet_until = nil
    speech.say(data, {"nan-e.quiet-off"}, {mood = "happy", ticks = 180})
  else
    data.quiet_until = game.tick + 60 * minute
    speech.say(data, {"nan-e.quiet-on"}, {mood = "sleepy", ticks = 180})
  end
end

return nanny

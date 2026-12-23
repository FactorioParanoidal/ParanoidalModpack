local forces = {}

-- Force records track temporary departures, not a second copy of the
-- technology tree. Research is queried only when transferring gated fields.
function forces.is_tech_researched(force, names)
  force = minime.ascertain_force(force)
  if not force then minime.arg_err(force, "фракция") end
  if type(names) ~= "table" or not next(names) then minime.arg_err(names, "список технологий") end
  local technologies = force.technologies
  for _, name in pairs(names) do
    local tech = technologies[name]
    if tech and tech.researched then return true end
  end
  return false
end

local function active(record)
  return record and record.suspended_players and next(record.suspended_players) ~= nil
end

function forces.init_force_data(value)
  local force = minime.ascertain_force(value)
  if not force then return end
  mod.force_data = mod.force_data or {}
  local key = force.name
  local record = mod.force_data[key]
  if next(force.players) or active(record) then
    mod.force_data[key] = record or {}
    minime_surfaces.hide_surface(nil, force)
  else
    mod.force_data[key] = nil
  end
end

function forces.on_force_created_or_reset(event)
  forces.init_force_data(event.force)
end

function forces.on_forces_merged(event)
  local name, destination = event.source_name, event.destination
  local records = mod.force_data
  local source = records[name]
  if active(source) then
    local target = records[destination.name] or {}
    records[destination.name] = target
    target.suspended_players = target.suspended_players or {}
    for index in pairs(source.suspended_players) do target.suspended_players[index] = true end
  end
  records[name] = nil
  forces.init_force_data(destination)
end

-- A suspended player's original force may have merged while they were away.
function forces.clear_suspension(index)
  for name, record in pairs(mod.force_data or minime.EMPTY_TAB) do
    local suspended = record.suspended_players
    if suspended and suspended[index] then
      suspended[index] = nil
      if not next(suspended) then
        record.suspended_players = nil
        local force = game.forces[name]
        if not force or not next(force.players) then mod.force_data[name] = nil end
      end
    end
  end
end

local function sandbox(force)
  return BP_SANDBOXES and force and force.valid and minime.prefixed(force.name, "bpsb-sb-f-")
end

function forces.reconcile_suspension(player, data)
  if sandbox(player.force) then
    data.suspended, data.prepared_swap, data.prepared_tick = true, nil, nil
    return true
  end
  if data.suspended then forces.clear_suspension(player.index) end
  data.suspended = nil
  return false
end

function forces.on_player_changed_force(event)
  local index = event.player_index
  local player = game.get_player(index)
  if not player then return end
  local old, current = event.force, player.force
  local records = mod.force_data
  local data = mod.player_data[index]
  local before = sandbox(old)
  if sandbox(current) then
    if not before and old and old.valid then
      local record = records[old.name] or {}
      records[old.name] = record
      record.suspended_players = record.suspended_players or {}
      record.suspended_players[index] = true
    end
    if data then
      forces.reconcile_suspension(player, data)
      if minime.character_selector then minime_gui.disable_guis(player) end
    end
    return
  elseif before or (data and data.suspended) then
    forces.clear_suspension(index)
    if data then data.suspended = nil end
    if player.connected and (not data or not data.dummy or not data.dummy.valid or not data.char_properties) then
      minime_player.init_player({player = player})
    elseif data and player.connected then
      -- Full isolation can restore the body while controller notifications
      -- are still suspended. Rebind it without switching or replaying crafts:
      -- the sandbox may not have restored the player's cheat mode yet.
      if player.controller_type == defines.controllers.character and not data.SE_nav_view
          and minime_character.can_switch(player) and player.character and player.character.valid then
        minime_character.remember_body(player, data, player.character)
      end
      if minime.character_selector then minime_gui.enable_guis(player) end
    end
  end
  if not records[current.name] then forces.init_force_data(current) end
  if old and old.valid and not next(old.players) and not active(records[old.name]) then
    records[old.name] = nil
  end
end

return forces

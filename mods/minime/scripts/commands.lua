local actions = {}

local function report(player, key, detail)
  local message = {"minime-command-errors."..key, detail}
  if player then player.print(message) else game.print(message); log(message) end
end

local function has_overflow(record, body)
  local dummy = record.dummy
  if not (dummy and dummy.valid) then return false end
  if not (body and body.valid) then return false end
  for _, name in ipairs(minime.inventory_list) do
    local kind = defines.inventory["character_"..name]
    local backup, current = dummy.get_inventory(kind), body.get_inventory(kind)
    if backup and not backup.is_empty() then
      for slot = (current and #current or 0) + 1, #backup do
        if backup[slot].valid_for_read then return true end
      end
    end
  end
  return false
end

-- Do not remove any player data until every requested change of character
-- and every live corpse replacement has succeeded. Re-entry is safe after a
-- refused operation: already converted characters and corpses are skipped.
local function prepare_players()
  for index, record in pairs(mod.player_data or minime.EMPTY_TAB) do
    local player = game.get_player(index)
    if player then
      local last = record.last_character
      if record.suspended or record.SE_nav_view or (last and last ~= "" and last ~= "character" and
          (not player.connected or not player.character)) then return player.name end
      if last and last ~= "" and last ~= "character" then
        record.last_character = "character"
        if not minime_character.switch_characters(player, {keep_opened = true}) then
          record.last_character = last
          return player.name
        end
      end
      local body = player.character or record.detached_character or record.char_entity
      if has_overflow(record, body) then return player.name end
    end
  end
end

local function prepare_corpses()
  if mod.minime_pending_mines then minime_corpse.finish_mining() end
  for _, entries in pairs(mod.minime_corpses or minime.EMPTY_TAB) do
    for _, record in pairs(entries) do
      if type(record) == "table" and record.name and
          (not record.corpse_expires_on_tick or record.corpse_expires_on_tick > game.tick) then
        local corpse = record.entity
        if corpse and corpse.valid and corpse.name ~= "character-corpse" then
          if not minime_corpse.replace_corpse(record, "character-corpse", corpse) then return record.name end
          record.name, record.use_generic = "character-corpse", nil
        elseif not (corpse and corpse.valid) and record.inventory and record.inventory.valid and
            not record.inventory.is_empty() and not mod.minime_corpse_prototypes[record.name] then
          return record.name
        end
      end
    end
  end
end

function actions.uninstall(args)
  local issuer = args.player_index and game.get_player(args.player_index)
  if args.player_index and not issuer then return end
  if issuer and not issuer.admin then return report(issuer, "uninstall-not-admin") end
  if mod.minime_uninstalled then return end
  local player = prepare_players()
  if player then return report(issuer, "uninstall-player", player) end
  local corpse = prepare_corpses()
  if corpse then return report(issuer, "uninstall-corpse", corpse) end

  for index in pairs(mod.player_data or minime.EMPTY_TAB) do minime_player.remove_player({player_index = index}) end
  for _, entries in pairs(mod.minime_corpses or minime.EMPTY_TAB) do
    for _, record in pairs(entries) do
      if type(record) == "table" and record.inventory and record.inventory.valid then record.inventory.destroy() end
    end
  end
  for name, room in pairs(storage.minime_preview_rooms or minime.EMPTY_TAB) do
    if room.surface and room.surface.valid then minime_surfaces.delete_surface(room.surface, name) end
  end
  local dummy = storage.minime_created_dummy
  if dummy and dummy.valid then minime_surfaces.delete_surface(dummy) end
  minime_events.detach_events()
  for key in pairs(mod.optional_events or minime.EMPTY_TAB) do
    local handlers = minime.optional_events[key]
    if handlers then minime_events.detach_events(handlers) end
  end
  if mod.no_characters then script.on_event(defines.events.on_player_created, nil) end
  -- Preserve the alias held by other modules and finish queued notifications
  -- even when the save is reloaded before the engine delivers them.
  for key in pairs(mod) do if key ~= "deleted_surfaces" then mod[key] = nil end end
  mod.minime_uninstalled = true
  if mod.deleted_surfaces then script.on_event(defines.events.on_surface_deleted, minime_surfaces.on_surface_deleted) end
end

for name, handler in pairs(actions) do
  local command = minime.command_prefix..name:gsub("_", "-")
  if not commands.commands[command] and not commands.game_commands[command] then
    commands.add_command(command, {minime.command_prefix.."commands.command-"..command.."-help", command}, handler)
  end
end
return actions

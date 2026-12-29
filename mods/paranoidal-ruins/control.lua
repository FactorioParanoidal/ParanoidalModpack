-- Paranoidal Ruins: random ruins in new chunks (scripts/spawner.lua), the Paranoidal ruin set with
-- the "base" set, the discovery journal and the legendary ruins (legendary/).
--
-- The ruin set is built from local tables on every load, so on_load stays deterministic and
-- writes nothing to storage.

local spawner = require("scripts.spawner")
local overlaps_chunk = require("ruins.lib").overlaps_chunk
local balance_base = require("ruins.base-balance")
local legendary = require("legendary.init")
local victory = require("legendary.victory")
local notes = require("scripts.field-notes")
local worksites = require("scripts.worksites")
local album = require("scripts.album")
local postcard = require("scripts.postcards")
local city_audio = require("scripts.city-audio")
local infected_ship = require("scripts.infected-ship")
local enemy_mode = require("scripts.enemy-mode")

local ERASER = "Delete-Chunk-Tool-reforged"

local own = {
  small = require("ruins.small"),
  medium = require("ruins.medium"),
  large = require("ruins.large"),
}

-- Discovery radius around a ruin's border, in tiles.
local DISCOVERY_MARGIN = 20
local CHECK_INTERVAL = 120

---@type table<string, string> "<size>/<ruin name>" -> "danger"|"oil"|"rare"
local tags = {}
---@type table<string, integer> size -> number of distinct ruins in the current set
local totals = {}
local totals_without_enemy_bases = {}
local enemy_only, in_set = {}, {}

local function setting(name)
  local s = settings.global[name]
  return s and s.value
end

local function has_hostile(ruin)
  for _, e in pairs(ruin.entities or {}) do
    if e[3] and e[3].force and e[3].force ~= "neutral" then return true end
  end
  return false
end

-- Factorio 2.0 has no "curved-rail". The 1.1 rail ruins of the "base" set are rebuilt with the
-- legacy rails that 2.0 keeps for old saves: same geometry and positions, they connect to each
-- other and to orthogonal straight rails, and give ordinary rails when mined.
local DIAGONAL = { northeast = true, southeast = true, southwest = true, northwest = true }
local function port_rails(ruin)
  for _, entity in pairs(ruin.entities or {}) do
    local name, opts = entity[1], entity[3]
    if name == "curved-rail" or name == "curved-rail-remnants" then
      entity[1] = "legacy-" .. name
    elseif (name == "straight-rail" or name == "straight-rail-remnants") and opts and DIAGONAL[opts.dir] then
      entity[1] = "legacy-" .. name
    end
  end
end

-- The "base" set (vanilla ruins of "Abandoned Ruins - Base" 0.1.8) with Paranoidal salvage limits
-- and 2.0 rails, prepared once per load.
local base = require("ruins.base.ruin_set")
-- Old chunks may still hold pending discoveries for retired templates.
-- Disabling base only stops new generation, so keep its names discoverable.
local known_names = {}
for size, ruins in pairs(base) do
  for _, ruin in pairs(ruins) do
    known_names[ruin.name] = true
    balance_base(size, ruin)
    port_rails(ruin)
  end
end

local function build_set()
  local set = { small = {}, medium = {}, large = {} }
  tags, totals, totals_without_enemy_bases, enemy_only = {}, {}, {}, {}
  in_set = {}
  if setting("pd-ruins-include-base") then
    for size, ruins in pairs(base) do
      for _, ruin in ipairs(ruins) do set[size][#set[size] + 1] = ruin end
    end
  end
  for size, ruins in pairs(own) do
    for _, ruin in ipairs(ruins) do
      known_names[ruin.name] = true
      set[size][#set[size] + 1] = ruin
    end
  end
  for size, ruins in pairs(set) do
    totals[size] = #ruins
    local restricted = 0
    for _, ruin in pairs(ruins) do
      local key = size .. "/" .. (ruin.name or "?")
      in_set[key] = size
      tags[key] = ruin.pd_tag or (has_hostile(ruin) and "danger" or nil)
      if ruin.requires_enemy_bases then
        enemy_only[key] = true
        restricted = restricted + 1
      end
    end
    totals_without_enemy_bases[size] = #ruins - restricted
  end
  spawner.set = set
end

-- Discovery journal --------------------------------------------------------------------
local mine_discovered_event = script.generate_event_name()

local function chunk_key(surface_index, x, y)
  return surface_index .. ":" .. math.floor(x / 32) .. ":" .. math.floor(y / 32)
end

local function journal()
  storage.pending = storage.pending or {}   -- chunk key -> list of spawned, undiscovered ruins
  storage.found = storage.found or {}       -- force index -> {["size/name"] = count}
  return storage.pending, storage.found
end

local function ruin_caption(size, name)
  local stem = name:gsub("%d+$", "")
  return { "?", { "pd-ruin-name." .. name }, { "pd-ruin-name." .. stem }, { "pd-ruins.unknown-name", name } }
end

---A ruin of the set was spawned (spawner.on_spawned).
local function on_ruin_spawned(data, work, mine_token)
  local pending = journal()
  local key = chunk_key(data.surface.index, data.center.x, data.center.y)
  pending[key] = pending[key] or {}
  table.insert(pending[key], {
    name = data.ruin_name, size = data.size, x = data.center.x, y = data.center.y,
    half = data.half_size or 8, surface = data.surface.index, work = work, mine_token = mine_token,
  })
end
spawner.on_spawned = on_ruin_spawned

-- Project the collection onto the eligible types without rewriting discovery history.
local function collection()
  for _, surface in pairs(game.surfaces) do
    if spawner.surface_allowed(surface) and enemy_mode.enabled(surface) then return totals, false end
  end
  return totals_without_enemy_bases, true
end

local function count_found(found_force, without_enemy_bases, sizes)
  local n = 0
  for key in pairs(found_force) do
    local size = in_set[key]
    if size and not (without_enemy_bases and enemy_only[key]) then
      n = n + 1
      if sizes then sizes[size].found = sizes[size].found + 1 end
    end
  end
  return n
end

local function breakdown(mine, types, without_enemy_bases)
  local sizes = {}
  for _, size in ipairs(spawner.SIZES) do
    sizes[size] = { found = 0, total = types[size] or 0 }
  end
  return count_found(mine, without_enemy_bases, sizes), sizes
end

local function total_types(types)
  local n = 0
  for _, t in pairs(types) do n = n + t end
  return n
end

local ICONS = { danger = "signal-skull", rare = "signal-star", oil = "signal-skull" }
local function discovery_icon(tag)
  if tag == "oil" and prototypes.fluid["crude-oil"] then return { type = "fluid", name = "crude-oil" } end
  return { type = "virtual", name = ICONS[tag] or "signal-map-marker" }
end
-- A landmark, not a sensor for the other mod's armed traps or actual tank level.
local OIL_HINT = script.active_mods["paranoidal-flammable-fluids"] and "pd-ruins.oil-hint" or "pd-ruins.oil-trace"
local SIGNAL_ICON = { type = "virtual", name = "signal-question-mark" }

-- Radar signals: ruin.signals[force index] is true while the force waits for the chunk to be
-- charted, then the "?" chart tag. storage.signal_wait[force index][chunk key] marks waiting chunks.
-- Remove the ruin from its bucket first. The same force can still be waiting
-- for another ruin in this chunk (e.g. a mine placed by RSO).
local function clear_signals(ruin, key, bucket)
  if not ruin.signals then return end
  for index, tag in pairs(ruin.signals) do
    if tag ~= true and tag.valid then tag.destroy() end
    local list = storage.signal_wait and storage.signal_wait[index]
    if list and list[key] then
      list[key] = nil
      for _, other in ipairs(bucket) do
        if other.signals and other.signals[index] == true then
          list[key] = true
          break
        end
      end
      if not next(list) then storage.signal_wait[index] = nil end
    end
  end
  ruin.signals = nil
end
legendary.site.clear_signals = clear_signals

local function place_signal(force, ruin)
  local surface = game.get_surface(ruin.surface)
  local tag = surface and force.add_chart_tag(surface, { position = { ruin.x, ruin.y }, icon = SIGNAL_ICON })
  if tag then ruin.signals[force.index] = tag end
  return tag ~= nil
end

---@param surface_index integer
---@param force_index integer
---@return MapPosition? center of a random undiscovered ruin not yet signalled to the force
local function signal_ruin(surface_index, force_index)
  local force = game.forces[force_index]
  if not (force and storage.pending) then return nil end
  local choice, seen = nil, 0
  for _, bucket in pairs(storage.pending) do
    for _, ruin in pairs(bucket) do
      if ruin.surface == surface_index and known_names[ruin.name] and not (ruin.signals and ruin.signals[force_index]) then
        seen = seen + 1
        if math.random(seen) == 1 then choice = ruin end
      end
    end
  end
  if not choice then return nil end
  choice.signals = choice.signals or {}
  choice.signals[force_index] = true
  local cx, cy = math.floor(choice.x / 32), math.floor(choice.y / 32)
  local surface = game.get_surface(surface_index)
  if not (surface and force.is_chunk_charted(surface, { cx, cy }) and place_signal(force, choice)) then
    storage.signal_wait = storage.signal_wait or {}
    storage.signal_wait[force_index] = storage.signal_wait[force_index] or {}
    storage.signal_wait[force_index][chunk_key(surface_index, choice.x, choice.y)] = true
  end
  return { x = choice.x, y = choice.y }
end

local function retire_chunk_ruins(event)
  local pending = storage.pending
  if not pending or not next(pending) then return end
  local surface = event.surface_index
  for _, pos in ipairs(event.positions) do
    -- Even a large normal ruin is at most 16 tiles from its center chunk.
    for dx = -1, 1 do
      for dy = -1, 1 do
        local key = surface .. ":" .. (pos.x + dx) .. ":" .. (pos.y + dy)
        local bucket = pending[key]
        if bucket then
          for i = #bucket, 1, -1 do
            local ruin = bucket[i]
            if overlaps_chunk(ruin, pos) then
              table.remove(bucket, i)
              clear_signals(ruin, key, bucket)
            end
          end
          if #bucket == 0 then pending[key] = nil end
        end
      end
    end
  end
end

local function on_chunk_charted(event)
  local wait = storage.signal_wait
  local list = wait and wait[event.force.index]
  if not list then return end
  local key = event.surface_index .. ":" .. event.position.x .. ":" .. event.position.y
  if not list[key] then return end
  list[key] = nil
  if next(list) == nil then wait[event.force.index] = nil end
  for _, ruin in pairs(storage.pending and storage.pending[key] or {}) do
    if ruin.signals and ruin.signals[event.force.index] == true and known_names[ruin.name] then
      place_signal(event.force, ruin)
    end
  end
end

local function discover(player, ruin)
  local _, found = journal()
  local force = player.force
  found[force.index] = found[force.index] or {}
  local key = ruin.size .. "/" .. ruin.name
  local first = found[force.index][key] == nil
  found[force.index][key] = (found[force.index][key] or 0) + 1
  -- tick of the first ruin this force found (journal statistics for other mods)
  storage.first_found = storage.first_found or {}
  storage.first_found[force.index] = storage.first_found[force.index] or game.tick
  local announce = setting("pd-ruins-discovery-messages")
  if ruin.work then
    worksites.discover(player, ruin, announce)
    album.discover(player, ruin, announce)
  end
  local tag = tags[key]
  if tag ~= "danger" and tag ~= "oil" then notes.discover(player, ruin) end

  if announce then
    postcard(ruin, force)
    local caption = ruin_caption(ruin.size, ruin.name)
    if first then
      local types, without_enemy_bases = collection()
      local count, total = count_found(found[force.index], without_enemy_bases), total_types(types)
      local name = player.name
      local voiced = city_audio.discover(ruin, force, DISCOVERY_MARGIN)
      force.print(name ~= "" and { "pd-ruins.discovered-new", name, caption, count, total }
        or { "pd-ruins.discovered-new-anonymous", caption, count, total },
        { sound = voiced and defines.print_sound.never or nil })
    else
      player.print({ "pd-ruins.discovered-again", caption })
    end
    if tag == "danger" then player.print({ "pd-ruins.danger-hint" })
    elseif tag == "oil" then player.print({ OIL_HINT }) end
  end
  if setting("pd-ruins-map-tags") then
    local surface = game.surfaces[ruin.surface]
    if surface then
      force.add_chart_tag(surface, {
        position = { ruin.x, ruin.y },
        icon = discovery_icon(tag),
      })
    end
  end
end

local MAX_REACH = spawner.HALF.large + DISCOVERY_MARGIN
local function check_players()
  infected_ship.sync_evolution()
  local pending = storage.pending
  local waiting = pending and next(pending)
  if not waiting and not storage.ruin_album then return end
  local show = setting("pd-ruins-discovery-messages")
  local mines
  for _, player in pairs(game.connected_players) do
    if player.valid and player.character and player.character.valid then
      local pos, surface = player.physical_position, player.physical_surface_index
      if storage.ruin_album then album.observe(player, surface, pos, show, CHECK_INTERVAL) end
      if not waiting then goto next_player end
      -- Off-grid mines may be within 36 tiles even two chunks away.
      local ymin, ymax = math.floor((pos.y - MAX_REACH) / 32), math.floor((pos.y + MAX_REACH) / 32)
      for x = math.floor((pos.x - MAX_REACH) / 32), math.floor((pos.x + MAX_REACH) / 32) do
        local prefix = surface .. ":" .. x .. ":"
        for y = ymin, ymax do
          local key = prefix .. y
          local bucket = pending[key]
          if bucket then
            for i = #bucket, 1, -1 do
              local ruin = bucket[i]
              local reach = ruin.half + DISCOVERY_MARGIN
              if math.abs(ruin.x - pos.x) <= reach and math.abs(ruin.y - pos.y) <= reach then
                table.remove(bucket, i)
                clear_signals(ruin, key, bucket)
                if ruin.mine_token then
                  mines = mines or {}
                  mines[#mines+1] = {force = player.force, surface = player.physical_surface, ruin = ruin}
                end
                if known_names[ruin.name] then discover(player, ruin) end
              end
            end
            if #bucket == 0 then pending[key] = nil end
          end
        end
      end
    end
    ::next_player::
  end
  -- A subscriber may retire a force or surface. Dispatch only after the physical
  -- discovery loop has finished and the pending entries have been consumed.
  if mines then
    for _, m in ipairs(mines) do
      if m.force.valid and m.surface.valid then
        local ruin = m.ruin
        script.raise_event(mine_discovered_event, {force_index=m.force.index, surface_index=m.surface.index,
          token=ruin.mine_token, mine=ruin.name, x=ruin.x, y=ruin.y})
      end
    end
  end
end

local function show_progress(command)
  local player = command.player_index and game.get_player(command.player_index)
  if not player then return end
  if command.parameter then
    local section, number = command.parameter:match("^%s*(%a+)%s+(%d+)%s*$")
    section = section or command.parameter:match("^%s*(%a+)%s*$")
    local page = tonumber(number) or 1
    if section == "supply" then return worksites.report(player) end
    if section == "expeditions" then return legendary.panel.journal(player, page) end
    if section == "relics" then return legendary.relic_report(player, page) end
    if section == "album" or section == "leads" then return album.report(player, page, section == "leads") end
  end
  local _, found = journal()
  local mine = found[player.force.index] or {}
  local types, without_enemy_bases = collection()
  local count, sizes = breakdown(mine, types, without_enemy_bases)
  player.print({ "pd-ruins.progress", count, total_types(types),
    sizes.small.found, sizes.small.total, sizes.medium.found, sizes.medium.total,
    sizes.large.found, sizes.large.total })
  for key in pairs(mine) do
    if tags[key] == "oil" then player.print({ OIL_HINT }); break end
  end
  album.brief(player)
  legendary.relic_report(player)
  notes.report(player)
  if storage.ruin_caches and next(storage.ruin_caches) then worksites.nearest(player) end
  -- no spoilers: the legendary ruins are counted only after the first one is found
  local eligible = legendary.collection()
  local legendary_found = legendary.found(mine, eligible)
  if legendary_found > 0 then
    player.print({ "pd-legendary.progress", legendary_found, table_size(eligible) })
    legendary.panel.journal(player)
  else
    player.print({ "pd-legendary.progress-none" })
  end
end

-- Admin command for tests and showcases: /legendary-spawn <name> places a legendary ruin a few
-- chunks east of the player, ignoring the distance rule. Without a name it lists the names.
local function spawn_legendary_command(command)
  local player = command.player_index and game.get_player(command.player_index)
  if not player then return end
  if not player.admin then
    player.print({ "pd-legendary.admin-only" })
    return
  end
  local name = command.parameter and command.parameter:match("^%s*(%S+)")
  local kind = name and legendary.kinds.by_name[name]
  if not kind then
    local names = {}
    for _, k in ipairs(legendary.kinds.list) do names[#names + 1] = k.name end
    player.print({ "pd-legendary.spawn-help", table.concat(names, ", ") })
    return
  end
  local offset = kind.size / 2 + 48
  local site = legendary.site.force_spawn(player.surface, { x = player.position.x + offset, y = player.position.y }, name)
  if site then
    legendary.spawned_by_command(player)
    player.print({ "pd-legendary.spawned", { "pd-legendary-name." .. name },
      string.format("[gps=%d,%d,%s]", site.x, site.y, player.surface.name) })
  elseif not legendary.site.kind_allowed(player.surface, kind) then
    player.print({ "pd-legendary.requires-fauna", { "pd-legendary-name." .. name } })
  else
    player.print({ "pd-expedition.occupied" })
  end
end

-- Life cycle --------------------------------------------------------------------------------

local function load_state()
  spawner.read_settings()
  build_set()
  spawner.sync_tick()
end

script.on_init(function()
  spawner.init_storage()
  load_state()
  spawner.apply_diplomacy()
  journal()
  legendary.on_init()
end)

script.on_load(load_state)

script.on_configuration_changed(function()
  spawner.init_storage()
  spawner.apply_diplomacy()
  journal()
  legendary.on_configuration_changed()
end)

script.on_event(defines.events.on_runtime_mod_setting_changed, function(event)
  local name = event.setting
  if name == "current-ruin-set" or name:sub(1, 6) == "ruins-" then
    local old_interval = spawner.interval()
    spawner.read_settings()
    if name == "ruins-enemy-not-cease-fire" then spawner.apply_diplomacy() end
    if name == "ruins-spawn-tick-seconds" then spawner.set_interval(old_interval) end
  elseif name == "pd-ruins-include-base" then
    build_set()
  end
  legendary.on_setting_changed(name)
end)

script.on_event(defines.events.on_force_created, function()
  -- Earlier mods may create forces during startup. Our init applies the
  -- configured diplomacy to all of them after the spawn state is ready.
  if not storage.queue then return end
  spawner.apply_diplomacy()
  legendary.on_force_created()
end)

-- One question to Delete-Chunk-Tool-reforged per chunk, and only when a ruin would be placed.
script.on_event(defines.events.on_chunk_generated, function(event)
  local asked, deleted = false, false
  local function deleted_before()
    if not asked then
      asked = true
      local eraser = remote.interfaces[ERASER]
      deleted = (eraser and eraser.is_regenerated and remote.call(ERASER, "is_regenerated", event.surface.index, event.position)) == true
    end
    return deleted
  end
  spawner.on_chunk_generated(event, deleted_before)
  legendary.on_chunk_generated(event, deleted_before)
end)

script.on_event({ defines.events.on_player_selected_area, defines.events.on_player_alt_selected_area }, spawner.on_selected_area)

-- A deleted surface leaves the exclusion list (it may come back as a normal one).
script.on_event(defines.events.on_pre_surface_deleted, function(event)
  spawner.discard_queued(event.surface_index)
  local surface = game.get_surface(event.surface_index)
  if surface and storage.excluded then storage.excluded[surface.name] = nil end
end)

script.on_event(defines.events.on_pre_surface_cleared, function(event)
  spawner.discard_queued(event.surface_index)
end)

-- Clearing removes the ruins too, so their journal entries and signals go with them.
script.on_event({ defines.events.on_surface_deleted, defines.events.on_surface_cleared }, function(event)
  legendary.on_surface_removed(event.surface_index)
  infected_ship.discard(event.surface_index)
  album.discard(event.surface_index)
  local pending = storage.pending
  if not pending then return end
  local prefix = event.surface_index .. ":"
  for key in pairs(pending) do
    if key:sub(1, #prefix) == prefix then pending[key] = nil end
  end
  for force_index, list in pairs(storage.signal_wait or {}) do
    for key in pairs(list) do
      if key:sub(1, #prefix) == prefix then list[key] = nil end
    end
    if next(list) == nil then storage.signal_wait[force_index] = nil end
  end
end)

script.on_event(defines.events.on_chunk_charted, on_chunk_charted)

script.on_nth_tick(CHECK_INTERVAL, check_players)

-- Legendary ruins (legendary/init.lua) ------------------------------------------------------
script.on_event(defines.events.on_tick, legendary.on_tick)
script.on_event("pd-relic-action", legendary.activate_relic)
script.on_event(defines.events.on_entity_damaged, legendary.on_damaged, {
  {filter = "name", name = "pd-relic-champion-banner"},
  {filter = "damage-type", type = "laser"},
})
script.on_event(defines.events.on_gui_opened, album.opened)
script.on_event(defines.events.on_gui_click, legendary.panel.click)
script.on_event(defines.events.on_gui_closed, legendary.panel.closed)
script.on_event({ defines.events.on_player_display_resolution_changed, defines.events.on_player_display_scale_changed }, legendary.panel.resized)
script.on_event({ defines.events.on_player_changed_surface, defines.events.on_player_changed_force,
  defines.events.on_player_joined_game, defines.events.on_player_left_game, defines.events.on_player_died }, legendary.panel.changed)
script.on_event(defines.events.on_player_removed, function(event)
  if storage.city_audio_until then storage.city_audio_until[event.player_index] = nil end
  legendary.panel.removed(event)
end)
script.on_event(defines.events.on_built_entity, legendary.on_built)
script.on_event(defines.events.on_robot_built_entity, legendary.on_built)
script.on_event(defines.events.script_raised_built, legendary.on_built)
script.on_event(defines.events.on_player_built_tile, legendary.on_built_tile)
script.on_event(defines.events.on_robot_built_tile, legendary.on_built_tile)
script.on_event(defines.events.on_player_mined_tile, legendary.on_mined_tile)
script.on_event(defines.events.on_robot_mined_tile, legendary.on_mined_tile)
local lever_filter = { { filter = "name", name = "pd-legend-lever" } }
script.on_event(defines.events.on_player_mined_entity, legendary.on_mined, lever_filter)
script.on_event(defines.events.on_robot_mined_entity, legendary.on_mined, lever_filter)
script.on_event(defines.events.on_marked_for_deconstruction, legendary.on_marked_for_deconstruction, lever_filter)
script.on_event(defines.events.on_object_destroyed, function(event)
  if storage.ruin_caches then storage.ruin_caches[event.registration_number] = nil end
  infected_ship.on_object_destroyed(event)
  legendary.on_object_destroyed(event)
end)
script.on_event(defines.events.on_player_changed_position, legendary.on_player_changed_position)
script.on_event(defines.events.on_pre_player_died, legendary.on_pre_player_died)
script.on_event(defines.events.on_player_respawned, legendary.on_player_respawned)
script.on_event(defines.events.on_chunk_deleted, function(event)
  spawner.discard_queued(event.surface_index, event.positions)
  infected_ship.discard(event.surface_index, event.positions)
  album.discard(event.surface_index, event.positions)
  retire_chunk_ruins(event)
  legendary.on_chunk_deleted(event)
end)
script.on_event(defines.events.on_forces_merged, function(event)
  local a, b, force = event.source_index, event.destination.index, event.destination
  local found = storage.found
  if found and found[a] then
    local dest = found[b] or {}
    for key, n in pairs(found[a]) do dest[key] = (dest[key] or 0) + n end
    found[a], found[b] = nil, dest
  end
  local first = storage.first_found
  if first and first[a] then first[b], first[a] = math.min(first[a], first[b] or first[a]), nil end
  -- A pending signal is a set membership; keep one owned tag, not two copies.
  local waits = storage.signal_wait or {}
  storage.signal_wait = waits
  waits[a] = nil
  for key, bucket in pairs(storage.pending or {}) do
    for _, ruin in ipairs(bucket) do
      local sig = ruin.signals
      if sig and sig[a] then
        local old, dest = sig[a], sig[b]
        sig[a] = nil
        if old ~= true and old.valid and old.force == force and (not dest or dest == true or not dest.valid) then
          sig[b] = old
        elseif old ~= true and old.valid and old ~= dest then old.destroy() end
        if not sig[b] or sig[b] == true or not sig[b].valid then
          sig[b] = true
          local surface = game.get_surface(ruin.surface)
          if not (surface and force.is_chunk_charted(surface, {math.floor(ruin.x/32), math.floor(ruin.y/32)}) and place_signal(force, ruin)) then
            waits[b] = waits[b] or {}; waits[b][key] = true
          end
        end
      end
    end
  end
  album.merge(a, force)
  legendary.on_forces_merged(event)
end)
do
  -- relics that die in battle (not mined) are gone: fact "relic-died"
  local filters = {}
  for _, name in ipairs(legendary.relic_prototypes()) do filters[#filters + 1] = { filter = "name", name = name } end
  -- A revived relic follows its normal admission path; unrelated scripted revivals are unchanged.
  if #filters > 0 then
    script.on_event(defines.events.script_raised_revive, legendary.on_built, filters)
    script.on_event(defines.events.on_entity_cloned, legendary.on_cloned, filters)
  end
  filters[#filters + 1] = { filter = "name", name = infected_ship.NAME }
  script.on_event(defines.events.on_entity_died, function(event)
    infected_ship.on_entity_died(event)
    legendary.on_entity_died(event)
  end, filters)
end

-- Old mines for RSO Reforged: these ruins of the set are placed next to rich ore fields.
local MINES = {
  small = { "pd-geologist-box" },
  medium = { "pd-miners-village", "pd-prospect-drill" },
  large = { "pd-mining-camp" },
}

local mine_templates = {}
for size, names in pairs(MINES) do
  local templates = {}
  for _, ruin in ipairs(own[size]) do
    for i, name in ipairs(names) do if ruin.name == name then templates[i] = ruin end end
  end
  mine_templates[size] = templates
end

local function spawn_old_mine(surface_index, center, size, token)
  local names = MINES[size]
  local surface = game.get_surface(surface_index)
  if not (names and surface and type(center) == "table") then return false end
  local pos = { x = center.x or center[1], y = center.y or center[2] }
  if type(pos.x) ~= "number" or type(pos.y) ~= "number" or legendary.reserved(surface.index, pos, 40) then return false end
  local ruin = mine_templates[size][math.random(#names)]
  return ruin and spawner.spawn_now(ruin, size, pos, surface, token) or false
end

local function spawn_mine(surface_index, center, size)
  return spawn_old_mine(surface_index, center, size)
end

local function spawn_linked_mine(surface_index, center, size, token)
  if type(token) ~= "string" or #token == 0 or #token > 128 then return false end
  return spawn_old_mine(surface_index, center, size, token)
end

-- Interface of the former core "Abandoned Ruins" that other mods call: surfaces without ruins
-- (minime, Blueprint Sandboxes), claim-tool force changes (carbon-capture2), spawned ruins
-- (Flammable Oils traps). Subscribe to the events in on_init and on_load.
remote.add_interface("AbandonedRuins", {
  -- Data: entity (LuaEntity, its new force is entity.force), force (LuaForce, the old force).
  get_on_entity_force_changed_event = function() return spawner.force_changed_event end,
  -- Data: surface, center, half_size, size, ruin_set ("paranoidal"), ruin_name.
  get_on_ruin_spawned_event = function() return spawner.ruin_spawned_event end,
  -- A surface whose name contains this string gets no ruins (internal or hidden surfaces only).
  exclude_surface = spawner.exclude_surface,
  reinclude_surface = spawner.reinclude_surface,
})

-- Read-only statistics for diagnostics and other mods, ruin signals for OreRadar and old mines
-- for RSO Reforged.
remote.add_interface("AbandonedRuins-paranoidal", {
  ---@return {pending: integer, types: table<string, integer>, found: table<integer, integer>}
  get_stats = function()
    local pending = 0
    for _, bucket in pairs(storage.pending or {}) do
      for _, ruin in ipairs(bucket) do
        if known_names[ruin.name] then pending = pending + 1 end
      end
    end
    local found = {}
    local types, without_enemy_bases = collection()
    for force_index, list in pairs(storage.found or {}) do
      found[force_index] = count_found(list, without_enemy_bases)
    end
    return { pending = pending, types = types, found = found }
  end,
  -- Discovery summary of a force for the base journal of paranoidal-CodexRPG. As in /ruins, legendary
  -- ruins are counted only after the first one is found (no spoilers).
  get_force_summary = function(force_index)
    local mine = (storage.found or {})[force_index] or {}
    local visits = 0
    for key, n in pairs(mine) do
      if key:sub(1, 10) ~= "legendary/" then visits = visits + n end
    end
    local types, without_enemy_bases = collection()
    local count, sizes = breakdown(mine, types, without_enemy_bases)
    local eligible = legendary.collection()
    local legendary_found = legendary.found(mine, eligible)
    local solved, first_legend, first_won = 0, nil, nil
    if legendary_found > 0 and storage.legend then
      solved, first_legend, first_won = victory.summary(storage.legend.sites or {}, force_index, eligible)
    end
    return {
      found_types = count, total_types = total_types(types), found_total = visits, sizes = sizes,
      legendary_found = legendary_found, legendary_solved = solved,
      legendary_total = legendary_found > 0 and table_size(eligible) or nil,
      -- ticks; nil when unknown
      first_found = (storage.first_found or {})[force_index],
      legendary_first_found = first_legend, legendary_first_solved = first_won,
    }
  end,
  -- Used by OreRadar: marks a random undiscovered ruin on the surface with a "?" chart tag for the
  -- force (once the chunk is charted) and returns its center. The tag is removed on discovery.
  signal_ruin = signal_ruin,
  -- Used by RSO Reforged: places an old mine ruin of the given size ("small", "medium", "large")
  -- centered at the position. Returns true if it was spawned (the journal records it as usual).
  spawn_mine = spawn_mine,
  spawn_linked_mine = spawn_linked_mine,
  get_mine_discovered_event = function() return mine_discovered_event end,
  -- Legendary ruins: custom event with facts about them (found, solved, feats, relics...), see
  -- legendary/feats.lua. paranoidal-achievements builds its achievements on it.
  get_on_legendary_event = function() return legendary.feats_event end,
  -- Natural legendary types available in the current map, indexed by kind with the tier as value.
  get_legendary_collection = legendary.collection,
  -- Legendary ruins: is the position inside (or within `margin` tiles of) a legendary site?
  legendary_reserved = function(surface_index, position, margin)
    return legendary.reserved(surface_index, position, margin)
  end,
  -- Legendary ruins: chunk rectangles {x1, y1, x2, y2} (inclusive) of the sites of the surface that
  -- are not lost; deleting any of these chunks loses the site. Used by Delete-Chunk-Tool-reforged.
  legendary_chunks = function(surface_index)
    return legendary.site.chunk_rects(surface_index)
  end,
  -- Legendary ruins: plans the named legendary ruin around the position (distance rules ignored).
  -- Returns the site center or nil.
  spawn_legendary = function(surface_index, position, name)
    local surface = game.get_surface(surface_index)
    local site = surface and legendary.site.force_spawn(surface, position, name)
    return site and { x = site.x, y = site.y } or nil
  end,
})

commands.add_command("ruins", { "pd-ruins.command-help" }, show_progress)
commands.add_command("legendary-spawn", { "pd-legendary.spawn-command-help" }, spawn_legendary_command)
commands.add_command("expedition", { "pd-expedition.help" }, legendary.panel.command)
commands.add_command("time-anchor", { "pd-anchor.help" }, legendary.anchor_command)

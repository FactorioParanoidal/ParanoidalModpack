-- Selection order is the difficulty order, independent of the order in a save.
local policy = {}
local space_age = script.active_mods['space-age'] and not script.active_mods['paranoidal-space-age-filter']
policy.space_age = not not space_age
local events = {
  {id='volcano', maximum=true},
  {id='spidertron', bonus=0.10},
  {id='demolisher', bonus=0.10, dlc=true},
  {id='flying_saucer', bonus=0.10},
  {id='biterzilla', bonus=0.15},
  {id='worms', bonus=0.20},
  {id='soldiers', bonus=0.25},
  {id='gleba_invaders', bonus=0.50, dlc=true},
  {id='invasion', bonus=0.50},
  {id='swarm', maximum=true}
}
local supported = {ultimate_boss=true}
for _, entry in ipairs(events) do
  entry.key = 'bm-' .. entry.id:gsub('_', '-') .. '-'
  supported[entry.id] = not entry.dlc or policy.space_age
end

function policy.supports(id)
  return not id or supported[id] == true
end

function policy.suppressed(surface)
  if not (surface and surface.valid) or surface.no_enemies_mode then return true end
  if settings.global['bm-events-when-peaceful'].value then return false end
  if surface.peaceful_mode then return true end
  local map = surface.map_gen_settings
  local controls = map and map.autoplace_controls
  local enemy = controls and controls['enemy-base']
  if enemy and enemy.size == 0 then return true end
  local rampant = remote.interfaces.rampantFixed
  if rampant and rampant.getTruceInfo then
    local info = remote.call('rampantFixed', 'getTruceInfo', {surfaceIndex=surface.index})
    if info and info.truce then return true end
  end
  return false
end

function policy.registered(surface, force)
  return surface and surface.valid and force and force.valid
    and in_list(storage.surfaces, surface.name) and in_list(storage.player_forces, force.name)
end

-- A named remote event may target a surface outside the regular registry.
-- Never extend that exception to the affected force or to a deleted surface.
function policy.accepts_queued(surface, force, explicit)
  return surface and surface.valid and (explicit or in_list(storage.surfaces, surface.name))
    and (not force or (force.valid and in_list(storage.player_forces, force.name)))
end

local function roll(chance)
  -- The saucer is a double-setting; don't silently round 0.9% to zero.
  if chance % 1 ~= 0 then return math.random() < chance/100 end
  return math.random(100) <= chance
end

-- A saved 0.20 is legal but cannot opt an old map out of the safety floor.
-- Check the actual surface evolution, not a planetary difficulty bonus.
function policy.soldiers_allowed(evo)
  return evo >= math.max(0.30, storage.chances.soldiers.min_evo)
end

function policy.pick(surface, exclude)
  local base = get_evo_here(surface)
  local planet = surface.planet
  local extra = planet and planet.name ~= 'nauvis' and in_list(storage.allowed_planets, planet.name)
  for _, event in ipairs(events) do
    local id = event.id
    if supported[id] and not (exclude and exclude[id])
        and (id ~= 'soldiers' or (not storage.bm_operation and policy.soldiers_allowed(base))) then
      local rule = storage.chances[id]
      local evo = base + (extra and rule.evo_adjust_in_planet or 0)
      -- Roll before the upper bound as in the original event sequence.
      if rule.chance > 0 and evo >= rule.min_evo and roll(rule.chance)
          and (not rule.max_evo or evo <= rule.max_evo) then
        return id, evo
      end
    end
  end
end

local function camera_settings(player)
  if not (player and player.valid) then return end
  local options = settings.get_player_settings(player)
  storage.enable_drag_camera[player.name] = options.bm_draggable_camera.value
  storage.camera_size[player.name] = options.bm_camera_size.value
end

function policy.join(event)
  camera_settings(game.get_player(event.player_index))
end

function policy.remove_player(event)
  local player = game.get_player(event.player_index)
  if not player then return end
  local name = player.name
  storage.enable_drag_camera[name], storage.camera_size[name] = nil, nil
  storage.disabled_player_camera[name], storage.active_player_cameras[name] = nil, nil
end

-- Only undo entries added automatically. Never drop remote additions or
-- silently re-enable a surface explicitly excluded by its owner.
local function sync_planets()
  local auto = storage.bm_auto_surfaces or {}
  storage.bm_auto_surfaces = auto
  for name in pairs(auto) do
    local surface = game.get_surface(name)
    local planet = surface and surface.planet
    if not storage.spawn_on_sa_planets or not planet or not in_list(storage.allowed_planets, planet.name) then
      del_list(storage.surfaces, name)
      auto[name] = nil
    end
  end
  if not storage.spawn_on_sa_planets then return end
  for _, name in ipairs(storage.allowed_planets) do
    local planet = game.planets[name]
    local surface = planet and planet.surface
    if surface and not (storage.bm_excluded_surfaces and storage.bm_excluded_surfaces[surface.name]) then
      if add_list(storage.surfaces, surface.name) then auto[surface.name] = true end
    end
  end
end

function policy.add_surface(name)
  if not name then return end
  if storage.bm_auto_surfaces then storage.bm_auto_surfaces[name] = nil end
  if storage.bm_excluded_surfaces then storage.bm_excluded_surfaces[name] = nil end
  add_list(storage.surfaces, name)
end

function policy.exclude_surface(name)
  if not name then return end
  storage.bm_excluded_surfaces = storage.bm_excluded_surfaces or {}
  storage.bm_excluded_surfaces[name] = true
  if storage.bm_auto_surfaces then storage.bm_auto_surfaces[name] = nil end
  del_list(storage.surfaces, name)
end

function policy.add_planet(name)
  if name and add_list(storage.allowed_planets, name) then sync_planets() end
end

function policy.remove_planet(name)
  if name and del_list(storage.allowed_planets, name) then sync_planets() end
end

function policy.created(event)
  if not storage.spawn_on_sa_planets then return end
  local surface = game.get_surface(event.surface_index)
  if not surface then return end
  local name = surface.name
  if storage.bm_excluded_surfaces and storage.bm_excluded_surfaces[name] then return end
  local planet = surface.planet
  if in_list(storage.allowed_planets, planet and planet.name or name) and add_list(storage.surfaces, name) then
    storage.bm_auto_surfaces = storage.bm_auto_surfaces or {}
    storage.bm_auto_surfaces[name] = true
  end
end

function policy.renamed(event)
  local from, to = event.old_name, event.new_name
  local slot = in_list(storage.surfaces, from)
  if slot then
    if in_list(storage.surfaces, to) then table.remove(storage.surfaces, slot) else storage.surfaces[slot] = to end
  end
  for _, field in ipairs({'bm_auto_surfaces', 'bm_excluded_surfaces'}) do
    local map = storage[field]
    if map and map[from] then map[from], map[to] = nil, true end
  end
end

function policy.deleted(name)
  del_list(storage.surfaces, name)
  if storage.bm_auto_surfaces then storage.bm_auto_surfaces[name] = nil end
  if storage.bm_excluded_surfaces then storage.bm_excluded_surfaces[name] = nil end
end

function policy.warp(event)
  storage.surfaces, storage.bm_auto_surfaces = {}, {}
  local planet, surface = event.newplanet, event.newsurface
  if planet and surface and (not planet.flags or not in_list(planet.flags, 'rest')) then
    policy.add_surface(surface.name)
  end
end

local function read_global()
  local config = settings.global
  local rules = storage.chances or {}
  for _, event in ipairs(events) do
    local id, key = event.id, event.key
    rules[id] = {
      min_evo = id == 'swarm' and 0 or config[key .. 'min_evo'].value,
      max_evo = event.maximum and config[key .. 'max_evo'].value or nil,
      chance = supported[id] and config[key .. 'chance'].value or 0,
      evo_adjust_in_planet = event.bonus
    }
  end
  storage.chances = rules
  storage.spawn_on_sa_planets = policy.space_age and config['bm-spawn_on_sa_planets'].value
  storage.enable_silo_attack = config['bm-enable-silo-attack'].value
  storage.show_cameras = config['bm-show-cameras'].value
  storage.show_alerts = config['bm-show-alerts'].value
  storage.play_sound_alert = config['bm-play-sound-alert'].value
  storage.days = config['bm-event-days'].value
  storage.allow_nuker = config['bm-allow-nuker'].value
  storage.difficulty_level = config['bm-difficulty-level'].value
  storage.spidertron_nuke = config['bm-spidertron-nuke'].value
  storage.tree_events_chance = config['bm-tree-events-chance'].value / 100
  storage.spawn_near_nests = config['bm-spawn_near_nests'].value
end

function policy.settings_changed(event)
  local name = event.setting
  if name == 'bm_draggable_camera' or name == 'bm_camera_size' then
    if event.player_index then policy.join(event) end
  elseif name:sub(1, 3) == 'bm-' then
    read_global()
    if name == 'bm-spawn_on_sa_planets' then sync_planets() end
  end
end

function policy.setup()
  storage.player_forces = storage.player_forces or {'player'}
  storage.surfaces = storage.surfaces or {'nauvis'}
  storage.allowed_planets = storage.allowed_planets or (policy.space_age and {'fulgora', 'gleba', 'vulcanus'} or {})
  read_global()
  sync_planets()
  for _, player in pairs(game.players) do camera_settings(player) end
  -- A changed interval applies on the next reschedule, not retroactively.
  storage.next_event = storage.next_event or game.tick + storage.days*7*3600
  storage.next_silo_event = storage.next_silo_event or game.tick + storage.days*4*3600
end

return policy

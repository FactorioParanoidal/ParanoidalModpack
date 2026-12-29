-- Outdoor monuments are projections, not collision boxes. Only a confirmed visit
-- creates a hall. Keep that small finite surface: bodies, mines, player works and
-- unclaimed vaults must outlive a departure, a disconnect and a new play session.
local K = require("legendary.kit")
local C = require("legendary.config")
local cargo = require("legendary.cargo")
local enemies = require("scripts.enemy-mode")
local afterglow = require("legendary.afterglow")
local kinds = require("legendary.kinds")
local E = {}

local PALE = { 0.6, 0.91, 1, 0.95 }
local GOLD = { 1, 0.76, 0.28, 1 }
local GREEN = { 0.45, 1, 0.67, 1 }
local RED = { 1, 0.4, 0.2, 1 }
local PREFIX = "pd-ruins Vault " -- internal surface; excluded from Rampant's planetary AI

function E.internal(surface)
  return surface.name:sub(1, #PREFIX) == PREFIX
end

function E.room(index)
  local L = storage.legend
  local id = L and L.rooms and L.rooms[index]
  return id and L.sites[id]
end

function E.home(site)
  if site.parent then return storage.legend.sites[site.parent] end
  return site
end

local function hand(home, a, length, tint)
  K.keep(home, K.line(home, K.abs(home, 0, 0), K.abs(home, math.sin(a)*length, -math.cos(a)*length), tint, nil, 6), true)
end

local function crest(home, tint)
  if home.kind == "frozen" then
    local time = home.solved and K.surface(home).daytime or 0
    hand(home, time * 4 * math.pi + 0.6, 2.4, PALE)
    hand(home, time * 48 * math.pi - 0.5, 3.2, GOLD)
  elseif home.kind == "oilfield" or home.kind == "hammer" or home.kind == "director" then
    for i = 1, 4 do
      local x = (i - 2.5) * 1.7
      local lit = home.sections and home.sections[i]
      local colour = home.sections and (lit and GREEN or RED) or tint
      K.circle(home, K.abs(home, x, 3.8), 0.56, colour, nil, lit == true, true)
      K.ground_text(home, K.abs(home, x, 3.8), tostring(i), { 1, 1, 1 }, 0.8, true)
    end
  elseif home.kind == "pyramid" then
    for i = 1, 3 do
      local h = i * 0.86
      for _, side in ipairs({ -1, 1 }) do
        K.keep(home, K.line(home, K.abs(home, 0, -h), K.abs(home, side*h, h*0.65), GOLD, nil, 4), true)
      end
    end
  end
end

-- A compass rose with an actual relic silhouette. No entity is destroyed or
-- moved on the discovery surface, not even a tree, train, character or ghost.
function E.paint(home, kind)
  K.clear_renders(home)
  local tint = home.state == "solved" and GREEN or home.state == "ruined" and RED or kind.tier == "trial" and PALE or GOLD
  local center = K.abs(home, 0, 0)
  K.circle(home, center, 3.8, { 0.02, 0.05, 0.1, 0.64 }, nil, true, true)
  if not afterglow.sign(home, tint) then
    K.circle(home, center, 3.7, tint, nil, false, true)
    K.circle(home, center, 2.8, tint, nil, false, true)
    for i = 0, 7 do
      local x, y = math.cos(i * math.pi / 4), math.sin(i * math.pi / 4)
      local length = i % 2 == 0 and 4.7 or 3.6
      K.keep(home, K.line(home, K.abs(home, x * 2.5, y * 2.5), K.abs(home, x * length, y * length), tint, nil, 4), true)
    end
  end
  if prototypes.item[kind.relic] then
    K.keep(home, rendering.draw_sprite({ surface = home.surface, sprite = "item/" .. kind.relic,
      target = center, x_scale = 2.5, y_scale = 2.5, tint = tint }), true)
  end
  crest(home, tint)
  K.light(home, center, 3.8, tint, true)
  K.text(home, K.abs(home, 0, -5.8), { "pd-legendary-name." .. home.kind }, tint, 1.65, nil, true)
  K.text(home, K.abs(home, 0, 5.9), { "pd-expedition.beacon" }, PALE, 1.15, nil, true)
end

function E.establish(home, kind, surface)
  -- The whole marker, including its access point, stays on the reserved chunk.
  -- Prefer a clear centre. In a forest a footpath is enough for a projection.
  local pos = surface.find_non_colliding_position("character", { home.x, home.y }, 9, 1, true)
  if not pos then return false end
  home.x, home.y = pos.x, pos.y
  home.state = "dormant"
  E.paint(home, kind)
  return true
end

-- Preparing a room does not move anyone. The generator is never invoked on an
-- occupied world. One permanent room per entrance, identified by surface index.
function E.prepare(home, kind, offer, index_site, layout)
  local origin = K.surface(home)
  if not (origin and home.portal and home.state == "dormant" and not home.room and cargo.valid(offer)) then return end
  local L = storage.legend
  local id = L.next_id
  -- A foreign or detached surface must neither be reused nor block the
  -- allocator for every other entrance. Commit the new cursor only on success.
  while L.sites[id] or game.get_surface(PREFIX .. id) do id = id + 1 end
  local name = PREFIX .. id
  local half = kind.size / 2
  local radius = math.ceil((half + 12) / 32)
  local room = {
    id = id, parent = home.id, kind = kind.name, x = 0, y = 0, half = half,
    chunks = { -radius, -radius, radius - 1, radius - 1 }, planned = game.tick,
    seed = home.seed, state = "waiting", forced = home.forced, data = {}, found = {}, tags = {},
    crew = {}, cargo = offer, clock = 0,
  }
  -- Reject impossible layouts before allocating a permanent surface. The
  -- accepted tile/entity queues are reused after chunk generation settles.
  if not layout(room, kind) then return end
  local with_enemies = enemies.enabled(origin)
  local surface = game.create_surface(name, {
    width = radius * 64, height = radius * 64, seed = home.seed,
    default_enable_all_autoplace_controls = false, no_enemies_mode = not with_enemies,
    -- Keep enemy-mode's fauna check in agreement with the source world. The
    -- generator itself is disabled below; only the scenario spawns actors.
    autoplace_controls = prototypes.autoplace_control["enemy-base"] and {
      ["enemy-base"] = { frequency = 1, size = with_enemies and 1 or 0, richness = 1 },
    } or nil,
    peaceful_mode = origin.map_gen_settings.peaceful_mode,
    autoplace_settings = { entity = { treat_missing_as_default = false, settings = {} },
      decorative = { treat_missing_as_default = false, settings = {} } },
  })
  surface.generate_with_lab_tiles = true
  surface.always_day = true
  surface.show_clouds = false
  surface.localised_name = { "pd-expedition.hall", { "pd-legendary-name." .. kind.name }, home.id }
  room.surface = surface.index
  L.next_id, L.wait_pending = id + 1, true
  -- A single table by reference, not a second balance. A deleted interior
  -- cannot take a confirmed, undelivered manifest away from the entrance.
  cargo.confirm(offer)
  home.room, home.cargo = id, offer
  L.sites[id] = room
  L.rooms = L.rooms or {}
  L.rooms[surface.index] = id
  index_site(L, room, true)
  surface.request_to_generate_chunks({ 0, 0 }, radius)
  return room
end

-- Land before the threshold, never directly in a trap or an auto-start zone.
function E.arrival(room)
  if room.kind == "oilfield" then return { x = 0.5, y = -room.half - 5.5 } end
  if room.kind == "mothership" then return { x = -room.half - 5.5, y = 13.5 } end
  local x = room.kind == "labyrinth" and -1.5 or room.kind == "yggdrasil" and -4.5 or 0.5
  return { x = x, y = room.half + 5.5 }
end

-- A three-sided vestibule fits in the guaranteed 12-tile margin. Plan:at is
-- intentional: these walls are on the lab floor, outside the authored map.
function E.porch(plan, room)
  local pos = E.arrival(room)
  local dx, dy = room.kind == "mothership" and 1 or 0, room.kind == "oilfield" and 1 or -1
  if dx == 1 then dy = 0 end
  local function wall(a, b)
    plan:at(C.WALL, pos.x + a*dx + b*dy, pos.y + a*dy - b*dx,
      { force = "legend", invincible = true, locked = true })
  end
  for a = -5, 5 do wall(a, -6); wall(a, 6) end
  for b = -6, 6 do wall(-6, b) end
end

function E.ready(room)
  local pos = E.arrival(room)
  local vertical = room.kind ~= "mothership"
  local dx, dy = vertical and 0 or 1, vertical and (pos.y > 0 and -1 or 1) or 0
  for i = 0, 2 do
    local p = { x = pos.x + dx * (2 + i), y = pos.y + dy * (2 + i) }
    K.keep(room, K.line(room, { p.x - dy, p.y - dx }, { p.x + dx, p.y + dy }, PALE, nil, 3), true)
    K.keep(room, K.line(room, { p.x + dy, p.y + dx }, { p.x + dx, p.y + dy }, PALE, nil, 3), true)
  end
  K.text(room, { pos.x, pos.y - 2 * dy + 2 * dx }, { "pd-expedition.exit-tip" }, PALE, 1.1, nil, true)
  if room.delivery then
    K.circle(room, room.delivery, 1.5, GOLD, nil, false, true)
    K.light(room, room.delivery, 2, GOLD, true)
    if prototypes.item[room.cargo.relic] then
      K.keep(room, rendering.draw_sprite({ surface = room.surface, sprite = "item/" .. room.cargo.relic,
        target = room.delivery, x_scale = 1.7, y_scale = 1.7, tint = GOLD }), true)
    end
  end
end

local function foot(player)
  if player.controller_type ~= defines.controllers.character or player.physical_vehicle
    or not (player.character and player.character.valid) then
    player.print({ "pd-expedition.on-foot" })
    return false
  end
  return true
end

local function send(player, surface, pos, radius)
  if not (surface and surface.valid) then return false end
  local at = surface.find_non_colliding_position(player.character.name, pos, radius, 0.5)
  return at and player.teleport(at, surface)
end

-- A pre-update save can be between the irreversible input and the last
-- animation frame. Close entry credit even if entry precedes the first tick.
function E.resume_finish(room)
  if room.committed or not room.parent or room.state ~= "dormant" then return end
  local d, id = room.data
  if room.kind == "forge" and d.striking then id = d.smith
  elseif room.kind == "director" and d.phase == "dispatch" then id = d.operator
  elseif room.kind ~= "oilfield" or d.phase ~= "vent" then return end
  -- A removed player's number alone is not proof of identity. Old oil
  -- vents did not store the operator; never assign them to a late visitor.
  local actor = id and game.get_player(id)
  if actor and (not room.crew or room.crew[id] ~= actor.name) then actor = nil end
  K.commit_finish(room, actor)
end

function E.enter(player, home, room)
  if not foot(player) then return end
  if not (home and home.portal and home.state ~= "lost" and not home.unavailable
      and room and home.room == room.id and room.parent == home.id
      and home.surface == player.physical_surface_index and K.inside(home, player.physical_position, 10)
      and (room.state == "dormant" or room.state == "solved" or room.state == "ruined")) then return end
  local arrival = E.arrival(room)
  if not send(player, K.surface(room), arrival, 4) then
    player.print({ "pd-expedition.blocked" })
    return
  end
  E.resume_finish(room)
  if room.state == "dormant" and not room.committed then
    room.entered = true
    room.crew = room.crew or {}
    room.crew[player.index] = player.name
    local force = player.force.index
    room.cargo.teams[force] = true
    -- An objective can die after the last participant has left. The event
    -- fallback must then credit entrants, not everyone who saw the monument.
    room.found[force] = room.found[force] or game.tick
  end
  if room.state == "dormant" then
    storage.legend.awake[room.id] = game.tick + C.AWAKE_TICKS
  end
  if room.state == "ruined" then player.print({ "pd-expedition.ruined" }) end
  if room.state == "solved" then
    local kind = kinds.for_site(room)
    if kind.revisit then kind.revisit(room) end
    player.print({ "pd-expedition.solved" })
  end
  return true
end

local function return_to_spawn(player, surface)
  if surface and send(player, surface, player.force.get_spawn_position(surface), 64) then
    player.print({ "pd-expedition.fallback" })
    return true
  end
end

function E.leave(player, room)
  if not (room and room.parent and room.surface == player.physical_surface_index and foot(player)) then return end
  local home = E.home(room)
  local surface = home and K.surface(home)
  if surface and home.state ~= "lost" and send(player, surface, { x = home.x, y = home.y + 2 }, 18) then
    afterglow.street(home, player.force)
    return true
  end
  if return_to_spawn(player, surface) then return true end
  if not surface or home.state == "lost" then
    -- A deleted entrance and an unusable spawn can coexist. Try surviving
    -- ground on the original surface first, without regenerating the chunk.
    if surface and send(player, surface, { x = home.x, y = home.y }, 64) then return true end
    local nauvis = game.get_surface("nauvis")
    if nauvis ~= surface and return_to_spawn(player, nauvis) then return true end
  end
  player.print({ "pd-expedition.blocked" })
end

local function crew_names(crew)
  local names = {}
  for _, name in pairs(crew) do if name ~= "" then names[#names + 1] = name end end
  table.sort(names)
  return table.concat(names, ", ")
end

-- A room can finish after its entrance was lost. Older lost entrances
-- may hold just the date, with the only crew list still in the room.
function E.keep_victory(home, room)
  if not (home and home.portal and home.room == room.id and room.parent == home.id
      and room.solved) or (room.forced and not home.forced) then return end
  home.solved = home.solved or room.solved
  home.cargo = home.cargo or room.cargo
  home.result = home.result or room.result
  home.sections = home.sections or room.sections
  if not home.crew and room.crew then home.crew = crew_names(room.crew) end
end

function E.outcome(room, kind, player)
  local home = E.home(room)
  if not home then return end
  -- If the entrance vanished during a delayed finish, archive the same
  -- roster and result, but never paint, chart or re-open the old marker.
  local crew = room.crew or {}
  if not room.committed and player and player.valid then crew[player.index] = player.name end
  home.crew = crew_names(crew)
  if home.state == "lost" then return E.keep_victory(home, room) end
  home.state, home.solved = room.state, room.solved
  home.result, home.sections = room.result, room.sections
  if room.delivery and room.state == "solved" then
    K.light(room, room.delivery, 2.5, GREEN, true)
    K.text(room, room.delivery, { "pd-expedition.sent" }, GREEN, 1.2, nil, true)
  end
  E.paint(home, kind)
  if home.crew ~= "" then
    K.text(home, K.abs(home, 0, -7.5), { "pd-expedition.crew", home.crew }, PALE, 1.1, nil, true)
  end
end

return E

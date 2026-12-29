-- Legendary ruins: planning, multi-chunk building, sanctuary protection, discovery and the
-- life cycle (dormant -> solved / ruined / lost). All state lives in storage.legend.
local C = require("legendary.config")
local K = require("legendary.kit")
local P = require("legendary.plan")
local loot = require("legendary.loot")
local E = require("legendary.expedition")
local cargo = require("legendary.cargo")
local kinds = require("legendary.kinds")
local practice = require("legendary.practice")
local F = require("legendary.feats")
local enemy_mode = require("scripts.enemy-mode")
local notes = require("scripts.field-notes")
local city_audio = require("scripts.city-audio")

local S = {}

local LIVE = { building = true, dormant = true }        -- sanctuary rules apply
local TICKING = { dormant = true }                       -- kind logic runs while awake

function S.state()
  local L = storage.legend
  if not L then
    L = { next_id = 1, sites = {}, index = {}, spawned = {}, awake = {}, watch = {}, build_pending = false }
    storage.legend = L
  end
  return L
end

local function chunk_key(cx, cy) return cx .. ":" .. cy end

-- Index: surface -> chunk -> site id, for the site area plus a margin of whole chunks.
local INDEX_MARGIN = 3

local function index_site(L, site, add)
  local per = L.index[site.surface]
  if not per then
    per = {}
    L.index[site.surface] = per
  end
  local x1 = math.floor((site.x - site.half) / 32) - INDEX_MARGIN
  local y1 = math.floor((site.y - site.half) / 32) - INDEX_MARGIN
  local x2 = math.floor((site.x + site.half - 1) / 32) + INDEX_MARGIN
  local y2 = math.floor((site.y + site.half - 1) / 32) + INDEX_MARGIN
  for cx = x1, x2 do
    for cy = y1, y2 do
      local k = chunk_key(cx, cy)
      if add then per[k] = site.id elseif per[k] == site.id then per[k] = nil end
    end
  end
  if not add and not next(per) then L.index[site.surface] = nil end
end

---Site whose area (plus margin) contains the position, or nil.
function S.site_at(surface_index, pos, margin)
  local L = storage.legend
  local per = L and L.index[surface_index]
  if not per then return nil end
  local id = per[chunk_key(math.floor(pos.x / 32), math.floor(pos.y / 32))]
  local site = id and L.sites[id]
  if site and K.inside(site, pos, margin or 0) then return site end
  return nil
end

function S.protected(site)
  return site ~= nil and not site.portal and site.state ~= "lost" and
    (LIVE[site.state] == true or site.echo_chamber == true or site.parent and site.state == "waiting") == true
end

local function playing(site)
  return site and not site.portal and (site.run or TICKING[site.state] and (not site.parent or site.entered or site.committed))
end

-- Use the physical world's coordinates even if the player is viewing the map.
function S.context(player)
  local index = player.physical_surface_index
  local room = E.room(index)
  if room then return E.home(room), room, true end
  local home = S.site_at(index, player.physical_position, 10)
  if home and home.portal and home.state ~= "waiting" and home.state ~= "lost" then
    return home, home.room and storage.legend.sites[home.room], false
  end
end

-- Planning -------------------------------------------------------------------------------

local function core_allows()
  return C.setting("current-ruin-set") == "paranoidal"
end

local function without_fauna(kind)
  return not kind.requires_enemy_bases or (kind.fauna_free_guardian and prototypes.entity[kind.fauna_free_guardian] ~= nil)
end

function S.kind_allowed(surface, kind)
  return without_fauna(kind) or enemy_mode.enabled(surface)
end

local function choose_kind(L, surface)
  local candidates, eligible, total = {}, {}, 0
  local with_fauna = enemy_mode.enabled(surface)
  local function admit(kind)
    candidates[#candidates + 1] = kind
    total = total + (kind.weight or 1)
  end
  for _, kind in ipairs(kinds.list) do
    if with_fauna or without_fauna(kind) then
      eligible[#eligible + 1] = kind
      if (L.spawned[kind.name] or 0) == 0 then admit(kind) end
    end
  end
  if #candidates == 0 and C.setting("pd-legendary-repeat") then
    -- Only reachable kinds participate in a new cycle on this surface.
    for _, kind in ipairs(eligible) do
      L.reserve_epoch = L.reserve_epoch or {}
      L.reserve_epoch[kind.name] = (L.reserve_epoch[kind.name] or 0) + 1
      L.spawned[kind.name] = nil
      admit(kind)
    end
  end
  if #candidates == 0 then return nil end
  -- A new world gets a hands-on introduction that needs no expedition stock.
  -- A tuned field instrument may then guide the next eligible discovery.
  if not next(L.spawned) then
    local intro = { "frozen", "forge", "crypt", "mirrors", "orrery", "loom" }
    return kinds.by_name[intro[math.random(#intro)]]
  end
  local target = notes.preferred(L, candidates)
  if target then return target end
  local roll = math.random() * total
  for _, kind in ipairs(candidates) do
    roll = roll - (kind.weight or 1)
    if roll <= 0 then return kind end
  end
  return candidates[#candidates]
end

local function far_enough(L, surface, x, y, half)
  local spacing = C.spacing()
  for _, other in pairs(L.sites) do
    if other.surface == surface.index and other.state ~= "lost" then
      local d = math.sqrt((other.x - x) ^ 2 + (other.y - y) ^ 2)
      if d < spacing + half + (other.span or other.half) then return false end
    end
  end
  local spawn = game.forces.player.get_spawn_position(surface)
  local nearest = math.sqrt((x - spawn.x) ^ 2 + (y - spawn.y) ^ 2) - half * 1.42
  return nearest >= C.min_distance(surface)
end

---Plans a site of `kind` around the chunk; returns the site or nil.
function S.plan(surface, chunk, kind, forced)
  if E.internal(surface) or not S.kind_allowed(surface, kind) then return nil end
  local L = S.state()
  local x, y = chunk.x * 32 + 16, chunk.y * 32 + 16
  if not forced and not far_enough(L, surface, x, y, kind.size / 2) then return nil end
  -- A forced display must not overwrite an existing chunk index either.
  if forced and L.index[surface.index] then
    for dx = -INDEX_MARGIN, INDEX_MARGIN do
      for dy = -INDEX_MARGIN, INDEX_MARGIN do
        if L.index[surface.index][chunk_key(chunk.x + dx, chunk.y + dy)] then return nil end
      end
    end
  end
  local id = L.next_id
  L.next_id = id + 1
  local site = {
    id = id, kind = kind.name, surface = surface.index, x = x, y = y, half = 4, span = kind.size / 2,
    chunks = { chunk.x, chunk.y, chunk.x, chunk.y }, portal = true,
    state = "waiting", seed = math.random(1, 2147483646), planned = game.tick,
    data = {}, found = {}, tags = {}, forced = forced or nil,
  }
  site.reserve_epoch = L.reserve_epoch and L.reserve_epoch[kind.name] or 0
  L.sites[id] = site
  L.wait_pending = true
  if not forced then L.spawned[kind.name] = (L.spawned[kind.name] or 0) + 1 end
  index_site(L, site, true)
  if not surface.is_chunk_generated(chunk) then surface.request_to_generate_chunks({ x = x, y = y }, 0) end
  log(string.format("[legendary] planned %s #%d at %d,%d (%dx%d)", kind.name, id, x, y, kind.size, kind.size))
  return site
end

---@param deleted_before fun(): boolean was the chunk deleted with Delete-Chunk-Tool-reforged?
function S.on_chunk_generated(event, deleted_before)
  if not C.enabled() then return end
  local surface = event.surface
  if not (surface and surface.valid and C.SURFACES[surface.name]) then return end
  local chance = C.setting("pd-legendary-chance") or 0
  if chance <= 0 or math.random() >= chance then return end
  if not core_allows() then return end
  -- a chunk deleted and generated again plans no new site
  if deleted_before() then return end
  local center = { x = event.position.x * 32 + 16, y = event.position.y * 32 + 16 }
  local spawn = game.forces.player.get_spawn_position(surface)
  if K.dist(center, spawn) < C.min_distance(surface) then return end
  local L = S.state()
  local kind = choose_kind(L, surface)
  if not kind then return end
  S.plan(surface, event.position, kind, false)
end

-- Building -------------------------------------------------------------------------------

local function all_generated(surface, site)
  local c = site.chunks
  for cx = c[1], c[3] do
    for cy = c[2], c[4] do
      if not surface.is_chunk_generated({ x = cx, y = cy }) then return false end
    end
  end
  return true
end

local function footprint(name)
  local proto = prototypes.entity[name]
  if not proto then return 1, 1 end
  return math.max(1, proto.tile_width), math.max(1, proto.tile_height)
end

local function player_force(force)
  return force.name == "player" or #force.players > 0
end

-- Journal entries (small/medium/large ruins) that were inside the cleared area.
local function drop_journal(site)
  local pending = storage.pending
  if not pending then return end
  -- Journal keys use the center chunk. K.inside includes the far boundary.
  for x = site.chunks[1], site.chunks[3] + 1 do
    local prefix = site.surface .. ":" .. x .. ":"
    for y = site.chunks[2], site.chunks[4] + 1 do
      local key = prefix .. y
      local bucket = pending[key]
      if bucket then
        for i = #bucket, 1, -1 do
          local ruin = bucket[i]
          if K.inside(site, ruin, 0) then
            table.remove(bucket, i)
            S.clear_signals(ruin, key, bucket)
          end
        end
        if #bucket == 0 then pending[key] = nil end
      end
    end
  end
end

-- Buildings of players (not characters, ghosts or corpses) inside the area of a planned site.
local KEEP_TYPES = { character = true, ["character-corpse"] = true, resource = true }
local function player_buildings(surface, site)
  for _, e in pairs(surface.find_entities_filtered({ area = K.area(site, 0) })) do
    if e.valid and not KEEP_TYPES[e.type] and e.type ~= "entity-ghost" and e.type ~= "tile-ghost"
      and player_force(e.force) then
      return true
    end
  end
  return false
end

local function essential(entry)
  return entry.required or entry.name == C.WALL or entry.name == "pd-legend-lever"
end

-- Save only plain construction queues, never the RNG or plan methods.
local function layout(site, kind)
  local plan = P.new(site.half, site.seed, footprint)
  kind.layout(plan, site, K)
  if site.parent then
    E.porch(plan, site)
    for _, entry in ipairs(plan.entities) do
      if essential(entry) and not prototypes.entity[entry.name] then
        plan.missing_control = entry.key or entry.name
        break
      end
    end
    if plan.missing_control then
      log("[legendary] unavailable control " .. plan.missing_control .. " in " .. site.kind)
      return false
    end
  end
  site.build = { phase = site.parent and "tiles" or "clear", row = -site.half,
    tiles = plan.tiles, ti = 1, entities = plan.entities, ei = 1 }
  return true
end

function S.prepare(home, offer)
  local surface = K.surface(home)
  local kind = kinds.for_site(home)
  if not (surface and not home.unavailable and S.kind_allowed(surface, kind)) then return end
  return E.prepare(home, kind, offer, index_site, layout)
end

local function start_build(L, site, surface)
  local kind = kinds.for_site(site)
  if not S.kind_allowed(surface, kind) then
    S.lose(site)
    return
  end
  if site.portal then
    if E.establish(site, kind, surface) then notes.answer(site) else S.lose(site) end
    return
  end
  -- Existing saves can still have an old in-world build queued. Do not start
  -- terrain work around a character. A confirmed hall contains no visitors yet.
  if #K.players(site, 32) > 0 then return end
  if player_buildings(surface, site) then
    log(string.format("[legendary] %s #%d given up: player buildings in the area", site.kind, site.id))
    S.lose(site)
    return
  end
  -- Older waiting rooms and outdoor sites have no precomputed queues.
  if not site.build and not layout(site, kind) then S.lose(site); return end
  site.player_tiles = nil -- old waiting-stage marks cannot license the authored floor
  site.state = "building"
  L.build_pending = true
end

local function build_step(site)
  local surface = K.surface(site)
  if not surface then
    S.lose(site)
    return
  end
  local b = site.build
  if (b.phase == "clear" or b.phase == "tiles") and #K.players(site, 32) > 0 then return end
  -- A plan from an old build may already be queued. Stop before placing a disabled encounter;
  -- do not delete entities of a site that has already begun placing them.
  if (b.phase == "clear" or b.phase == "tiles" or (b.phase == "entities" and b.ei == 1))
    and not S.kind_allowed(surface, kinds.by_name[site.kind]) then
    S.lose(site)
    return
  end
  if b.phase == "clear" then
    local y1 = site.y + b.row
    local y2 = math.min(y1 + C.CLEAR_ROWS, site.y + site.half)
    local area = { { site.x - site.half, y1 }, { site.x + site.half, y2 } }
    for _, e in pairs(surface.find_entities_filtered({ area = area })) do
      if e.valid and not KEEP_TYPES[e.type] and not player_force(e.force) then
        e.destroy({ do_cliff_correction = e.type == "cliff", raise_destroy = true })
      end
    end
    b.row = b.row + C.CLEAR_ROWS
    if b.row >= site.half then
      drop_journal(site)
      b.phase = "tiles"
    end
  elseif b.phase == "tiles" then
    local batch, last = {}, math.min(#b.tiles, b.ti + C.TILE_BUDGET - 1)
    for i = b.ti, last do
      local t = b.tiles[i]
      if prototypes.tile[t[1]] then
        batch[#batch + 1] = { name = t[1], position = { site.x + t[2], site.y + t[3] } }
      end
    end
    if #batch > 0 then surface.set_tiles(batch, true, false, true, false) end
    b.ti = last + 1
    if b.ti > #b.tiles then b.phase = "entities" end
  elseif b.phase == "entities" then
    local last = math.min(#b.entities, b.ei + C.ENTITY_BUDGET - 1)
    for i = b.ei, last do
      local entry = b.entities[i]
      if site.parent and entry.list == "vault" then
        -- A shipping mark, never a second inventory or another right to loot.
        site.delivery = site.delivery or { x = entry.x, y = entry.y }
      else
        local e = K.create(site, surface, entry)
        if site.parent and not e and essential(entry) then
          log("[legendary] missing control " .. (entry.key or entry.name) .. " in " .. site.kind)
          b.missing_control = true
        end
      end
    end
    b.ei = last + 1
    if b.ei > #b.entities then b.phase = "finish" end
  elseif b.phase == "finish" then
    if b.missing_control then S.lose(site); return end
    site.build = nil
    site.player_tiles = nil
    site.state = "dormant"
    local kind = kinds.for_site(site)
    for _, vault in ipairs(K.list(site, "vault")) do
      vault.operable = false
      vault.minable_flag = false
      vault.destructible = false
    end
    practice.capture(site)
    if kind.built then kind.built(site, K) end
    if site.parent then E.ready(site) end
    log(string.format("[legendary] built %s #%d", site.kind, site.id))
  end
end

local function check_waiting(L)
  if L.wait_pending == false then return end -- nil in earlier saves: allow the first sweep
  L.wait_pending = false
  for _, site in pairs(L.sites) do
    if site.state == "waiting" then
      local surface = K.surface(site)
      if not surface or not S.kind_allowed(surface, kinds.by_name[site.kind]) then
        S.lose(site)
      elseif all_generated(surface, site) then
        if not site.ready then
          site.ready = game.tick + C.SETTLE_TICKS
        elseif game.tick >= site.ready then
          start_build(L, site, surface)
        end
      elseif game.tick - site.planned > 36000 then
        -- the map generator did not get there in 10 minutes: ask again
        site.planned = game.tick
        surface.request_to_generate_chunks({ x = site.x, y = site.y }, math.ceil(site.half / 32) + 1)
      end
      if site.state == "waiting" then L.wait_pending = true end
    end
  end
end

-- Discovery and awake --------------------------------------------------------------------

function S.caption(site)
  return { "pd-legendary-name." .. site.kind }
end

-- Map tag on the site center. Charting is not instant, so a tag that cannot be placed yet waits
-- in site.tag_wait and is retried by the scan.
local function tag_for(site, force, icon)
  local surface = K.surface(site)
  if not surface then return end
  local old = site.tags[force.index]
  if old and old.valid then old.destroy() end
  site.tags[force.index] = nil
  local tag = nil
  if force.is_chunk_charted(surface, { x = math.floor(site.x / 32), y = math.floor(site.y / 32) }) then
    tag = force.add_chart_tag(surface, {
      position = { site.x, site.y }, icon = { type = "virtual", name = icon },
    })
  end
  site.tag_wait = site.tag_wait or {}
  if tag then
    site.tags[force.index] = tag
    site.tag_wait[force.index] = nil
  else
    force.chart(surface, K.area(site, 32))
    site.tag_wait[force.index] = icon
    storage.legend.tags_pending = true
  end
end

function S.merge_discovery(a, force)
  notes.merge(a, force)
  local b = force.index
  for _, site in pairs(storage.legend and storage.legend.sites or {}) do
    if site.run then
      for _, m in pairs(site.run.members) do
        if m.force == a then m.force = b end
      end
    end
    if site.finish_force == a then site.finish_force = b end
    if site.skyline_until and site.skyline_until[a] then
      site.skyline_until[b] = math.max(site.skyline_until[a],site.skyline_until[b] or 0)
      site.skyline_until[a] = nil
    end
    if site.cargo then
      if site.cargo.force == a then site.cargo.force = b end
      local teams = site.cargo.teams
      if teams[a] then teams[b], teams[a] = true, nil end
    end
    local found, tags, wait = site.found or {}, site.tags or {}, site.tag_wait or {}
    if found[a] then
      -- Legacy discovery flags have no timestamp. Keep the earliest
      -- recorded date if there is one, otherwise retain the flag as is.
      if type(found[b]) ~= "number" or type(found[a]) == "number" and found[a] < found[b] then
        found[b] = found[a]
      end
      found[a] = nil
    end
    if tags[a] or wait[a] then
      local old, dest = tags[a], tags[b]
      tags[a], wait[a] = nil, nil
      if old and old.valid and old.force == force and not (dest and dest.valid) then tags[b] = old
      elseif old and old.valid and old ~= dest then old.destroy() end
      if tags[b] and tags[b].valid then wait[b] = nil
      elseif found[b] and site.state ~= "lost" then
        tag_for(site, force, site.state == "ruined" and "signal-skull" or site.state == "solved" and "signal-unlock" or "signal-lock")
      end
    end
  end
end

local function clear_tags(site)
  site.tag_wait = nil
  local tags = site.tags
  if not tags then return end
  for force_index, tag in pairs(tags) do
    if tag.valid then tag.destroy() end
    tags[force_index] = nil
  end
end

local function retry_tags(L)
  if L.tags_pending == false then return end -- nil: scan once on older maps
  L.tags_pending = false
  for _, site in pairs(L.sites) do
    if site.state == "lost" then
      -- Old saves can contain a tag recreated by this retry after the site was lost.
      if site.tag_wait or (site.tags and next(site.tags)) then clear_tags(site) end
    elseif site.tag_wait and next(site.tag_wait) then
      for force_index, icon in pairs(site.tag_wait) do
        local force = game.forces[force_index]
        if force and force.valid then tag_for(site, force, icon) else site.tag_wait[force_index] = nil end
      end
    end
  end
end

local function discover(site, player)
  local force = player.force
  if site.found[force.index] then return end
  site.found[force.index] = game.tick
  if site.portal and not site.finder then site.finder = player.name end
  local kind = kinds.by_name[site.kind]
  local name, caption, tier = player.name, S.caption(site), { "pd-legendary-tier." .. kind.tier }
  local message = name ~= "" and { "pd-legendary.discovered", name, caption, tier }
    or { "pd-legendary.discovered-anonymous", caption, tier }
  game.print(message, city_audio.notice(site, { 1, 0.75, 0.2 }))
  force.print({ "pd-legendary-lore." .. site.kind }, city_audio.notice(site))
  force.print(site.portal and { "pd-expedition.discover" } or { "pd-legendary-hint." .. site.kind },
    city_audio.notice(site, { 0.6, 0.9, 1 }))
  if C.ferocity().truce then force.print({ "pd-legendary.truce-note" }, city_audio.notice(site)) end
  if not city_audio.discover(site, force, C.DISCOVERY_MARGIN) then
    K.sound(site, "utility/new_objective", { x = site.x, y = site.y })
  end
  tag_for(site, force, site.state == "ruined" and "signal-skull" or site.state == "dormant" and "signal-lock" or "signal-unlock")
  -- Display sites and reconstructions never consume a journal entry.
  if site.portal and site.forced then return end
  storage.found = storage.found or {}
  storage.found[force.index] = storage.found[force.index] or {}
  local key = "legendary/" .. site.kind
  storage.found[force.index][key] = (storage.found[force.index][key] or 0) + 1
  F.found(site, player)
end

S.discover = discover

local function scan(L)
  for _, player in pairs(game.connected_players) do
    local char = player.character
    if char and char.valid and L.index[char.surface_index] then
      local pos = char.position
      local cx, cy = math.floor(pos.x / 32), math.floor(pos.y / 32)
      local per = L.index[char.surface_index]
      local seen = {}
      for dx = -1, 1 do
        for dy = -1, 1 do
          local id = per[chunk_key(cx + dx, cy + dy)]
          if id and not seen[id] then
            seen[id] = true
            local site = L.sites[id]
            if site and (site.state == "dormant" or site.state == "solved" or site.portal and site.state == "ruined") then
              if playing(site) and (not site.run or practice.active(site,player)) and K.inside(site, pos, C.AWAKE_MARGIN) then
                L.awake[id] = game.tick + C.AWAKE_TICKS
              end
              if not site.parent and K.inside(site, pos, C.DISCOVERY_MARGIN) then
                if not site.portal and site.kind == "bazaar" then kinds.by_name.bazaar.reopen(site, K) end
                discover(site, player)
              end
            end
          end
        end
      end
    end
  end
end

-- Flying vehicles (aircraft, spidertrons) pass over walls: the sanctuary throws them out.
local wall_layers
local function flying(vehicle)
  if vehicle.type == "spider-vehicle" then return true end
  if not wall_layers then
    local wall = prototypes.entity["stone-wall"]
    wall_layers = wall and wall.collision_mask.layers or { object = true }
  end
  for layer in pairs(vehicle.prototype.collision_mask.layers) do
    if wall_layers[layer] then return false end
  end
  return true
end

local function push_out(site, p)
  local vehicle = p.vehicle
  if not (vehicle and vehicle.valid and p.inside and flying(vehicle)) then return end
  local rx, ry = p.rx, p.ry
  local margin = site.half + 12
  local target
  if math.abs(rx) > math.abs(ry) then
    target = { x = site.x + (rx >= 0 and margin or -margin), y = vehicle.position.y }
  else
    target = { x = vehicle.position.x, y = site.y + (ry >= 0 and margin or -margin) }
  end
  if not vehicle.teleport(target) then return end
  p.player.print({ "pd-legendary.updraft" }, { color = { 1, 0.5, 0.3 } })
  if not site.replaying and not site.forced then F.player(p.player, "updraft") end
  return true
end

local function tick_site(L, site)
  local kind = kinds.for_site(site)
  local ctx = { tick = game.tick, players = K.players(site), surface = K.surface(site) }
  if not ctx.surface then return end
  if site.run then practice.tick(site,ctx); return end
  if site.parent then
    if #ctx.players == 0 and not site.committed and not (kind.pending and kind.pending(site)) then
      L.awake[site.id] = nil
      if kind.sleep then kind.sleep(site, K) end
      return
    end
    ctx.tick = site.clock
    site.clock = site.clock + C.TICK_INTERVAL
  end
  local moved
  for _, p in ipairs(ctx.players) do
    local id = p.vehicle and p.vehicle.valid and p.vehicle.unit_number
    if not (id and moved and moved[id]) and push_out(site, p) then
      moved = moved or {}
      if id then moved[id] = true end
    end
  end
  -- A pilot and passengers leave together. Do not solve a step or take damage
  -- at the old coordinates after the updraft has already moved them.
  if moved then ctx.players = K.players(site) end
  if kind.tick then kind.tick(site, ctx, K) end
end

-- Outcome --------------------------------------------------------------------------------

-- A victorious party may leave a watched telescope or Minotaur alive.
-- Detach just this site's subscriptions; the later engine notification is inert.
local function retire_watches(site)
  local L = storage.legend
  if site.watches then
    for reg in pairs(site.watches) do L.watch[reg] = nil end
    site.watches = nil
    return
  end
  -- Live watches in a pre-index save have no reverse link. Look up only
  -- the two objectives that may survive a win, never all other sites.
  local key = site.kind == "observatory" and "telescope" or site.kind == "labyrinth" and "minotaur"
  local entity = key and K.get(site, key)
  if entity then
    local reg = script.register_on_object_destroyed(entity)
    if L.watch[reg] and L.watch[reg].site == site.id then L.watch[reg] = nil end
  end
end

function S.solve(site, player)
  if site.state ~= "dormant" or site.portal then return end
  local kind = kinds.for_site(site)
  site.state = "solved"
  site.solved = game.tick
  retire_watches(site)
  storage.legend.awake[site.id] = nil
  K.clear_renders(site)
  if site.parent then
    practice.first(site)
    cargo.pay(site)
    E.outcome(site, kind, player)
    K.say(site, { "pd-expedition.dispatch" })
  else
    local vaults = K.list(site, "vault")
    local count = C.relic_count(site.kind)
    for i, vault in ipairs(vaults) do
      -- Legacy ground sites may have one, two or four surviving vaults.
      loot.fill(site, kind, vault, math.floor(count / #vaults) + (i <= count % #vaults and 1 or 0))
      vault.operable = true
    end
  end
  -- A listener must already see a settled monument, not an unpaid win.
  F.solved(site, player)
  if site.exercise or site.echo_chamber then site.mural_from = #(site.renders or {}) + 1 end
  if kind.solved then kind.solved(site, K) end
  site.finisher, site.finish_force, site.committed = nil, nil, nil
  for _, unit in ipairs(K.list(site, "guardian")) do if unit.valid then unit.die() end end
  local who = player and player.valid and player.name
  local caption = S.caption(site)
  local message = who and who ~= "" and { "pd-legendary.solved", who, caption }
    or { "pd-legendary.solved-anonymous", caption }
  game.print(message, city_audio.notice(site, { 0.4, 1, 0.4 }))
  if not city_audio.finale(site, K) then
    K.sound(site, "utility/research_completed", { x = site.x, y = site.y })
  end
  local home = E.home(site)
  for force_index in pairs(home and home.found or {}) do
    local force = game.forces[force_index]
    if force and home.state ~= "lost" then tag_for(home, force, "signal-unlock") end
  end
end

function S.ruin(site, reason)
  if site.state ~= "dormant" or site.portal then return end
  local kind = kinds.for_site(site)
  site.state = "ruined"
  retire_watches(site)
  storage.legend.awake[site.id] = nil
  F.ruined(site)
  for _, vault in ipairs(K.list(site, "vault")) do vault.destroy() end
  K.clear_renders(site)
  if kind.ruined then kind.ruined(site, K) end
  game.print({ "pd-legendary.ruined", S.caption(site), reason or { "pd-legendary.reason-default" } },
    { color = { 1, 0.4, 0.3 } })
  if site.parent then E.outcome(site, kind) end
  local home = E.home(site)
  for force_index in pairs(home and home.found or {}) do
    local force = game.forces[force_index]
    if force and home.state ~= "lost" then tag_for(home, force, "signal-skull") end
  end
end

function S.lose(site)
  local L = S.state()
  -- a site that never stood may appear again elsewhere
  local unbuilt = site.state == "waiting" or site.state == "building"
  if site.parent then
    local home = L.sites[site.parent]
    if home and home.room == site.id then
      home.unavailable = true
      if unbuilt then
        home.room, home.cargo, home.failed_build = nil, nil, true
      elseif not home.cargo and site.cargo and site.cargo.pending then
        -- A legacy room may be the only endpoint with an outstanding receipt.
        -- Keep the same table at the entrance before removing the interior.
        home.cargo = site.cargo
      end
    end
  end
  if unbuilt and not site.parent and not (site.portal and site.forced) and (L.spawned[site.kind] or 0) > 0
    and (site.reserve_epoch or 0) == (L.reserve_epoch and L.reserve_epoch[site.kind] or 0) then
    L.spawned[site.kind] = L.spawned[site.kind] - 1
  end
  if site.run then practice.lost(site) end
  if site.exercise then site.exercise.initial, site.exercise.positions = nil, nil end
  if site.portal and site.room then
    local hall = L.sites[site.room]
    if hall and hall.parent == site.id and hall.run then practice.lost(hall) end
  end
  site.state, site.replaying = "lost", nil
  site.build, site.watches, site.finisher, site.finish_force, site.committed = nil, nil, nil, nil, nil
  -- Watched entities may outlive their site when only one chunk goes away.
  for reg, watch in pairs(L.watch) do
    if watch.site == site.id then L.watch[reg] = nil end
  end
  L.awake[site.id] = nil
  K.clear_renders(site)
  clear_tags(site)
  local kind = kinds.for_site(site)
  if not site.portal and kind and kind.lost and site.data then kind.lost(site, K) end
  index_site(L, site, false)
  -- Discovery times and identity remain available to the journal. Nothing
  -- ticks a lost encounter again, so release its layout and entity references.
  site.ents, site.lists, site.player_tiles, site.lever_pos, site.data = nil, nil, nil, nil, nil
end

-- Event handlers -------------------------------------------------------------------------

function S.on_tick(event)
  local L = storage.legend
  if not L then return end
  local tick = event.tick
  -- A sleeping legacy room may already have accepted its final input.
  -- Resume just the coda without requiring another visit.
  if not L.finals_checked then
    L.finals_checked = true
    for _, room in pairs(L.sites) do
      if room.parent and room.solved then
        local home = L.sites[room.parent]
        if home and home.state == "lost" then E.keep_victory(home, room) end
      end
      if room.parent and room.state == "solved" and room.echo_chamber and room.replaying then
        if K.surface(room) then practice.adopt(room) end
      elseif room.parent and room.state == "dormant" then
        E.resume_finish(room)
        if room.kind == "hammer" and kinds.by_name.hammer.pending(room) then L.awake[room.id] = tick end
      end
    end
  end
  -- A missing flag in an older save still allows the first sweep to resume construction.
  if L.build_pending ~= false then
    L.build_pending = false
    for _, site in pairs(L.sites) do
      if site.state == "building" then
        build_step(site)
        if site.state == "building" then L.build_pending = true end
      end
    end
  end
  K.process_relevers(L, tick)
  if L.instruments then notes.tick(tick) end
  if tick % C.WAIT_INTERVAL == 0 then check_waiting(L) end
  if tick % C.SCAN_INTERVAL == 0 then
    scan(L)
    retry_tags(L)
  end
  if tick % C.TICK_INTERVAL == 0 then
    for id, until_tick in pairs(L.awake) do
      local site = L.sites[id]
      if not playing(site) then
        L.awake[id] = nil
      elseif tick > until_tick and not site.committed and not (site.kind == "hammer" and kinds.by_name.hammer.pending(site)) then
        L.awake[id] = nil
        local kind = kinds.for_site(site)
        if site.run then practice.sleep(site)
        elseif kind.sleep then kind.sleep(site, K) end
      else
        tick_site(L, site)
      end
    end
  end
end

-- Building inside a sanctuary is undone. Ghosts are removed so robots never come.
local function allowed(site, entity)
  local kind = kinds.for_site(site)
  if not kind.allow_build then return false end
  local name, type = entity.name, entity.type
  if type == "entity-ghost" then
    name, type = entity.ghost_name, entity.ghost_type
  end
  return kind.allow_build(name, type, site, entity) == true
end

function S.on_built(event)
  local entity = event.entity
  if not (entity and entity.valid) then return false end
  local site = E.room(entity.surface_index) or S.site_at(entity.surface_index, entity.position, 0)
  if not S.protected(site) or (site.state == "dormant" and allowed(site, entity)) then return true end
  local player = event.player_index and game.get_player(event.player_index)
  if entity.type == "entity-ghost" or entity.type == "tile-ghost" then
    entity.destroy()
  elseif player and player.valid then
    if not player.mine_entity(entity, true) and entity.valid then entity.order_deconstruction(player.force) end
  else
    entity.order_deconstruction(entity.force)
  end
  if player and player.valid then
    player.create_local_flying_text({ text = { "pd-legendary.no-build" }, position = event.entity.valid and entity.position or player.position, color = { 1, 0.4, 0.3 } })
    if not site.replaying and not site.forced then F.player(player, "refused-build") end
  end
  return false
end

function S.on_built_tile(event)
  local surface = game.get_surface(event.surface_index)
  if not surface or not storage.legend or not storage.legend.index[event.surface_index] then return end
  local revert = {}
  for _, t in pairs(event.tiles) do
    local pos = { x = t.position.x + 0.5, y = t.position.y + 0.5 }
    local site = S.site_at(event.surface_index, pos, 0)
    if S.protected(site or E.room(event.surface_index)) then
      revert[#revert + 1] = { name = t.old_tile.name, position = t.position }
    elseif site and not site.portal and (site.state == "solved" or site.state == "ruined") then
      site.player_tiles = site.player_tiles or {}
      local key = t.position.x .. "," .. t.position.y
      local old = site.player_tiles[key]
      local tile = surface.get_tile(t.position)
      local below = tile.hidden_tile
      local owned = {}
      if tile.name == event.tile.name then
        owned[1] = tile.name
        if below and old then
          -- A replaceable pavement may disappear rather than becoming a layer.
          if type(old) == "table" and below == t.old_tile.name and old[1] == below then
            owned[2] = below
            if type(old) == "table" and old[2] and tile.double_hidden_tile == old[2] then owned[3] = old[2] end
          elseif type(old) == "table" and old[1] == t.old_tile.name and old[2] == below then
            owned[2], owned[3] = below, old[3] == tile.double_hidden_tile and old[3] or nil
          end
        end
      end
      site.player_tiles[key] = owned[1] and owned or nil
    end
  end
  if #revert == 0 then return end
  surface.set_tiles(revert, true, false, true, false)
  local player = event.player_index and game.get_player(event.player_index)
  if not event.item then return end
  local stack = { name = event.item.name, count = #revert, quality = event.quality and event.quality.name }
  local inventory = event.inventory
  if inventory and inventory.valid then
    stack.count = stack.count - inventory.insert(stack)
  elseif player and player.valid then
    stack.count = stack.count - player.insert(stack)
  end
  if stack.count > 0 then
    local robot = event.robot
    local pos = robot and robot.valid and robot.surface_index == event.surface_index and robot.position
      or player and player.valid and player.physical_surface == surface and player.physical_position
      or revert[1].position
    surface.spill_item_stack({ position = pos, stack = stack, allow_belts = false, use_start_position_on_failure = true })
  end
  if player and player.valid then
    player.create_local_flying_text({ text = { "pd-legendary.no-build" }, position = player.position, color = { 1, 0.4, 0.3 } })
  end
end

-- The floor of a legendary ruin is part of it: its tiles cannot be taken up (a labyrinth alone is
-- 16 000 concrete). Tiles laid by players after the victory can be taken up again.
local function tile_products(tile)
  local out = {}
  local props = tile and tile.mineable_properties
  for _, p in pairs(props and props.products or {}) do
    if p.type == "item" and p.name then
      out[#out + 1] = { name = p.name, count = p.amount or p.amount_max or 1 }
    end
  end
  return out
end

function S.on_mined_tile(event)
  local L = storage.legend
  if not (L and L.index[event.surface_index]) then return end
  local surface = game.get_surface(event.surface_index)
  if not surface then return end
  local revert, taken = {}, {}
  for _, t in pairs(event.tiles) do
    local pos = { x = t.position.x + 0.5, y = t.position.y + 0.5 }
    local site = S.site_at(event.surface_index, pos, 0)
    if site and not site.portal and site.state ~= "lost" and site.state ~= "waiting" then
      local key = t.position.x .. "," .. t.position.y
      local owned = site.player_tiles and site.player_tiles[key]
      if (site.state == "solved" or site.state == "ruined") and
        (owned == true or (type(owned) == "table" and owned[1] == t.old_tile.name)) then
        -- A legacy boolean authorizes only the one observed top, never the tile beneath it.
        local tile = surface.get_tile(t.position)
        site.player_tiles[key] = type(owned) == "table" and owned[2] == tile.name and
          {tile.name, owned[3] == tile.hidden_tile and owned[3] or nil} or nil
      else
        if site.player_tiles then site.player_tiles[key] = nil end
        revert[#revert + 1] = { name = t.old_tile.name, position = t.position }
        for _, p in ipairs(tile_products(t.old_tile)) do taken[p.name] = (taken[p.name] or 0) + p.count end
      end
    end
  end
  if #revert == 0 then return end
  surface.set_tiles(revert, true, false, true, false)
  local player = event.player_index and game.get_player(event.player_index)
  local inventory
  if player and player.valid then
    inventory = player.get_main_inventory()
    player.create_local_flying_text({ text = { "pd-legendary.no-mine-tiles" }, position = player.position, color = { 1, 0.4, 0.3 } })
    local room = E.room(event.surface_index)
    if not (room and (room.replaying or room.forced)) then F.player(player, "floor") end
  elseif event.robot and event.robot.valid then
    inventory = event.robot.get_inventory(defines.inventory.robot_cargo)
  end
  if inventory then
    for name, count in pairs(taken) do
      if prototypes.item[name] then inventory.remove({ name = name, count = count }) end
    end
  end
end

-- Levers are mined by hand; robots never get them.
function S.on_marked_for_deconstruction(event)
  local entity = event.entity
  if entity and entity.valid and entity.name == "pd-legend-lever" then
    entity.cancel_deconstruction(entity.force)
  end
end

function S.on_mined(event)
  local entity = event.entity
  if not (entity and entity.valid and entity.name == "pd-legend-lever") then return end
  local site = S.site_at(entity.surface_index, entity.position, 0)
  if not playing(site) or site.run or site.committed then return end
  local kind = kinds.for_site(site)
  local key
  for k, e in pairs(site.ents or {}) do
    if e.valid and e == entity then key = k break end
  end
  if not (key and kind.lever) then return end
  local player = event.player_index and game.get_player(event.player_index)
  -- Reach bonuses, robots and remote view must not operate a switch across a
  -- locked bulkhead or let a player ignore the entire approach to a mortar.
  if site.parent and not (player and player.character and player.character.valid
      and player.controller_type == defines.controllers.character and not player.physical_vehicle
      and player.physical_surface_index == site.surface and K.dist(player.physical_position, entity.position) <= 5) then
    K.relever(site, key, K.rel(site, entity.position))
    if player then player.print({ "pd-expedition.closer" }) end
    return
  end
  kind.lever(site, key, player, entity, K)
end

---Register an entity of a site: kind.destroyed(site, tag, unit_number) runs when it is gone.
function S.watch(site, entity, tag)
  local L = S.state()
  if not (entity and entity.valid) then return end
  local reg = script.register_on_object_destroyed(entity)
  L.watch[reg] = { site = site.id, tag = tag }
  site.watches = site.watches or {}
  site.watches[reg] = true
end

function S.on_object_destroyed(event)
  local L = storage.legend
  local w = L and L.watch[event.registration_number]
  if not w then return end
  L.watch[event.registration_number] = nil
  local site = L.sites[w.site]
  if site and site.watches then site.watches[event.registration_number] = nil end
  if not (site and site.state == "dormant") then return end
  local kind = kinds.for_site(site)
  if kind.destroyed then kind.destroyed(site, w.tag, event.useful_id, K) end
end

function S.on_player_changed_position(event, player)
  local L = storage.legend
  if not L then return end
  player = player or game.get_player(event.player_index)
  local char = player and player.character
  if not (char and char.valid and L.index[char.surface_index]) then return end
  local pos = char.position
  local site = S.site_at(char.surface_index, pos, 2)
  if not playing(site) or site.committed then return end
  local kind = kinds.for_site(site)
  if kind.step then
    local row = {
      player = player, char = char, pos = pos, rx = pos.x - site.x, ry = pos.y - site.y,
      inside = K.inside(site, pos, 0), vehicle = player.physical_vehicle,
    }
    if site.run then practice.step(site,row) else kind.step(site,row,K) end
  end
end

function S.on_chunk_deleted(event)
  notes.remove(event.surface_index, event.positions)
  local L = storage.legend
  if not L then return end
  for _, site in pairs(L.sites) do
    if site.surface == event.surface_index and site.state ~= "lost" then
      for _, pos in pairs(event.positions) do
        local c = site.chunks
        if pos.x >= c[1] and pos.x <= c[3] and pos.y >= c[2] and pos.y <= c[4] then
          S.lose(site)
          break
        end
      end
    end
  end
end

---Chunk rectangles {x1, y1, x2, y2} of the sites of the surface that are not lost.
function S.chunk_rects(surface_index)
  local out = {}
  local L = storage.legend
  if not L then return out end
  for _, site in pairs(L.sites) do
    if site.surface == surface_index and site.state ~= "lost" and site.chunks then
      local c = site.chunks
      out[#out + 1] = { c[1], c[2], c[3], c[4] }
    end
  end
  return out
end

function S.on_surface_removed(surface_index)
  notes.remove(surface_index)
  local L = storage.legend
  if not L then return end
  for id, site in pairs(L.sites) do
    if site.surface == surface_index then
      if site.state ~= "lost" then S.lose(site) end
      -- An older save may still have the sole victory date on this room,
      -- even if its own chunk was already removed before the surface.
      if site.parent then E.keep_victory(L.sites[site.parent], site) end
      -- A surviving room still needs its return target; a surviving monument
      -- retains its receipt, even if a different mod removed the whole room.
      if not (site.portal and (site.room or site.solved or cargo.owed(site))) then L.sites[id] = nil end
      L.awake[id] = nil
    end
  end
  L.index[surface_index] = nil
  if L.rooms then L.rooms[surface_index] = nil end
end

-- Forces ---------------------------------------------------------------------------------

function S.setup_force()
  local legend = game.forces[C.FORCE] or game.create_force(C.FORCE)
  local truce = C.ferocity().truce
  for _, force in pairs(game.forces) do
    if force ~= legend then
      if force.ai_controllable or force.name == C.RUINS_FORCE or force.name == "neutral" then
        force.set_friend(legend, true)
        legend.set_friend(force, true)
      else
        force.set_friend(legend, false)
        legend.set_friend(force, false)
        force.set_cease_fire(legend, truce)
        legend.set_cease_fire(force, truce)
      end
    end
  end
  return legend
end

-- Statistics and debugging ---------------------------------------------------------------

function S.collection()
  local eligible = {}
  for name in pairs(C.SURFACES) do
    local surface = game.surfaces[name]
    if surface then
      local with_fauna = enemy_mode.enabled(surface)
      for _, kind in ipairs(kinds.list) do
        if with_fauna or without_fauna(kind) then eligible[kind.name] = kind.tier end
      end
    end
  end
  return eligible
end

function S.found_count(found_force, eligible)
  local n = 0
  for name in pairs(eligible) do
    if found_force["legendary/" .. name] then n = n + 1 end
  end
  return n
end

---Places a legendary site of `name` around the chunk at `position` (for admins and tests).
function S.force_spawn(surface, position, name)
  local kind = kinds.by_name[name]
  if not kind then return nil end
  return S.plan(surface, { x = math.floor(position.x / 32), y = math.floor(position.y / 32) }, kind, true)
end

return S

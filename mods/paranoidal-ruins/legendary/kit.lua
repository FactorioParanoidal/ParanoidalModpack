-- Shared runtime helpers of legendary ruins: positions, players, effects, entities, messages.
local C = require("legendary.config")
local enemy_mode = require("scripts.enemy-mode")
local city_audio = require("scripts.city-audio")

local K = {}

-- Positions ------------------------------------------------------------------------------

function K.abs(site, rx, ry) return { x = site.x + rx, y = site.y + ry } end

function K.rel(site, pos) return pos.x - site.x, pos.y - site.y end

function K.surface(site) return game.get_surface(site.surface) end

function K.area(site, margin)
  margin = margin or 0
  return {
    { site.x - site.half - margin, site.y - site.half - margin },
    { site.x + site.half + margin, site.y + site.half + margin },
  }
end

function K.inside(site, pos, margin)
  margin = margin or 0
  return math.abs(pos.x - site.x) <= site.half + margin and math.abs(pos.y - site.y) <= site.half + margin
end

function K.dist(a, b) return math.sqrt((a.x - b.x) ^ 2 + (a.y - b.y) ^ 2) end

---Only the names that exist as entity prototypes (search filters reject unknown names).
function K.names(list)
  local out = {}
  for _, name in ipairs(list) do
    if prototypes.entity[name] then out[#out + 1] = name end
  end
  return out
end

-- Players --------------------------------------------------------------------------------

---Players with a character near the site: {player, char, pos, rx, ry, inside, vehicle}.
function K.players(site, margin)
  local out = {}
  for _, player in pairs(game.connected_players) do
    local char = player.character
    if char and char.valid and char.surface_index == site.surface then
      local pos = char.position
      if K.inside(site, pos, margin or C.AWAKE_MARGIN) then
        local rx, ry = pos.x - site.x, pos.y - site.y
        out[#out + 1] = {
          player = player, char = char, pos = pos, rx = rx, ry = ry,
          inside = K.inside(site, pos, 0), vehicle = player.physical_vehicle,
        }
      end
    end
  end
  return out
end

function K.say(site, message, margin)
  local options = city_audio.notice(site)
  for _, p in ipairs(K.players(site, margin or (C.AWAKE_MARGIN + 64))) do p.player.print(message, options) end
end

function K.float(site, pos, text, color)
  for _, p in ipairs(K.players(site, C.AWAKE_MARGIN)) do
    if p.player.surface_index == site.surface then
      p.player.create_local_flying_text({ text = text, position = pos, color = color, time_to_live = 120 })
    end
  end
end

-- Damage and effects ---------------------------------------------------------------------

---Scripted damage to an entity of a player force, scaled by the ferocity setting.
function K.damage(entity, amount, kind)
  if not (entity and entity.valid and entity.health) then return end
  local scaled = amount * C.ferocity().damage
  if scaled <= 0 then return end
  entity.damage(scaled, C.FORCE, kind or "physical")
end

local PLAYER_TARGETS = { "character", "car", "spider-vehicle" }

---Damages characters and vehicles of player forces in a radius.
function K.hurt(site, pos, radius, amount, kind)
  local surface = K.surface(site)
  if not surface then return end
  local legend = game.forces[C.FORCE]
  for _, e in pairs(surface.find_entities_filtered({ position = pos, radius = radius, type = PLAYER_TARGETS })) do
    if e.valid and legend and legend.is_enemy(e.force) then K.damage(e, amount, kind) end
  end
end

function K.effect(site, name, pos, target)
  local surface = K.surface(site)
  if surface and prototypes.entity[name] then
    surface.create_entity({ name = name, position = pos, target = target, force = C.FORCE })
  end
end

function K.explode(site, pos, radius, amount, name)
  K.effect(site, name or "big-explosion", pos)
  if amount and amount > 0 then K.hurt(site, pos, radius or 3, amount, "explosion") end
end

---A blocked-by-walls projectile of the guardians.
function K.bolt(site, from, to, speed)
  local name = C.ferocity().bolt
  local surface = K.surface(site)
  if not (name and surface and prototypes.entity[name]) then return end
  surface.create_entity({
    name = name, position = from, target = to, speed = speed or 0.7, max_range = 64, force = C.FORCE,
  })
end

function K.flame(site, pos)
  if C.ferocity().truce then return end
  K.effect(site, "fire-flame", pos)
end

function K.cloud(site, pos, name)
  if C.ferocity().truce then return end
  K.effect(site, name or "poison-cloud", pos)
end

---Sticker (slowdown, stun, burning) on a character.
function K.stick(site, entity, name)
  if C.ferocity().truce or not (entity and entity.valid) then return end
  local surface = K.surface(site)
  if surface and prototypes.entity[name] then
    surface.create_entity({ name = name, position = entity.position, target = entity, force = C.FORCE })
  end
end

function K.sound(site, path, pos)
  local surface = K.surface(site)
  if surface and helpers.is_valid_sound_path(path) then
    surface.play_sound({ path = path, position = pos })
  end
end

-- Rendering ------------------------------------------------------------------------------

local function keep(site, object, persistent)
  if persistent and object then
    site.renders = site.renders or {}
    site.renders[#site.renders + 1] = object
  end
  return object
end

K.keep = keep

-- A scene owns the contents of one small HUD strip. Reuse its controls instead
-- of rebuilding the player's frame or stealing focus at every phase change.
function K.station(flow, status, action, caption, tooltip)
  local hint = flow.hint or flow.add({ type = "label", name = "hint", style = "caption_label" })
  hint.caption = status or ""
  hint.visible = status ~= nil
  hint.tooltip = tooltip or ""
  local key = flow.key
  if action then
    key = key or flow.add({ type = "button", name = "key" })
    key.caption, key.tags = caption, { pd_expedition = "act:" .. action }
    key.tooltip = tooltip or ""
  end
  if key then key.visible = not not action end
end

function K.line(site, from, to, color, ttl, width, dash)
  return keep(site, rendering.draw_line({
    surface = site.surface, from = from, to = to, color = color or { 1, 0.1, 0.1, 0.7 },
    width = width or 2, time_to_live = ttl, dash_length = dash, gap_length = dash,
  }), site.training and ttl)
end

function K.circle(site, pos, radius, color, ttl, filled, persistent)
  return keep(site, rendering.draw_circle({
    surface = site.surface, target = pos, radius = radius, color = color or { 1, 0.2, 0.1, 0.35 },
    filled = filled ~= false, width = 3, time_to_live = ttl, draw_on_ground = true,
  }), persistent or site.training and ttl)
end

function K.text(site, pos, text, color, scale, ttl, persistent)
  return keep(site, rendering.draw_text({
    surface = site.surface, target = pos, text = text, color = color or { 1, 0.85, 0.3 },
    scale = scale or 1.5, time_to_live = ttl, alignment = "center", vertical_alignment = "middle",
    use_rich_text = true,
  }), persistent or site.training and ttl)
end

function K.ground_text(site, pos, text, color, scale, persistent)
  return keep(site, rendering.draw_text({
    surface = site.surface, target = pos, text = text, color = color or { 1, 1, 1 },
    scale = scale or 1, alignment = "center", vertical_alignment = "middle", draw_on_ground = true,
  }), persistent)
end

function K.arc(site, pos, r, start, angle, color, ttl)
  return rendering.draw_arc({
    surface = site.surface, target = pos, min_radius = 0.5, max_radius = r, start_angle = start,
    angle = angle, color = color or { 1, 1, 0.6, 0.25 }, time_to_live = ttl, draw_on_ground = true,
  })
end

---Local triangle strip facing east. The render object supplies the translation
---and rotation, so sweeping beams do not need new vertices every update.
function K.cone_vertices(r, half)
  local v = {}
  for i = 0, 4 do
    local t = half * (i / 2 - 1)
    if i > 0 then v[#v + 1] = { x = 0, y = 0 } end
    v[#v + 1] = { x = math.cos(t) * r, y = math.sin(t) * r }
  end
  return v
end

function K.cone(site, pos, r, a, half, color)
  return keep(site, rendering.draw_polygon({
    surface = site.surface, target = pos, vertices = K.cone_vertices(r, half), orientation = a / (2 * math.pi),
    color = color or { 1, 1, 0.55, 0.2 }, draw_on_ground = true,
  }), true)
end

function K.light(site, pos, scale, color, persistent)
  return keep(site, rendering.draw_light({
    surface = site.surface, target = pos, sprite = "utility/light_medium", scale = scale or 2,
    intensity = 0.8, color = color or { 1, 0.8, 0.4 },
  }), persistent)
end

function K.clear_renders(site)
  for _, object in pairs(site.renders or {}) do
    if object.valid then object.destroy() end
  end
  site.renders = nil
end

-- Entities -------------------------------------------------------------------------------

---Applies plan flags to a created entity.
function K.flags(entity, entry)
  if not entity.valid then return end
  if entry.invincible then entity.destructible = false end
  if entry.locked then entity.minable_flag = false end
  if entry.sealed then entity.operable = false end
  if entry.fixed and entity.rotatable then entity.rotatable = false end
  if entry.health and entity.health then entity.health = entity.max_health * entry.health end
end

local FORCES = { legend = C.FORCE, neutral = "neutral", enemy = "enemy" }

function K.force_name(entry)
  return FORCES[entry.force or "legend"] or entry.force
end

---Creates an entity from a plan entry (relative position) and records keys. Returns the entity.
function K.create(site, surface, entry)
  local prototype = prototypes.entity[entry.name]
  if not prototype or (enemy_mode.is_fauna(prototype) and not enemy_mode.enabled(surface)) then return nil end
  local quality = entry.quality
  if quality and not prototypes.quality[quality] then quality = nil end
  local params = {
    name = entry.name, position = { site.x + entry.x, site.y + entry.y },
    direction = entry.dir and defines.direction[entry.dir] or nil,
    force = K.force_name(entry), quality = quality, raise_built = false,
    create_build_effect_smoke = false, move_stuck_players = not site.parent,
  }
  if entry.recipe then params.recipe = entry.recipe end
  if entry.amount then params.amount = entry.amount end
  local entity = surface.create_entity(params)
  if not (entity and entity.valid) then return nil end
  K.flags(entity, entry)
  if entry.items then
    for name, count in pairs(entry.items) do
      if prototypes.item[name] and count > 0 then entity.insert({ name = name, count = count }) end
    end
  end
  if entry.fluids then
    for name, amount in pairs(entry.fluids) do
      if prototypes.fluid[name] then entity.insert_fluid({ name = name, amount = amount }) end
    end
  end
  if entry.key then
    site.ents = site.ents or {}
    site.ents[entry.key] = entity
    if entry.name == "pd-legend-lever" then
      -- where the lever really stands (the layout may have moved it): it comes back there
      site.lever_pos = site.lever_pos or {}
      site.lever_pos[entry.key] = { entry.x, entry.y }
    end
  end
  if entry.list then
    site.lists = site.lists or {}
    local list = site.lists[entry.list] or {}
    list[#list + 1] = entity
    site.lists[entry.list] = list
  end
  if entry.label then K.text(site, { x = entity.position.x, y = entity.position.y - 1.6 }, entry.label, nil, 1, nil, true) end
  return entity
end

---Creates an entity at runtime at a relative position with plan-like options.
function K.place(site, name, rx, ry, opts)
  local surface = K.surface(site)
  if not surface then return nil end
  local entry = { name = name, x = rx, y = ry }
  for k, v in pairs(opts or {}) do entry[k] = v end
  return K.create(site, surface, entry)
end

-- A finish already earned, with a short physical coda still to play. Keep
-- the original crew/teams closed even if the actor disconnects or is removed.
function K.commit_finish(site, player)
  if site.state ~= "dormant" or site.committed then return end
  site.committed, site.finisher = true, player
  site.finish_force = player and player.force.index
  storage.legend.awake[site.id] = game.tick + C.AWAKE_TICKS
end

---Re-creates a lever after it was mined (next tick: the mined one is still there during the event).
function K.relever(site, key, rx, ry, delay)
  local L = storage.legend
  L.respawns = L.respawns or {}
  local at = game.tick + (delay or 1)
  L.respawns[#L.respawns + 1] = { site = site.id, key = key, x = rx, y = ry, at = at }
  if #L.respawns == 1 or (L.next_respawn and at < L.next_respawn) then L.next_respawn = at end
end

function K.process_relevers(L, tick)
  local list = L.respawns
  if not list or #list == 0 or (L.next_respawn and tick < L.next_respawn) then return end
  local earliest
  for i = #list, 1, -1 do
    local r = list[i]
    if tick >= r.at then
      local site = L.sites[r.site]
      local retry = false
      if site and site.state == "dormant" and not K.get(site, r.key) then
        local at = site.lever_pos and site.lever_pos[r.key]
        local x, y = at and at[1] or r.x, at and at[2] or r.y
        -- The plateau permits player buildings. Neither displace an old one
        -- nor restore a second control during a ritual or radar rebuild.
        if site.kind == "observatory" and r.key == "attune" then
          if not site.data.ritual and not site.data.rebuild_at and K.get(site, "telescope") then
            retry = not K.surface(site).can_place_entity({name="pd-legend-lever", position=K.abs(site,x,y), force="neutral"})
              or not K.place(site, "pd-legend-lever", x, y, {force="neutral", key=r.key, invincible=true})
            if retry then K.circle(site, K.abs(site,x,y), 1.4, {1,0.5,0.1}, 60, false) end
          end
        else
          retry = not K.place(site, "pd-legend-lever", x, y, {force="neutral", key=r.key, invincible=true})
        end
      end
      if retry then r.at = tick + 60 else table.remove(list, i) end
    end
    if r.at > tick and (not earliest or r.at < earliest) then earliest = r.at end
  end
  L.next_respawn = earliest
end

function K.get(site, key)
  local e = site.ents and site.ents[key]
  if e and e.valid then return e end
  return nil
end

---Valid entities of a list (invalid ones are dropped).
function K.list(site, key)
  local list = site.lists and site.lists[key]
  if not list then return {} end
  local n = 0
  for i, e in ipairs(list) do
    if e.valid then
      n = n + 1
      if n ~= i then list[n] = e end
    end
  end
  for i = #list, n + 1, -1 do list[i] = nil end
  return list
end

function K.destroy_list(site, key)
  for _, e in ipairs(K.list(site, key)) do if e.valid then e.destroy() end end
  if site.lists then site.lists[key] = nil end
end

---Guardian unit; quality raises its health (+30% per quality level).
function K.spawn(site, name, pos, quality, force)
  local surface = K.surface(site)
  local prototype = prototypes.entity[name]
  if not (surface and prototype) or (enemy_mode.is_fauna(prototype) and not enemy_mode.enabled(surface)) then return nil end
  local at = surface.find_non_colliding_position(name, pos, 6, 0.5) or pos
  if quality and not prototypes.quality[quality] then quality = nil end
  return surface.create_entity({ name = name, position = at, force = force or C.FORCE, quality = quality })
end

function K.command(unit, command)
  if unit and unit.valid and unit.commandable then
    unit.commandable.set_command(command)
  end
end

function K.attack(unit, target, distraction)
  if not (target and target.valid and unit and unit.valid and target.surface_index == unit.surface_index) then return end
  K.command(unit, { type = defines.command.attack, target = target, distraction = distraction or defines.distraction.by_enemy })
end

function K.go(unit, pos, distraction)
  K.command(unit, { type = defines.command.go_to_location, destination = pos, radius = 2,
    distraction = distraction or defines.distraction.none })
end

function K.wander(unit, radius)
  K.command(unit, { type = defines.command.wander, radius = radius or 8, distraction = defines.distraction.by_enemy })
end

---Line of sight on the site's wall grid (site.data.walls: set of "x,y" relative tiles).
function K.blocked(site, rx1, ry1, rx2, ry2)
  local walls = site.data and site.data.walls
  if not walls then return false end
  local sx, sy = math.floor(rx1), math.floor(ry1)
  local ex, ey = math.floor(rx2), math.floor(ry2)
  local steps = math.ceil(math.max(math.abs(rx2 - rx1), math.abs(ry2 - ry1)) * 3)
  for i = 1, steps - 1 do
    local t = i / steps
    local x = math.floor(rx1 + (rx2 - rx1) * t)
    local y = math.floor(ry1 + (ry2 - ry1) * t)
    if not (x == sx and y == sy) and not (x == ex and y == ey) and walls[x .. "," .. y] then return true end
  end
  return false
end

-- Plain material or tool prices only. Plan against live slots, then debit
-- those exact slots synchronously. An incomplete price changes nothing, and
-- an item of a different grade cannot be removed by a name-only operation.
function K.debit(inv, price, any_quality, preview)
  local missing, need, selected = 0, {}, {}
  for _, row in ipairs(price) do
    need[row[1]] = (need[row[1]] or 0) + row[2]
    missing = missing + row[2]
  end
  for i = 1, #inv do
    local stack = inv[i]
    local left = stack.valid_for_read and need[stack.name]
    if left and left > 0 and (any_quality or stack.quality.name == "normal") then
      local count = math.min(left, stack.count)
      if not preview then selected[#selected + 1] = { slot = i, count = count } end
      need[stack.name], missing = left - count, missing - count
      if missing == 0 then break end
    end
  end
  if missing > 0 then return false, missing end
  -- Descending order is safe even when clearing a slot compacts an inventory.
  for n = #selected, 1, -1 do
    local row = selected[n]
    local stack = inv[row.slot]
    if stack.count == row.count then stack.clear() else stack.count = stack.count - row.count end
  end
  return true, 0
end

-- Timers ---------------------------------------------------------------------------------

-- Private hall clocks run only in the presence of a participant. World ruins
-- and old save data continue to use absolute deadlines. GUI, respawns and
-- entity lifetimes belong to the simulation, not the puzzle clock.
function K.now(site) return site.clock or game.tick end

---Ticks scaled by the ferocity (harsh/truce give more time).
function K.ticks(seconds) return math.floor(seconds * 60 * C.ferocity().time) end

function K.clock(ticks)
  local s = math.max(0, math.ceil(ticks / 60))
  return string.format("%d:%02d", math.floor(s / 60), s % 60)
end

return K

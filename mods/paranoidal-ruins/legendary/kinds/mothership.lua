-- The Mothership: the wreck of the colony ship this world never heard of. Eight compartments behind
-- bulkheads; red, blue and yellow doors open only with the access codes from the terminals of other
-- compartments. Fires burn, broken conduits stun with sparks, the surviving crew shoot strangers.
-- The bridge in the bow holds the ship's last cargo.
local C = require("legendary.config")

local KIND = { name = "mothership", tier = "citadel", size = 128, weight = 1, relic = "pd-relic-rescue-beacon" }

local XS = { { -58, -31 }, { -29, -3 }, { -1, 25 }, { 27, 57 } }   -- room x ranges (columns 0..3)
local YS = { { -28, -1 }, { 1, 27 } }                               -- room y ranges (rows 0..1)
local BULK_X = { -30, -2, 26 }
local DOORS = {
  -- {col1, row1, col2, row2, color}
  { 0, 1, 0, 0, "open" }, { 0, 1, 1, 1, "red" }, { 1, 1, 1, 0, "open" }, { 1, 0, 2, 0, "blue" },
  { 2, 0, 2, 1, "open" }, { 2, 1, 3, 1, "open" }, { 2, 0, 3, 0, "yellow" },
}
local COLORS = { red = { 1, 0.2, 0.2 }, blue = { 0.3, 0.5, 1 }, yellow = { 1, 0.9, 0.2 } }

local ORDER = { "red", "blue", "yellow" }
local function msg(key, ...) return { "pd-hall.ship-" .. key, ... } end

function KIND.brief(room)
  local old = room and room.data and not room.data.pods and room.state ~= "waiting"
  return { old and "pd-expedition-goal.mothership" or "pd-expedition-goal.ship-pods" }
end

local function room_center(c, r)
  return math.floor((XS[c + 1][1] + XS[c + 1][2]) / 2), math.floor((YS[r + 1][1] + YS[r + 1][2]) / 2)
end

function KIND.layout(plan, site)
  local rng, d = plan.rng, site.data
  local dirt = { "dirt-5", "dirt-6", "red-desert-1" }
  plan:fill(function() return rng.pick(dirt) end, -64, -64, 63, 63)
  plan:fill(function(x, y) return ((x + y) % 2 == 0) and "lab-dark-1" or "lab-dark-2" end, -59, -29, 58, 28)
  -- hull with a breach in the stern (west, lower deck)
  plan:wall_ring(-60, -30, 59, 29, { { -60, 12 }, { -60, 13 }, { -60, 14 } })
  -- Lay out openings first. Each bulkhead tile is planned once, and an
  -- open passage is kept free of wrecks without creating a wall there.
  local holes = {}
  d.doors = {}
  local function door_tiles(c1, r1, c2, r2)
    local tiles = {}
    if r1 == r2 then
      local x = BULK_X[math.max(c1, c2)]
      local _, cy = room_center(c1, r1)
      for y = cy - 1, cy + 1 do tiles[#tiles + 1] = { x, y } end
    else
      local cx = room_center(c1, r1)
      for x = cx - 1, cx + 1 do tiles[#tiles + 1] = { x, 0 } end
    end
    return tiles
  end
  for _, door in ipairs(DOORS) do
    local tiles = door_tiles(door[1], door[2], door[3], door[4])
    local color = door[5]
    for _, t in ipairs(tiles) do holes[t[1] .. "," .. t[2]] = color end
    if color ~= "open" then
      d.doors[#d.doors + 1] = { tiles = tiles, color = color }
      plan:fill(color .. "-refined-concrete", tiles[1][1], tiles[1][2], tiles[3][1], tiles[3][2])
    end
  end
  local function bulkhead(x, y)
    local color = holes[x .. "," .. y]
    if color == "open" then plan:reserve(x, y, x, y)
    else plan:wall(x, y, C.WALL, color and "door-" .. color) end
  end
  for _, x in ipairs(BULK_X) do for y = -29, 28 do bulkhead(x, y) end end
  for x = -59, 58 do if not plan:occupied(x, 0) then bulkhead(x, 0) end end
  -- terminals: red before the red door, blue after red and before blue, yellow after blue
  local spots = {
    red = { { 0, 0 } },
    blue = { { 1, 1 }, { 1, 0 } },
    yellow = { { 2, 0 }, { 2, 1 }, { 3, 1 } },
  }
  d.keys = {}
  -- Each bulkhead powers a lifeboat one section behind the current terminal.
  -- Reuse the freed terminal tile; no new collision or mandatory detour.
  if site.parent then d.pods = { red = { x = -58.5, y = 13.5 } } end
  for color, list in pairs(spots) do
    local room = list[rng.next(1, #list)]
    local cx, cy = room_center(room[1], room[2])
    local terminal = plan:lever("terminal-" .. color, cx + rng.next(-6, 6), cy + rng.next(-6, 6))
    if terminal and d.pods and color ~= "yellow" then
      d.pods[color == "red" and "blue" or "yellow"] = { x = terminal.x, y = terminal.y }
    end
  end
  -- the bridge (before the wreckage, so nothing takes its place)
  plan:fill("refined-concrete", 40, -24, 54, -6)
  plan:vault(46, -16)
  plan:vault(49, -16)
  -- hazards: fires and sparking conduits in random rooms, crew
  d.fires, d.sparks = {}, {}
  for c = 0, 3 do
    for r = 0, 1 do
      local cx, cy = room_center(c, r)
      if rng.chance(0.5) then d.fires[#d.fires + 1] = { cx + rng.next(-8, 8), cy + rng.next(-8, 8) } end
      if rng.chance(0.5) then d.sparks[#d.sparks + 1] = { cx + rng.next(-8, 8), cy + rng.next(-8, 8) } end
      if not (c == 0 and r == 1) then
        for _ = 1, rng.next(1, 3) do
          local x, y = cx + rng.next(-9, 9), cy + rng.next(-9, 9)
          plan:at(rng.pick({ "bm_fake_human_pistol_gunner_3", "bm_fake_human_laser_3", "bm_fake_human_melee_4" }), x + 0.5, y + 0.5,
            { force = "legend", list = "guardian", quality = C.boss_tier(3) })
        end
      end
      plan:scatter({ "crash-site-spaceship-wreck-medium-1", "crash-site-spaceship-wreck-medium-2" }, 3,
        { force = "neutral", invincible = true, locked = true, sealed = true }, { cx - 10, cy - 10, cx + 10, cy + 10 })
    end
  end
end

function KIND.built(site, K)
  local d = site.data
  for _, door in ipairs(d.doors) do
    if door.color ~= "open" then
      local t = door.tiles[2]
      local label = K.text(site, K.abs(site, t[1] + 0.5, t[2] - 1.5), { "pd-legendary-mothership.door-" .. door.color }, COLORS[door.color], 1, nil, true)
      if site.parent then door.label = label end
    end
  end
  for color in pairs(COLORS) do
    local e = K.get(site, "terminal-" .. color)
    if e then
      K.circle(site, e.position, 1.2, { COLORS[color][1], COLORS[color][2], COLORS[color][3], 0.5 }, nil, true, true)
      local label = K.text(site, { e.position.x, e.position.y - 2 }, { "pd-legendary-mothership.door-" .. color }, COLORS[color], 1, nil, true)
      if site.parent then
        d.terminals = d.terminals or {}
        d.terminals[color] = label
      end
    end
  end
  K.text(site, K.abs(site, -61, 13), { "pd-legendary-mothership.sign" }, { 0.8, 0.9, 1 }, 1.4, nil, true)
end

local function indicate(site, color, status, K, terminal)
  local d = site.data
  for _, door in ipairs(d.doors) do
    if door.color == color then
      local t = door.tiles[2]
      local pos = K.abs(site, t[1] + 0.5, t[2] + 0.5)
      local caption = msg(status, { "pd-legendary-mothership.door-" .. color })
      if door.label and door.label.valid then door.label.text = caption
      else door.label = K.text(site, { pos.x, pos.y - 2 }, caption, COLORS[color], 1, nil, true) end
      if terminal then K.line(site, terminal.position, pos, COLORS[color], 180, 3, 0.6) end
      break
    end
  end
  if terminal then
    local label = d.terminals and d.terminals[color]
    if label and label.valid then label.destroy() end
    return
  end
  local pod = d.pods and d.pods[color]
  if not pod or pod.live then return end
  pod.live = true
  local pos = K.abs(site, pod.x, pod.y)
  K.circle(site, pos, 2, COLORS[color], nil, false, true)
  pod.label = K.text(site, { pos.x, pos.y - 2 }, msg("sos-" .. color), COLORS[color], 1, nil, true)
  K.say(site, msg("back-" .. color))
end

local function rescue_at(site, player, K)
  local d = site.data
  for _, color in ipairs(ORDER) do
    local pod = d.pods and d.pods[color]
    if pod and pod.live and not pod.saved and K.dist(player.physical_position, K.abs(site, pod.x, pod.y)) <= 2 then
      return color, pod
    end
  end
end

local function bridge(site, x, y)
  if x < 40 or x >= 55 or y < -24 or y >= -5 then return false end
  if not site.parent then return true end
  local d = site.data
  for _, color in ipairs(ORDER) do
    if not d.keys[color] or d.opening and d.opening[color] then return false end
  end
  for _, color in ipairs(ORDER) do
    local pod = d.pods and d.pods[color]
    if pod and pod.live and not pod.saved then return true, "finish-" .. (d.saved or 0) end
  end
  return true
end

local function finish(site, player, K)
  local d = site.data
  if site.parent and d.pods then site.result = msg("result", d.saved or 0) end
  K.solve(site, player)
end

function KIND.action(site, player, action, K)
  if site.state ~= "dormant" or player.physical_surface_index ~= site.surface then return end
  local on_bridge, confirm = bridge(site, K.rel(site, player.physical_position))
  if on_bridge then
    -- An SOS answered between display and click changes the confirmation.
    if confirm and action == confirm then finish(site, player, K) end
    return
  end
  local color, pod = rescue_at(site, player, K)
  if not pod or action ~= "evacuate-" .. color then return end
  pod.saved = true
  site.data.saved = (site.data.saved or 0) + 1
  if pod.label and pod.label.valid then pod.label.text = msg("safe") end
  K.say(site, msg("rescued", site.data.saved))
  -- The last rescue can close the manifest for a waiting bridge crew;
  -- no need to step off the bridge and back on.
  for _, p in ipairs(K.players(site, 0)) do
    local waiting, pending = bridge(site, p.rx, p.ry)
    if waiting and not pending then finish(site, p.player, K); break end
  end
end

-- Evacuation trips the emergency cut-out in the column beyond this door.
local function isolated(d, x)
  if not d.pods or x < -29 then return false end
  local pod = d.pods[x < -2 and "red" or x < 26 and "blue" or "yellow"]
  return pod and pod.saved
end

function KIND.hud(site, player, flow, K)
  local d = site.data
  local color = rescue_at(site, player, K)
  if color then
    K.station(flow, msg("sos-" .. color), "evacuate-" .. color, msg("evacuate"), msg("cut"))
    return
  end
  local status = msg("bridge")
  for _, key in ipairs(ORDER) do
    if not d.keys[key] then status = { "pd-legendary-mothership.door-" .. key }; break end
    if d.opening and d.opening[key] then status = msg("cycle", { "pd-legendary-mothership.door-" .. key }); break end
  end
  if d.pods then
    local hint = { "", msg("cut") }
    for _, key in ipairs(ORDER) do
      local pod = d.pods[key]
      if pod and pod.live and not pod.saved then hint[#hint + 1] = { "", "\n", msg("back-" .. key) } end
    end
    local _, confirm = bridge(site, K.rel(site, player.physical_position))
    if confirm then
      K.station(flow, msg("bridge-wait", d.saved or 0), confirm, msg("confirm-finish"), hint)
    else
      K.station(flow, msg("panel", status, d.saved or 0), nil, nil, hint)
    end
  else K.station(flow, status) end
end

function KIND.tick(site, ctx, K)
  local d = site.data
  if ctx.tick % 600 < 6 then
    for _, f in ipairs(d.fires) do
      if not isolated(d, f[1]) then K.flame(site, K.abs(site, f[1] + 0.5, f[2] + 0.5)) end
    end
  end
  if ctx.tick % 90 < C.TICK_INTERVAL then
    for _, s in ipairs(d.sparks) do
      if not isolated(d, s[1]) then
        local x, y = s[1] + 0.5, s[2] + 0.5
        K.effect(site, "spark-explosion", K.abs(site, x, y))
        for _, p in ipairs(ctx.players) do
          if (p.rx - x) ^ 2 + (p.ry - y) ^ 2 < 6 then
            K.damage(p.char, 35, "electric")
            K.stick(site, p.char, "electric-mini-stun")
          end
        end
      end
    end
  end
  if not d.opening then return end
  for color, at in pairs(d.opening) do
    if ctx.tick >= at then
      d.opening[color] = nil
      K.destroy_list(site, "door-" .. color)
      if site.parent then indicate(site, color, "open", K) end
      K.say(site, { "pd-legendary-mothership.opened-" .. color })
    end
  end
end

function KIND.lever(site, key, player, entity, K)
  local color = key:match("^terminal%-(%a+)$")
  local d = site.data
  if not COLORS[color] or d.keys[color] then return end
  if site.parent then
    local previous = color == "yellow" and "blue" or color == "blue" and "red"
    if previous and (not d.keys[previous] or d.opening and d.opening[previous]) then
      K.relever(site, key, K.rel(site, entity.position))
      return
    end
    indicate(site, color, "cycle", K, entity)
  end
  d.keys[color] = true
  d.opening = d.opening or {}
  d.opening[color] = K.now(site) + 180
  K.say(site, { "pd-legendary-mothership.code-" .. color })
end

function KIND.step(site, p, K)
  local on_bridge, confirm = bridge(site, p.rx, p.ry)
  if on_bridge and not confirm then finish(site, p.player, K) end
end

return KIND

-- The Pyramid's second act. A mirror straightens three real openings. Without
-- one the light still finds a way out, but the runner must follow its dogleg.
local C = require("legendary.config")
local S = {}
local function msg(key, ...) return { "pd-sunrise." .. key, ... } end
local GOLD, SKY = { 1, 0.81, 0.24 }, { 0.58, 0.98, 1 }
local RINGS = { 8, 12, 16, 20, 24, 28, 32, 36, 40 }
local DETOUR = { 4, -10, 14 }
local function band(i) return math.ceil(i/3) end
local function path(group, direct) return "ray-" .. group .. (direct and "-sun" or "-moon") end

function S.brief() return msg("brief") end

function S.ring(plan, r, doors)
  local group = math.ceil((r-4)/12)
  for _, y in ipairs({ 0, DETOUR[group] }) do
    for off = -1, 1 do doors[#doors+1] = { r, y+off } end
  end
  plan:wall_ring(-r, -r, r, r, doors)
  for _, y in ipairs({ 0, DETOUR[group] }) do
    for off = -1, 1 do plan:wall(r, y+off, nil, path(group, y == 0)) end
  end
end

function S.layout(plan, site)
  local d = site.data
  d.sun, d.lit, d.aligned = true, {}, 0
  -- A free row inside the previous ring, just off the inbound path.
  for group, y in ipairs({ 13, -25, -37 }) do
    plan:fill("yellow-refined-concrete", -6, y, -4, y)
    for x = -6, -4 do d.plates[x .. "," .. y] = nil end
    plan:lever("mirror-" .. group, -5, y, msg("mirror", group))
  end
  -- No trap or permanent boulder can sever the guaranteed way back.
  for key, plate in pairs(d.plates) do
    if plate.x >= -2 and math.abs(plate.y) <= 16 then
      d.plates[key] = nil
      plan:tile("stone-path", plate.x, plate.y)
    end
  end
  plan:fill("stone-path", 41, -16, 47, 16)
  plan:lever("obelisk", 0, 0)
end

local function escape_time(d, K) return K.ticks(20 + 2*d.aligned) end

-- Trace the same turns before and after pickup. Planning never opens a wall,
-- advances the checkpoints or starts the countdown.
local function route(site, K)
  local d = site.data
  for _, segment in ipairs(d.preview or {}) do if segment.valid then segment.destroy() end end
  local preview = not d.left
  d.preview = preview and {} or nil
  if not preview then d.gap = {} end
  local x, y = 1.5, 0.5
  local function line(tx, ty)
    if x == tx and y == ty then return end
    local segment = K.keep(site, K.line(site, K.abs(site, x, y), K.abs(site, tx, ty),
      preview and SKY or GOLD, nil, preview and 3 or 7, preview and 0.35 or 0.65), true)
    if preview then d.preview[#d.preview + 1] = segment end
    x, y = tx, ty
  end
  for group = 1, 3 do
    local lane = (d.lit[group] and 0 or DETOUR[group]) + 0.5
    line(x, lane)
    line(RINGS[group*3]+2.5, lane)
    if not preview then
      K.destroy_list(site, path(group, d.lit[group]))
      d.gap[group] = lane
      K.ground_text(site, { x, y }, ">", SKY, 1.8, true)
      K.light(site, { x, y }, 1.8, GOLD, true)
    end
  end
  line(46.5, y)
  if not preview then K.text(site, { x = 44.5, y = y-2 }, msg("exit"), SKY, 1.4, nil, true) end
end

function S.built(site, K)
  local d = site.data
  d.gauge = K.text(site, K.abs(site, 0.5, -4), msg("altar", 0), GOLD, 1.15, nil, true)
  K.text(site, K.abs(site, 0.5, 43), msg("entry"), SKY, 1.1, nil, true)
  K.light(site, K.abs(site, 0.5, 0.5), 2, GOLD, true)
  route(site, K)
end

local function runner(site, player, K)
  local d = site.data
  d.runner = player.index
  d.token = K.keep(site, rendering.draw_sprite({ surface = site.surface, sprite = "item/pd-relic-sun-obelisk",
    target = { entity = player.character, offset = { 0, -2.3 } }, tint = GOLD }), true)
end

local function dropped(d)
  if d.token and d.token.valid then d.token.destroy() end
  d.runner, d.token = nil, nil
end

function S.lever(site, key, player, entity, K)
  local d = site.data
  if not d.sun or d.left then return end
  local group = tonumber(key:match("^mirror%-(%d)$"))
  if group and not d.lit[group] then
    d.lit[group], d.aligned = true, d.aligned + 1
    if d.gauge.valid then d.gauge.text = msg("altar", d.aligned) end
    route(site, K)
    K.circle(site, entity.position, 1, SKY, nil, false, true)
    K.line(site, entity.position, K.abs(site, RINGS[group*3]+0.5, 0.5), GOLD, 120, 4, 0.4)
    K.say(site, msg("aligned", group, d.aligned))
  elseif key == "obelisk" then
    d.left, d.passed = escape_time(d, K), 0
    d.checkpoint = { x = 1.5, y = 0.5 }
    runner(site, player, K)
    route(site, K)
    if d.gauge.valid then d.gauge.destroy() end
    K.say(site, msg("run", math.floor(d.left/60)))
  end
end

function S.step(site, p, K)
  local d = site.data
  if not d.left or d.runner ~= p.player.index or p.vehicle then return end
  local next_ring = RINGS[d.passed+1]
  if next_ring then
    local y = d.gap[band(d.passed+1)]
    if math.abs(p.rx - next_ring - 0.5) <= 1.1 and math.abs(p.ry - y) <= 1.6 then
      d.passed = d.passed + 1
      d.checkpoint = { x = next_ring+2.5, y = y }
      K.effect(site, "spark-explosion", p.pos)
    end
  elseif p.rx >= 42 and p.rx < 48 and math.abs(p.ry - d.gap[3]) < 3 then
    if d.left < 300 then K.feat(site, "pyramid-last-second", p.player) end
    site.result = msg("escaped", d.aligned)
    site.sections, d.extra_stacks = d.lit, d.aligned
    K.solve(site, p.player)
  end
end

function S.tick(site, ctx, K)
  local d = site.data
  if d.sun and not d.left and not d.preview then route(site, K) end -- existing pre-pickup hall
  if not (d.left and d.runner) then return end
  local carrier
  for _, p in ipairs(ctx.players) do if p.player.index == d.runner then carrier = p; break end end
  if not carrier then dropped(d); K.say(site, msg("dropped")); return end
  d.left = d.left - C.TICK_INTERVAL
  if d.left <= 0 then
    -- The obelisk is a scenario token until settlement. A slow exit never
    -- strands the party or creates an extra item in somebody's inventory.
    d.relic_only = true
    site.result = msg("late")
    K.say(site, site.result)
    K.solve(site, carrier.player)
  elseif ctx.tick % 90 < C.TICK_INTERVAL then
    local x, y = math.floor(carrier.rx), math.floor(carrier.ry)
    K.circle(site, { x+0.5, y+0.5 }, 2.5, { 1, 0.3, 0.1, 0.55 }, 72, true)
    d.queue[#d.queue + 1] = { at = ctx.tick+72, what = "ceiling", x = x, y = y }
  end
end

function S.sleep(site)
  if not site.parent then return end
  site.data.queue = {} -- the warning decals use world time
  if site.data.left then dropped(site.data) end
end

function S.action(site, player, action, K)
  local d = site.data
  if action ~= "take" or not d.left or d.runner then return end
  local at = K.surface(site).find_non_colliding_position(player.character.name, d.checkpoint, 1, 0.25)
  if at and player.teleport(at) then runner(site, player, K) else player.print({ "pd-expedition.blocked" }) end
end

function S.hud(site, _, flow, K)
  local d = site.data
  if not d.left then
    K.station(flow, msg("plan", d.aligned, K.clock(escape_time(d, K))), nil, nil, msg("gain", K.ticks(2)/60))
  elseif not d.runner then
    K.station(flow, msg("paused", d.passed, K.clock(d.left)), "take", msg("take"), msg("handoff"))
  else
    K.station(flow, msg("timer", d.passed, K.clock(d.left)))
  end
end

return S

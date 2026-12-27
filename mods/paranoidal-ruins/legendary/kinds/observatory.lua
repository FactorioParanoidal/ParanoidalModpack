-- The Observatory on the Cliff: an island plateau in a ring of deep water, reached by four narrow
-- causeways. Attune the telescope with its lever and hold it for three minutes: the creatures of the
-- night come across the causeways in growing waves. Anything may be built on the plateau. If the
-- telescope falls, it is rebuilt by the ancients a minute later and the ritual starts over.
local C = require("legendary.config")

local KIND = { name = "observatory", tier = "citadel", size = 128, weight = 1, relic = "pd-relic-star-telescope", requires_enemy_bases = true }

local ISLAND, MOAT = 38, 50
local ENDS = { { 0, -58 }, { 58, 0 }, { 0, 57 }, { -58, 0 } }
local function msg(key, ...) return { "pd-hall.scope-" .. key, ... } end
local function flank(site, wave) return ((site.seed or 0) + wave - 1) % #ENDS + 1 end
local function side(i) return msg("side-" .. i) end
local function watch(key, ...) return { "pd-trail.scope-" .. key, ... } end
local function health(scope) return math.ceil(100 * scope.health / scope.max_health) end
local WAVE_UNITS = { "medium-biter", "medium-spitter", "big-biter", "big-spitter", "behemoth-biter" }

function KIND.allow_build(name, type, site, entity)
  if type == "car" or type == "spider-vehicle" or type == "locomotive" then return false end
  -- Defend the plateau, but leave the radar and its tuning post clear
  -- even while both machines are missing. Check the actual footprint.
  local box = entity.bounding_box
  local function overlaps(x1, y1, x2, y2)
    return box.left_top.x < site.x + x2 and box.right_bottom.x > site.x + x1
      and box.left_top.y < site.y + y2 and box.right_bottom.y > site.y + y1
  end
  local at = site.lever_pos and site.lever_pos.attune or {3.5,3.5}
  return not overlaps(-2,-2,1,1) and not overlaps(at[1]-1.5,at[2]-1.5,at[1]+1.5,at[2]+1.5)
end

function KIND.layout(plan, site)
  local rng = plan.rng
  plan:fill(function(x, y)
    local r = math.sqrt((x + 0.5) ^ 2 + (y + 0.5) ^ 2)
    if r < ISLAND then return rng.chance(0.2) and "grass-2" or "grass-1" end
    if r < MOAT then
      local causeway = (math.abs(x + 0.5) < 1.6) or (math.abs(y + 0.5) < 1.6)
      return causeway and "stone-path" or "deepwater"
    end
    return rng.chance(0.3) and "dirt-3" or "dirt-2"
  end, -64, -64, 63, 63)
  plan:fill("refined-concrete", -6, -6, 5, 5)
  plan:put("radar", -2, -2, { force = "neutral", key = "telescope", invincible = true, locked = true, sealed = true, required = true, quality = C.boss_tier(8) })
  plan:lever("attune", 3, 3)
  plan:vault(-5, 3)
  plan:vault(-3, 3)
  plan:sprinkle({ "tree-01", "tree-02", "tree-03", "tree-04" }, 50, { force = "neutral" }, { -30, -30, 29, 29 })
end

function KIND.built(site, K)
  if site.parent then
    for i, e in ipairs(ENDS) do
      K.ground_text(site, K.abs(site, e[1] * 0.75, e[2] * 0.75), side(i), { 1, 0.86, 0.5 }, 1.25, true)
    end
  end
  K.text(site, K.abs(site, 3.5, 1.8), { "pd-legendary-observatory.attune" }, { 0.7, 0.8, 1 }, 1.1, nil, true)
  K.text(site, K.abs(site, 0.5, 60), { "pd-legendary-observatory.sign" }, { 0.7, 0.8, 1 }, 1.5, nil, true)
end

local function stop_ritual(site, K, message)
  local d = site.data
  local r = d.ritual
  if r then
    if r.warning and r.warning.valid then r.warning.destroy() end
    if r.pointer and r.pointer.valid then r.pointer.destroy() end
    if r.ring and r.ring.valid then r.ring.destroy() end
  end
  d.ritual = nil
  for _, u in ipairs(K.list(site, "wave")) do u.destroy() end
  if site.lists then site.lists.wave = nil end
  if message then K.say(site, message) end
end

function KIND.lever(site, key, player, entity, K)
  if key ~= "attune" or site.data.ritual then return end
  local d = site.data
  local scope = K.get(site, "telescope")
  if not scope or not player then
    K.relever(site, key, 3.5, 3.5, 60)
    return
  end
  scope.force = player.force
  scope.destructible = true
  scope.minable_flag = false
  K.watch(site, scope, "telescope")
  local now = K.now(site)
  d.ritual = { start = now, ends = now + K.ticks(180), wave = 0, next_wave = now + 300 }
  K.say(site, { "pd-legendary-observatory.start", math.floor(K.ticks(180) / 60) })
end

function KIND.tick(site, ctx, K)
  local d = site.data
  if d.rebuild_at and ctx.tick >= d.rebuild_at then
    local pos = K.abs(site, -0.5, -0.5)
    local free = ctx.surface.can_place_entity({name="radar", position=pos, force="neutral"})
    local rebuilt = free and K.place(site, "radar", -0.5, -0.5, { force = "neutral", key = "telescope", invincible = true, locked = true, sealed = true, quality = C.boss_tier(8) })
    if not rebuilt then
      if not d.blocked then K.say(site, msg("blocked")) end
      d.rebuild_at, d.blocked = ctx.tick + 60, true
      K.circle(site, pos, 2.2, {1,0.5,0.1}, 60, false)
      return
    end
    d.rebuild_at, d.blocked = nil, nil
    K.relever(site, "attune", 3.5, 3.5)
    K.say(site, { "pd-legendary-observatory.rebuilt" })
  end
  local r = d.ritual
  if not r then return end
  local scope = K.get(site, "telescope")
  if not scope then return end
  local left = r.ends - ctx.tick
  if ctx.tick % 60 < 6 then
    K.text(site, K.abs(site, 0, -4), { "pd-legendary.timer", K.clock(left) }, { 0.7, 0.8, 1 }, 1.8, 61)
  end
  if left <= 0 then
    if site.parent then site.result = watch("result",health(scope)) end
    stop_ritual(site, K, { "pd-legendary-observatory.done" })
    K.solve(site, ctx.players[1] and ctx.players[1].player)
    return
  end
  if site.parent and r.next_wave < r.ends and ctx.tick < r.next_wave and r.next_wave-ctx.tick <= 300
    and r.warned ~= r.next_wave then
    r.warned = r.next_wave
    local e = ENDS[flank(site,r.wave+1)]
    r.warning = K.circle(site,K.abs(site,e[1]*0.75,e[2]*0.75),3.5,{1,0.55,0.14},r.next_wave-ctx.tick,false)
  end
  if ctx.tick >= r.next_wave then
    r.wave = r.wave + 1
    r.next_wave = ctx.tick + K.ticks(12)
    local size = math.min(9, 2 + math.floor(r.wave * 0.6))
    local tier = math.min(#WAVE_UNITS, 1 + math.floor(r.wave / 4))
    if #K.list(site, "wave") > 120 then size = 0 end
    -- Keep the same total strength. Borrow one attacker from each other
    -- causeway for the advertised flank, rotating it clockwise each wave.
    local main = site.parent and flank(site, r.wave)
    for i, e in ipairs(ENDS) do
      local amount = size
      if main and size > 0 then amount = size + (i == main and 3 or -1) end
      for _ = 1, amount do
        local name = WAVE_UNITS[math.random(1, tier)]
        local u = K.spawn(site, name, K.abs(site, e[1] + math.random(-2, 2), e[2] + math.random(-2, 2)), C.boss_tier(1 + math.floor(r.wave / 3)))
        if u then
          site.lists = site.lists or {}
          site.lists.wave = site.lists.wave or {}
          table.insert(site.lists.wave, u)
          K.attack(u, scope)
        end
      end
    end
  end
end

-- A manual sighting uses only this ritual's living attackers. The line
-- tracks the nearest one at the instant of the ping, not a homing weapon.
function KIND.action(site, player, action, K)
  if action ~= "sight" or not site.parent or player.physical_surface_index ~= site.surface then return end
  local r, now = site.data.ritual, K.now(site)
  if not r or now >= r.ends or now < (r.next_ping or 0) then return end
  local scope = K.get(site,"telescope")
  if not scope then return end
  r.next_ping = now + 300
  local at, target, best = scope.position
  for _, u in ipairs(K.list(site,"wave")) do
    if u.surface_index == site.surface then
      local p = u.position
      local rr = (p.x-at.x)^2 + (p.y-at.y)^2
      if not best or rr < best then target, best = u, rr end
    end
  end
  if not target then player.print(watch("quiet")); return end
  local tint = {1,0.38,0.24}
  r.ring = K.circle(site,target,1.8,tint,240,false)
  r.pointer = K.line(site,scope,target,tint,240,3,0.7)
end

function KIND.hud(site, _, flow, K)
  local d, now = site.data, K.now(site)
  local r = d.ritual
  if d.rebuild_at then
    K.station(flow, d.blocked and msg("blocked") or msg("rebuild", K.clock(d.rebuild_at - now)))
    return
  end
  if not r and not K.get(site, "attune") then K.station(flow, msg("post")); return end
  if not r then K.station(flow, msg("first", side(flank(site, 1)))); return end
  local status = r.next_wave >= r.ends and msg("hold", K.clock(r.ends - now))
    or msg("wave", side(flank(site, r.wave + 1)), K.clock(r.next_wave - now), K.clock(r.ends - now))
  local scope = K.get(site,"telescope")
  if not scope then K.station(flow,status); return end
  local wait = (r.next_ping or 0)-now
  K.station(flow,status,"sight",wait > 0 and watch("wait",K.clock(wait)) or watch("ping",health(scope)),
    watch("tip",health(scope)))
end

function KIND.destroyed(site, tag, _, K)
  if tag ~= "telescope" then return end
  stop_ritual(site, K, { "pd-legendary-observatory.fallen" })
  site.data.rebuild_at = K.now(site) + K.ticks(60)
end

function KIND.sleep(site, K)
  local d = site.data
  if not d.ritual then return end
  stop_ritual(site, K, nil)
  local scope = K.get(site, "telescope")
  if scope then
    scope.force = "neutral"
    scope.destructible = false
  end
  K.relever(site, "attune", 3.5, 3.5)
end

function KIND.solved(site, K)
  local scope = K.get(site, "telescope")
  if scope then scope.destructible = false end
end

return KIND

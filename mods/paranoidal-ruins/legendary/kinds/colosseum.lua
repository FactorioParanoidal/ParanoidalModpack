-- The Colosseum: step onto the sand and the gate closes behind you. Ten waves of gladiators and
-- beasts. Between waves a lever rises in the centre: take your reward and leave - or fight on for a
-- better one (more stacks, higher quality, the champion's banner from the fifth wave on).
-- Turrets and walls may be built on the sand. Die or leave the arena and the games start over.
local C = require("legendary.config")
local cargo = require("legendary.cargo")
local rules = require("legendary.salvage-rules")
local function msg(key, ...) return { "pd-legendary-colosseum." .. key, ... } end

local KIND = { name = "colosseum", tier = "citadel", size = 96, weight = 1, relic = "pd-relic-champion-banner", requires_enemy_bases = true }

local R = 30
local WAVES = {
  { { "bm_fake_human_melee_2", 6 } },
  { { "bm_fake_human_pistol_gunner_2", 4 }, { "bm_fake_human_melee_3", 3 } },
  { { "big-biter", 8 } },
  { { "bm_fake_human_grenade_2", 3 }, { "bm_fake_human_pistol_gunner_3", 4 } },
  { { "bm_fake_human_machine_gunner_2", 2 }, { "bm_fake_human_melee_4", 4 } },
  { { "big-spitter", 8 }, { "big-biter", 6 } },
  { { "bm_fake_human_rocket_3", 3 }, { "bm_fake_human_pistol_gunner_4", 5 } },
  { { "bm_fake_human_flamethrower_3", 3 }, { "bm_fake_human_melee_5", 5 } },
  { { "bm_fake_human_machine_gunner_4", 3 }, { "bm_fake_human_sniper_3", 2 }, { "bm_fake_human_grenade_4", 3 } },
  { { "bm_fake_human_melee_8", 1, "champion" }, { "bm_fake_human_pistol_gunner_5", 4 } },
}
local FALLBACK = { "medium-biter", "big-biter", "big-spitter" }

KIND.allow_build = function(name, type)
  return type == "ammo-turret" or type == "electric-turret" or type == "fluid-turret" or type == "wall"
    or type == "gate" or type == "land-mine" or type == "electric-pole" or type == "accumulator"
    or type == "solar-panel" or type == "container"
end

function KIND.layout(plan, site)
  local rng, d = plan.rng, site.data
  plan:fill(function(x, y)
    local r = math.sqrt((x + 0.5) ^ 2 + (y + 0.5) ^ 2)
    if r < R then return rng.chance(0.15) and "sand-2" or "sand-1" end
    if r < R + 3 then return "stone-path" end
    return ((math.floor(r) % 3) == 0) and "rough-stone-path" or "concrete"
  end, -48, -48, 47, 47)
  -- arena wall: a ring of wall tiles at radius R..R+1 with the south gate and the beasts' gate
  for x = -R - 2, R + 1 do
    for y = -R - 2, R + 1 do
      local r = math.sqrt((x + 0.5) ^ 2 + (y + 0.5) ^ 2)
      if r >= R and r < R + 1.5 then
        if y > 0 and x >= -1 and x <= 1 then
          plan:put(C.WALL, x, y, { force = "legend", invincible = true, locked = true, list = "gate-wall" })
        elseif not (y < 0 and x >= -2 and x <= 2) then
          plan:wall(x, y)
        end
      end
    end
  end
  -- the beasts' gate (north) is a closed iron door
  for x = -2, 2 do plan:put("gate", x, -R - 1, { force = "legend", invincible = true, locked = true, loose = true }) end
  -- stands with spectators' torches
  for i = 0, 23 do
    local a = i * math.pi / 12
    plan:put("small-lamp", math.floor(math.cos(a) * (R + 8)), math.floor(math.sin(a) * (R + 8)), { force = "neutral", invincible = true, locked = true })
  end
  plan:fill("refined-concrete", -4, 38, 3, 44)
  plan:vault(-2, 41)
  plan:vault(1, 41)
  d.wave = 0
end

function KIND.built(site, K)
  K.destroy_list(site, "gate-wall")
  K.text(site, K.abs(site, 0.5, 36), { "pd-legendary-colosseum.sign" }, { 1, 0.85, 0.4 }, 1.5, nil, true)
end

local function in_arena(p) return p.rx * p.rx + p.ry * p.ry < (R - 1) ^ 2 end

local function set_gate(site, K, closed)
  if closed then
    for x = -1, 1 do
      for y = R - 1, R + 1 do
        local r = math.sqrt((x + 0.5) ^ 2 + (y + 0.5) ^ 2)
        if r >= R and r < R + 1.5 then
          K.place(site, C.WALL, x + 0.5, y + 0.5, { force = "legend", invincible = true, locked = true, list = "gate-wall" })
        end
      end
    end
  else
    K.destroy_list(site, "gate-wall")
  end
end

local function attack_inside(unit, inside, targets, K)
  local char = inside[math.random(#inside)].char
  K.attack(unit, char)
  targets[unit.unit_number] = char
end

local function eligible_target(char, inside)
  if not char or not char.valid then return false end
  for _, p in ipairs(inside) do
    if p.char == char then return true end
  end
  return false
end

local function spawn_wave(site, inside, K)
  local d = site.data
  local wave = WAVES[d.wave]
  d.wave_targets = {}
  site.lists = site.lists or {}
  site.lists.wave = {}
  local quality = C.boss_tier(1 + math.floor(d.wave / 2))
  for _, group in ipairs(wave) do
    for n = 1, group[2] do
      local pos = K.abs(site, math.random(-8, 8), -R + 4 + math.random(0, 4))
      local name = group[1]
      local q = group[3] == "champion" and C.boss_tier(10) or quality
      local unit = K.spawn(site, name, pos, q) or K.spawn(site, FALLBACK[math.random(#FALLBACK)], pos, q)
      if unit then
        table.insert(site.lists.wave, unit)
        if group[3] == "champion" then
          rendering.draw_text({ text = { "pd-legendary-colosseum.champion" }, surface = site.surface,
            target = { entity = unit, offset = { 0, -2.4 } }, color = { 1, 0.8, 0.2 }, scale = 1.4, alignment = "center" })
        end
        attack_inside(unit, inside, d.wave_targets, K)
      end
    end
  end
  K.say(site, { "pd-legendary-colosseum.wave", d.wave, #WAVES })
  K.sound(site, "utility/alert_destroyed", K.abs(site, 0, -R))
end

-- A preview, an early departure and wave ten use the same thresholds. Old
-- physical vaults still interpret these as quality steps and extra stacks.
local function terms(wave)
  return math.floor(wave / 3), math.max(0, wave - 4), wave >= 5
end

local function prize(site, wave)
  local bonus, stacks, banner = terms(wave)
  local flag = msg(banner and "banner" or "no-flag")
  local finds = site.cargo and site.cargo.finds
  if finds then return { "pd-salvage.arena", flag, rules.waves(finds, wave) } end
  local count = cargo.repairs(stacks, bonus)
  if count == 0 then return flag end
  return { "", flag, " +", count, " [item=repair-pack]" }
end

local function award(site)
  local d = site.data
  local banner
  d.bonus, d.extra_stacks, banner = terms(d.wave)
  if not banner then d.relic = false end
  if site.parent then site.result = msg("result", d.wave, prize(site, d.wave)) end
  return banner
end

local function window(site, K)
  local d = site.data
  return site.state == "dormant" and d.fight and d.wave > 0 and d.wave < #WAVES
    and d.next_wave and K.now(site) < d.next_wave
end

local function clear_offer(site, K)
  local lever = K.get(site, "cashout")
  if lever then lever.destroy() end
  local label = site.data.cashout_label
  if label and label.valid then label.destroy() end
  site.data.cashout_label = nil
end

local function reset(site, K, reason)
  local d = site.data
  for _, u in ipairs(K.list(site, "wave")) do u.destroy() end
  if site.lists then site.lists.wave = nil end
  clear_offer(site, K)
  d.wave, d.fight, d.pause_until, d.next_wave, d.empty = 0, false, nil, nil, 0
  d.wave_targets = nil
  set_gate(site, K, false)
  K.say(site, reason)
end

function KIND.tick(site, ctx, K)
  local d = site.data
  local inside = {}
  for _, p in ipairs(ctx.players) do if in_arena(p) then inside[#inside + 1] = p end end
  if not d.fight then
    if #inside > 0 then
      d.fight = true
      d.wave, d.empty = 0, 0
      d.next_wave = ctx.tick + K.ticks(15)
      set_gate(site, K, true)
      K.say(site, { "pd-legendary-colosseum.start", math.floor(K.ticks(15) / 60) })
    end
    return
  end
  if #inside == 0 then
    d.empty = (d.empty or 0) + 6
    if d.empty >= 300 then reset(site, K, { "pd-legendary-colosseum.lost" }) end
    return
  end
  d.empty = 0
  if d.next_wave and ctx.tick >= d.next_wave then
    d.next_wave = nil
    clear_offer(site, K)
    d.wave = d.wave + 1
    spawn_wave(site, inside, K)
    return
  end
  local wave = not d.next_wave and K.list(site, "wave")
  if wave and #wave == 0 and d.wave > 0 then
    if d.wave >= #WAVES then
      award(site)
      K.say(site, { "pd-legendary-colosseum.victory" })
      K.feat(site, "colosseum-bread", inside[1].player)
      K.solve(site, inside[1].player)
      return
    end
    d.next_wave = ctx.tick + K.ticks(20)
    -- Player defences may occupy the centre. Do not layer a lever over them.
    local free = not site.parent or ctx.surface.can_place_entity({ name = "pd-legend-lever",
      position = K.abs(site, 0.5, 0.5), force = "neutral" })
    local lever = free and K.place(site, "pd-legend-lever", 0.5, 0.5,
      { force = "neutral", key = "cashout", invincible = true })
    local _, _, banner = terms(d.wave)
    local fallback = site.parent and not lever
    local label = fallback and msg("console") or banner and msg("cashout-label") or { "pd-expedition.no-banner" }
    d.cashout_label = K.text(site, K.abs(site, 0.5, -1.2), label, { 1, 0.85, 0.4 }, 1.2, K.ticks(20))
    K.say(site, msg(fallback and "blocked" or "cleared", d.wave, math.floor(K.ticks(20) / 60)))
  end
  -- Retry idle units and replace stale targets on the existing hunting cadence.
  if ctx.tick % 120 < 6 then
    d.wave_targets = d.wave_targets or {}
    for _, u in ipairs(wave or K.list(site, "wave")) do
      if u.commandable and (not u.commandable.has_command
          or not eligible_target(d.wave_targets[u.unit_number], inside)) then
        attack_inside(u, inside, d.wave_targets, K)
      end
    end
  end
end

function KIND.lever(site, key, player, entity, K)
  if key ~= "cashout" then return end
  local d = site.data
  if site.parent and not window(site, K) then return end
  if not award(site) then K.feat(site, "colosseum-coward", player) end
  if d.cashout_label and d.cashout_label.valid then d.cashout_label.destroy() end
  d.cashout_label = nil
  local name = player and player.valid and player.name
  K.say(site, site.result or name and name ~= "" and msg("cashout", name, d.wave) or msg("cashout-anonymous", d.wave))
  K.solve(site, player)
end

-- Only replace an absent lever. Range, wave and the deadline are checked
-- again on click so an old button cannot cash out a different pause.
local function fallback_action(site, player, K)
  if site.parent and not K.get(site, "cashout") and window(site, K)
      and K.dist(player.physical_position, K.abs(site, 0.5, 0.5)) <= 5 then
    return "cashout-" .. site.data.wave .. "-" .. site.data.next_wave
  end
end

function KIND.action(site, player, action, K)
  if action and action == fallback_action(site, player, K) then
    KIND.lever(site, "cashout", player, nil, K)
  end
end

function KIND.hud(site, player, flow, K)
  local d = site.data
  local timer = d.next_wave and K.clock(d.next_wave-K.now(site)) or ""
  if site.parent and window(site, K) then
    local next_wave, enemies = d.wave + 1, 0
    for _, group in ipairs(WAVES[next_wave]) do enemies = enemies + group[2] end
    local offer = msg("choice", d.wave, prize(site, d.wave), next_wave, prize(site, next_wave), timer)
    K.station(flow, offer, fallback_action(site, player, K), msg("stop", d.wave), msg("risk", next_wave, enemies))
  else
    K.station(flow, { "pd-expedition.waves", d.wave, #WAVES, timer })
  end
end

function KIND.solved(site, K)
  for _, u in ipairs(K.list(site, "wave")) do u.destroy() end
  site.data.wave_targets = nil
  set_gate(site, K, false)
end

function KIND.sleep(site, K)
  if site.data.fight then reset(site, K, { "pd-legendary-colosseum.lost" }) end
end

return KIND

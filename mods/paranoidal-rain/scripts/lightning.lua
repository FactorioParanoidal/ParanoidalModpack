-- Lightning strikes (Dynamic Rain effects). The strike picks the most attractive target within 18 tiles of its point
-- (priorities from data-final-fixes, mod-data "paranoidal-rain".lightning), then:
--   * energy buffers of the target are emptied;
--   * an electric pole browns its network out for 3 s; a radar stops for 20 s;
--   * construction and logistic robots are destroyed;
--   * characters (not in a vehicle, not during the start protection), units, spawners and enemy worms are killed
--     (50 %) or left with 10 % health; trees are scorched; fish are killed and dropped as raw fish;
--   * combustible targets (trees, wooden things, pipes with flammable fluid) catch fire: prain-lightning-fire, which
--     rain does not put out;
--   * storage tanks and ammunition stores (chests, wagons, vehicles, gun and artillery turrets) are handed to
--     paranoidal-flammable-fluids (remote "flammable_oils": ignite_tank, cook_off), which decides whether the tank
--     overheats or the ammunition cooks off (no second copy of that logic here); without that mod a tank only gets a
--     spark of fire damage;
--   * a discharge jumps on through nearby robots, creatures and poles (prain-lightning-chain).
-- A lightning attractor of another mod (scripts/rods.lua) in range takes the strike instead of all that.
-- Every strike raises on_lightning_strike {surface_index, position, target, attractor, energy} (remote get_events).
local R = require("scripts.registry")
local events = require("scripts.events")

local M = {}
R.lightning = M

local random, floor, min, sqrt = math.random, math.floor, math.min, math.sqrt

local SEARCH_RADIUS = 18
local BROWNOUT_TICKS = 3 * 60
local RADAR_OUTAGE_TICKS = 20 * 60
local CHAIN_RANGE = 12
local CHAIN_JUMPS = 10
local CHAIN_DELAY = 3
local CHAIN_FORK = 0.3
local CHARACTER_COOLDOWN = 120
local ROD_CHAIN_JUMPS = 3
local BOLT_HEIGHT = 28
local RADAR_STATUS = "prain-gui.radar-struck"

local CHAIN_TYPES = { "construction-robot", "logistic-robot", "character", "unit", "unit-spawner", "turret",
  "electric-pole" }
-- ammunition stores of paranoidal-flammable-fluids (its C.CONTAINER_INVENTORIES)
local COOK_TYPES = { ["container"] = true, ["logistic-container"] = true, ["cargo-wagon"] = true, ["car"] = true,
  ["spider-vehicle"] = true, ["artillery-wagon"] = true, ["ammo-turret"] = true, ["artillery-turret"] = true }
local FIRE_OFFSETS = { { 1, 0 }, { 0, 1 }, { -1, 0 }, { 0, -1 } }
local FLAMMABLE_FLUIDS = { ["crude-oil"] = true, ["heavy-oil"] = true, ["light-oil"] = true,
  ["petroleum-gas"] = true, ["lubricant"] = true }
local FUEL_WORDS = { oil = true, petroleum = true, fuel = true, gasoline = true, diesel = true, kerosene = true,
  naphtha = true, ethanol = true }
local FLUID_CONTAINERS = { pipe = true, ["pipe-to-ground"] = true, pump = true, ["storage-tank"] = true }
local WOOD_WORDS = { wood = true, wooden = true, timber = true, lumber = true }

local targets -- mod-data cache (same on every peer)
local function data()
  if not targets then
    local proto = prototypes.mod_data["paranoidal-rain"]
    targets = proto and proto.data.lightning or { ids = {}, types = {}, search_types = {}, tops = {} }
  end
  return targets
end

local function stat(name, count)
  local stats = storage.stats
  if not stats then
    stats = {}
    storage.stats = stats
  end
  stats[name] = (stats[name] or 0) + (count or 1)
end
M.stat = stat

function M.protection_active()
  return game.tick < storage.cfg.protection_ticks
end

local function has_word(name, words)
  for word in string.gmatch(name, "[%a%d]+") do
    if words[word] then return true end
  end
  return false
end

local fluid_cache = {}
local function flammable_fluid(name)
  local known = fluid_cache[name]
  if known ~= nil then return known end
  local result = false
  if not string.find(name, "oxidizer", 1, true) then
    if FLAMMABLE_FLUIDS[name] or has_word(name, FUEL_WORDS) then
      result = true
    else
      local fluid = prototypes.fluid[name]
      result = fluid ~= nil and fluid.fuel_value > 0
    end
  end
  fluid_cache[name] = result
  return result
end

local function combustible(target)
  local kind = target.type
  if kind == "tree" then return true end
  local name = target.name
  if name == "wooden-chest" or name == "small-electric-pole" then return true end
  if FLUID_CONTAINERS[kind] then
    for fluid, amount in pairs(target.get_fluid_contents()) do
      if amount > 0 and flammable_fluid(fluid) then return true end
    end
    return false
  end
  if target.has_flag("not-flammable") then return false end
  return has_word(name, WOOD_WORDS)
end

local bonus_cache = {}
local function bonus(entity)
  local name = entity.name
  local value = bonus_cache[name]
  if value == nil then
    local d = data()
    value = (d.ids[name] or 0) + (d.types[entity.type] or 0)
    bonus_cache[name] = value
  end
  return value
end

-- The most attractive entity within SEARCH_RADIUS: priority bonus minus 2 per tile of distance.
local function find_target(surface, position)
  local d = data()
  if #d.search_types == 0 then return nil end
  local candidates = surface.find_entities_filtered { position = position, radius = SEARCH_RADIUS,
    type = d.search_types }
  local protect = M.protection_active()
  local best, best_score
  for i = 1, #candidates do
    local entity = candidates[i]
    if entity.valid and not (protect and entity.type == "character") then
      local b = bonus(entity)
      if b > 0 then
        local p = entity.position
        local dx, dy = p.x - position.x, p.y - position.y
        local score = b - 2 * sqrt(dx * dx + dy * dy) + random() * 5
        if not best_score or score > best_score then best, best_score = entity, score end
      end
    end
  end
  return best
end

-- Where the bolt touches the target: the top of tall buildings and poles, the body of others.
local function hit_point(entity)
  local p = entity.position
  local top = data().tops[entity.name]
  if top then return { x = p.x, y = p.y + top } end
  return { x = p.x, y = p.y - 0.5 }
end

local function draw_bolt(surface, ground, hit)
  surface.create_entity { name = "prain-lightning-bolt", position = hit,
    source_position = { x = hit.x + random() * 8 - 4, y = hit.y - BOLT_HEIGHT }, target_position = hit, duration = 10 }
  surface.create_entity { name = "prain-lightning-impact", position = ground }
  surface.create_entity { name = "prain-lightning-streamer-" .. random(1, 4), position = ground }
  if storage.cfg.lightning_flash then
    rendering.draw_light { sprite = "utility/light_medium", surface = surface, target = ground, scale = 30,
      intensity = 1.6, minimum_darkness = 0, color = { r = 0.8, g = 0.9, b = 1, a = 1 }, render_mode = "game",
      time_to_live = 6, blink_interval = 2 }
  end
end

local function brownout(surface, pole)
  local load = surface.create_entity { name = "prain-lightning-load", position = pole.position, force = pole.force,
    create_build_effect_smoke = false }
  if load then
    stat("brownouts")
    R.jobs.after(BROWNOUT_TICKS, { kind = "brownout-end", entity = load, surface_index = surface.index })
  end
end

R.jobs.handler("brownout-end", function(job)
  if job.entity and job.entity.valid then job.entity.destroy() end
end)

-- The scheduled job is the lightning claim. Legacy jobs can be adopted without resetting a save.
local function radar_outage_job(radar)
  local id = radar.unit_number
  local outages = storage.radar_outages
  local job = outages and outages[id]
  if job and job.entity == radar then return job end
  local status = radar.custom_status
  if not (status and status.label and status.label[1] == RADAR_STATUS) then return nil end
  for tick, jobs in pairs(storage.jobs or {}) do
    if tick >= game.tick then
      for _, pending in ipairs(jobs) do
        if pending.kind == "radar-end" and pending.entity == radar then return pending end
      end
    end
  end
end

-- BnL joins only a disable owned by lightning, not one that was already in force.
-- When BnL releases first, lightning inherits the obligation to clear the shared flag.
function M.radar_lightning_claim(radar, handoff)
  if not (radar and radar.valid and radar.type == "radar") then return false end
  local job = radar_outage_job(radar)
  if not job then return false end
  if handoff then
    job.previous.disabled = false
    radar.disabled_by_script = true
  end
  return not job.previous.disabled
end

function M.forget_radar_outages(surface_index)
  for id, job in pairs(storage.radar_outages or {}) do
    if job.surface_index == surface_index then
      local radar = job.entity
      if radar and radar.valid and radar.surface_index ~= surface_index then
        -- The claim and the scheduler reference the very same job; preserve its deadline.
        job.surface_index = radar.surface_index
      else
        storage.radar_outages[id] = nil
      end
    end
  end
end

local function radar_outage(radar)
  if radar_outage_job(radar) then return end
  local status = radar.custom_status
  local previous = { disabled = radar.disabled_by_script, status = status }
  radar.disabled_by_script = true
  radar.custom_status = { diode = defines.entity_status_diode.yellow, label = { RADAR_STATUS } }
  rendering.draw_sprite { sprite = "virtual-signal/signal-lightning", surface = radar.surface,
    target = { entity = radar, offset = { 0, -2 } }, render_mode = "game", time_to_live = RADAR_OUTAGE_TICKS,
    blink_interval = 15 }
  stat("radar_outages")
  local id = radar.unit_number
  local job = { kind = "radar-end", entity = radar, previous = previous, surface_index = radar.surface_index, id = id }
  storage.radar_outages = storage.radar_outages or {}
  storage.radar_outages[id] = job
  R.jobs.after(RADAR_OUTAGE_TICKS, job)
end

R.jobs.handler("radar-end", function(job)
  if job.id and storage.radar_outages then
    local current = storage.radar_outages[job.id]
    if current and current ~= job then return end
    storage.radar_outages[job.id] = nil
  end
  local radar = job.entity
  if not (radar and radar.valid) then return end
  local bnl = remote.interfaces["paranoidal-bnl-anomalies"]
  local magnetic = bnl and bnl.radar_magnetic_claim
    and remote.call("paranoidal-bnl-anomalies", "radar_magnetic_claim", radar)
  if not radar.valid then return end
  radar.disabled_by_script = magnetic == true or job.previous.disabled
  local status = radar.custom_status
  if status and status.label and status.label[1] == RADAR_STATUS then radar.custom_status = job.previous.status end
end)

-- A character can disappear or move between surfaces before the discharge ends.
-- An old timer must never remove a newer strike recorded under the same ID.
R.jobs.handler("character-strike-expiry", function(job)
  local hits = storage.last_player_strike
  if hits and hits[job.id] == job.struck then hits[job.id] = nil end
end)

local function expire_after(id, struck, delay)
  R.jobs.after(delay, { kind = "character-strike-expiry", id = id, struck = struck })
end

function M.reconcile_cooldowns()
  local hits = storage.last_player_strike
  if not hits then return end
  for id, struck in pairs(hits) do
    local remaining = struck + CHARACTER_COOLDOWN - game.tick
    if remaining > 0 then expire_after(id, struck, remaining) else hits[id] = nil end
  end
end

local function strike_living(target)
  if target.type == "character" then
    local id = target.unit_number
    if id then
      storage.last_player_strike = storage.last_player_strike or {}
      local last = storage.last_player_strike[id]
      if last and game.tick - last < CHARACTER_COOLDOWN then return end
      storage.last_player_strike[id] = game.tick
      expire_after(id, game.tick, CHARACTER_COOLDOWN)
    end
  end
  if random() < 0.5 then
    if target.die("neutral") then stat("kills") end
  else
    target.health = min(target.health, target.max_health * 0.1)
    target.damage(1, "neutral", "electric")
  end
end

local function shock(target)
  if not target.destructible then return end
  local kind = target.type
  if kind == "construction-robot" or kind == "logistic-robot" then
    if target.die("neutral") then stat("kills") end
  elseif kind == "character" then
    if not target.vehicle and not M.protection_active() then strike_living(target) end
  elseif kind == "unit" or kind == "unit-spawner" or (kind == "turret" and target.force.name == "enemy") then
    strike_living(target)
  end
end

local function dry_ground(surface, x, y)
  local tile = surface.get_tile(x, y)
  return tile.valid and tile.name ~= "out-of-map" and not tile.collides_with("water_tile")
end

local function strike_fire(surface, position)
  if not dry_ground(surface, position.x, position.y) then return end
  local count = 0
  if surface.create_entity { name = "prain-lightning-fire", position = position, force = "neutral" } then
    count = count + 1
  end
  local x, y = floor(position.x), floor(position.y)
  local skipped = random(4)
  for i = 1, 4 do
    if i ~= skipped and surface.valid then
      local offset = FIRE_OFFSETS[i]
      local px, py = x + offset[1] + 0.5, y + offset[2] + 0.5
      if dry_ground(surface, px, py) and surface.create_entity { name = "prain-lightning-fire",
          position = { px, py }, force = "neutral" } then
        count = count + 1
      end
    end
  end
  if count > 0 then stat("fires_lit", count) end
end

local function shock_fish(surface, target)
  if not target.destructible or not prototypes.item["raw-fish"] then return end
  local drops = surface.spill_item_stack { position = target.position,
    stack = { name = "raw-fish", count = 1, quality = target.quality }, max_radius = 2, allow_belts = false }
  if #drops > 0 and target.valid then target.die("neutral") end
end

local function heat(target)
  local oils = remote.interfaces["flammable_oils"]
  local kind = target.type
  if kind == "storage-tank" then
    if oils and oils.ignite_tank then
      remote.call("flammable_oils", "ignite_tank", target, { "flo-cause.lightning" })
    else
      target.damage(1, "neutral", "fire")
    end
  elseif COOK_TYPES[kind] and oils and oils.cook_off then
    remote.call("flammable_oils", "cook_off", target)
  end
end

local function apply(surface, position, target)
  if not (target and target.valid) then return end
  local kind = target.type
  local ignite = combustible(target)
  if target.energy > 0 then target.energy = 0 end
  if kind == "electric-pole" then
    brownout(surface, target)
  elseif kind == "radar" then
    radar_outage(target)
  elseif kind == "tree" then
    target.damage(10, "neutral", "electric")
  elseif kind == "fish" then
    shock_fish(surface, target)
  else
    shock(target)
  end
  if target.valid then heat(target) end
  if ignite and surface.valid then strike_fire(surface, position) end
end

-- Discharge: a jump to the nearest not yet hit conductor within CHAIN_RANGE, every CHAIN_DELAY ticks, sometimes forking.
local function chain_from(surface, from, left, visited, draw)
  if left <= 0 or not surface.valid then return end
  local found = surface.find_entities_filtered { position = from, radius = CHAIN_RANGE, type = CHAIN_TYPES }
  local best, best_d2
  for i = 1, #found do
    local entity = found[i]
    local id = entity.valid and entity.unit_number
    if id and not visited[id] then
      local p = entity.position
      local dx, dy = p.x - from.x, p.y - from.y
      local d2 = dx * dx + dy * dy + random() * 4
      if not best_d2 or d2 < best_d2 then best, best_d2 = entity, d2 end
    end
  end
  if not best then return end
  visited[best.unit_number] = true
  local to = hit_point(best)
  if draw then
    surface.create_entity { name = "prain-lightning-chain", position = from, source_position = from,
      target_position = to, duration = 9 }
  end
  shock(best)
  local fork = random() < CHAIN_FORK -- keep the roll even on the last conductor
  local remaining = left - 1
  if remaining <= 0 or not surface.valid then return end
  R.jobs.after(CHAIN_DELAY, { kind = "chain", surface_index = surface.index, x = to.x, y = to.y, left = remaining,
    visited = visited, draw = draw })
  if fork and remaining >= 2 then
    R.jobs.after(CHAIN_DELAY, { kind = "chain", surface_index = surface.index, x = to.x, y = to.y,
      left = floor(remaining / 2), visited = visited, draw = draw })
  end
end

-- On a map with a peaceful main surface, native No Enemies, or zero enemy base size, lightning is visual and audio only.
local function peaceful_map()
  local main = game.surfaces["nauvis"] or game.get_surface(1)
  if main and (main.peaceful_mode or main.no_enemies_mode) then return true end
  local controls = main and main.map_gen_settings.autoplace_controls
  local enemy_base = controls and controls["enemy-base"]
  return enemy_base ~= nil and enemy_base.size == 0
end

R.jobs.handler("chain", function(job)
  if not storage.cfg.enabled or not storage.cfg.chain or not R.surfaces.is_rain(job.surface_index) or peaceful_map() then return end
  local surface = R.surfaces.get(job.surface_index)
  if surface then chain_from(surface, { x = job.x, y = job.y }, job.left, job.visited, job.draw) end
end)

-- [2.0] A scripted strike. opts.visible: draw it and play it to the players (opts.players); otherwise only effects.
-- On a peaceful map no effects: no damage, fire, brownout, drained buffers, chain or lightning rod charge.
function M.strike(surface, position, opts)
  opts = opts or {}
  local surface_index = surface.index
  local harmless = peaceful_map()
  local rod, spec
  if not harmless then rod, spec = R.rods.find(surface, position) end
  local target = rod or find_target(surface, position)
  local ground = position
  local hit = { x = position.x, y = position.y }
  if target then
    ground = target.position
    hit = hit_point(target)
  end
  stat("strikes")
  if opts.visible then
    draw_bolt(surface, ground, hit)
    R.thunder.notify(surface, hit, true, opts.players or R.players.on_surface(surface.index))
  end
  local energy = 0
  if harmless then
    -- peaceful map: the flash and the thunder only
  elseif rod then
    stat("rod_hits")
    energy = R.rods.hit(rod, spec)
    if spec.mode == "attract" and storage.cfg.chain then
      local visited = {}
      if rod.valid and rod.unit_number then visited[rod.unit_number] = true end
      chain_from(surface, hit, ROD_CHAIN_JUMPS, visited, opts.visible)
    end
  else
    apply(surface, ground, target)
    if not target and surface.valid and dry_ground(surface, ground.x, ground.y) and random() < 0.15 then
      strike_fire(surface, ground) -- dry grass near the point
    end
    if storage.cfg.chain then
      local visited = {}
      if target and target.valid and target.unit_number then visited[target.unit_number] = true end
      chain_from(surface, hit, CHAIN_JUMPS, visited, opts.visible)
    end
  end
  script.raise_event(events.on_lightning_strike, {
    surface_index = surface_index, position = { x = ground.x, y = ground.y },
    target = target and target.valid and target or nil, attractor = rod and rod.valid and rod or nil, energy = energy,
  })
end

--[[ [2.1] Engine strike of Dynamic Rain (needs "prain-lightning" from the [2.1] block of data-final-fixes.lua):
function M.strike(surface, position, opts)
  surface.execute_lightning { name = "prain-lightning", position = position }
end
-- control.lua: script.on_event(defines.events.on_script_trigger_effect, R.lightning.on_script_trigger_effect)
function M.on_script_trigger_effect(event)
  if event.effect_id ~= "prain-lightning-strike" then return end
  local surface = game.surfaces[event.surface_index]
  local target = event.target_entity
  local position = event.target_position or (target and target.valid and target.position)
  if not (surface and position) then return end
  stat("strikes")
  R.thunder.notify(surface, position, true, R.players.on_surface(surface.index))
  apply(surface, position, target)
  if storage.cfg.chain then chain_from(surface, position, CHAIN_JUMPS, {}, true) end
end
--]]

return M

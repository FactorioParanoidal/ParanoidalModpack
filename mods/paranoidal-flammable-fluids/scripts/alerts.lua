-- Map alerts and chat messages: what caught fire and why. Off with the "flo-map-alerts" setting.
local FO = require("scripts.registry")
local C = require("scripts.config")

local M = {}
FO.alerts = M

local ICONS = {
  fire = { type = "virtual", name = "signal-fire" },
  tank = { type = "item", name = "storage-tank" },
  cookoff = { type = "item", name = "explosives" },
  toxic = { type = "virtual", name = "signal-skull" },
}
local FALLBACK = { type = "virtual", name = "signal-alert" }

local function icon(kind)
  local signal = ICONS[kind]
  local exists = signal.type == "item" and prototypes.item[signal.name] or
      (signal.type == "virtual" and prototypes.virtual_signal[signal.name])
  return exists and signal or FALLBACK
end

local function enabled()
  return settings.global["flo-map-alerts"].value
end

local function gps(surface, pos)
  return string.format("[gps=%d,%d,%s]", math.floor(pos.x), math.floor(pos.y), surface.name)
end

-- Owners' players; for neutral/enemy property (ruins) everybody.
local function audience(force)
  if not (force and force.valid) then return nil end
  local name = force.name
  if name ~= "neutral" and name ~= "enemy" and name ~= "AbandonedRuins:enemy" then return force end
end

local function players_of(force)
  local owner = audience(force)
  return owner and owner.connected_players or game.connected_players
end

-- Do not suppress a second team's warning or broadcast an offline team's location.
local function fresh(kind, surface, pos, force)
  local seen = storage.alert_seen
  if not seen then
    seen = { n = 0 }
    storage.alert_seen = seen
  end
  local tick = game.tick
  local owner = audience(force)
  local key = string.format("%s:%d:%d:%d:%d", kind, owner and owner.index or 0, surface.index,
    math.floor(pos.x / 32), math.floor(pos.y / 32))
  local last = seen[key]
  if last and tick - last < C.ALERT_COOLDOWN then return false end
  seen[key] = tick
  if not last then seen.n = seen.n + 1 end
  if seen.n > 200 and tick >= (storage.alert_next_purge or 0) then
    storage.alert_next_purge = tick + C.ALERT_COOLDOWN -- no repeated rebuild during a burst
    local fresh_seen = { n = 0 }
    for k, t in pairs(seen) do
      if k ~= "n" and tick - t < C.ALERT_COOLDOWN then
        fresh_seen[k] = t
        fresh_seen.n = fresh_seen.n + 1
      end
    end
    storage.alert_seen = fresh_seen
  end
  return true
end

local function alert(players, target, kind, message)
  if not (target and target.valid) then return end
  local signal = icon(kind)
  for _, player in pairs(players) do
    player.add_custom_alert(target, signal, message, true)
  end
end

local function remove(players, entity, kind, message)
  local filter = { entity = entity, type = defines.alert_type.custom, icon = icon(kind), message = message }
  for _, player in pairs(players) do player.remove_alert(filter) end
end

local function say(players, message)
  for _, player in pairs(players) do player.print(message) end
end

local function relay(force, surface, position, message)
  local sandbox = remote.interfaces["blueprint-sandboxes"]
  if force and force.valid and sandbox and sandbox.relay_base_alert then
    remote.call("blueprint-sandboxes", "relay_base_alert", force.index, message, surface.index, position, true)
  end
end

function M.explosion(rec, flame)
  if not enabled() or not fresh("fire", rec.surface, rec.position, rec.force) then return end
  local players = players_of(rec.force)
  local message = { "flo-alert.fire", rec.what or { "flo-alert.unknown" }, rec.cause or { "flo-cause.unknown" } }
  alert(players, flame, "fire", message)
  relay(rec.force, rec.surface, rec.position, message)
  if rec.catastrophe then
    say(players, { "", { "flo-alert.catastrophe", rec.what or { "flo-alert.unknown" } }, " ", gps(rec.surface, rec.position) })
  end
end

-- Refresh only the panel warning, not the initial chat/sound. The tank scheduler owns its lifetime.
function M.refresh_tank(entity, ticks_left)
  if not (entity and entity.valid) then return end
  local players = players_of(entity.force)
  remove(players, entity, "tank")
  if enabled() then
    alert(players, entity, "tank", { "flo-alert.tank", entity.localised_name, math.ceil(ticks_left / 60) })
  end
end

function M.tank(entity, ticks, cause)
  if not enabled() then return end
  local players = players_of(entity.force)
  local seconds = math.ceil(ticks / 60)
  M.refresh_tank(entity, ticks)
  relay(entity.force, entity.surface, entity.position, { "flo-alert.tank", entity.localised_name, seconds })
  say(players, { "", { "flo-alert.tank-chat", entity.localised_name, cause or { "flo-cause.unknown" }, seconds }, " ",
    gps(entity.surface, entity.position) })
end

function M.tank_smoke(entity, ticks_left)
  if not enabled() then return end
  say(players_of(entity.force), { "", { "flo-alert.tank-smoke", math.ceil(ticks_left / 60) }, " ",
    gps(entity.surface, entity.position) })
end

local function tank_out(entity, key)
  local players = players_of(entity.force)
  remove(players, entity, "tank")
  if not enabled() then return end
  say(players, { "", { key, entity.localised_name }, " ", gps(entity.surface, entity.position) })
end

function M.tank_saved(entity)
  tank_out(entity, "flo-alert.tank-saved")
end

function M.tank_extinguished(entity, by_water)
  tank_out(entity, by_water and "flo-alert.tank-doused" or "flo-alert.tank-extinguished")
end

function M.cookoff_stopped(entity)
  remove(players_of(entity.force), entity, "cookoff", { "flo-alert.cookoff", entity.localised_name })
end

function M.cookoff(entity)
  if not enabled() or not fresh("cookoff", entity.surface, entity.position, entity.force) then return end
  local players = players_of(entity.force)
  local message = { "flo-alert.cookoff", entity.localised_name }
  alert(players, entity, "cookoff", message)
  relay(entity.force, entity.surface, entity.position, message)
  say(players, { "", { "flo-alert.cookoff", entity.localised_name }, " ", gps(entity.surface, entity.position) })
end

function M.toxic(entity, cloud)
  if not enabled() or not fresh("toxic", entity.surface, entity.position, entity.force) then return end
  local players = players_of(entity.force)
  local message = { "flo-alert.toxic", entity.localised_name }
  alert(players, cloud, "toxic", message)
  relay(entity.force, entity.surface, entity.position, message)
  say(players, { "", { "flo-alert.toxic", entity.localised_name }, " ", gps(entity.surface, entity.position) })
end

function M.pipe(entity, fluid)
  if not enabled() or not fresh("pipe-heat", entity.surface, entity.position, entity.force) then return end
  local players = players_of(entity.force)
  local message = { "flo-alert.pipe-heat", entity.localised_name,
    prototypes.fluid[fluid.name].localised_name, math.floor(fluid.temperature + 0.5) }
  alert(players, entity, "fire", message)
  relay(entity.force, entity.surface, entity.position, message)
  say(players, { "", message, " ", gps(entity.surface, entity.position) })
end

function M.trap(flame)
  if not enabled() or not (flame and flame.valid) then return end
  alert(game.connected_players, flame, "fire", { "flo-alert.trap" })
end

return M

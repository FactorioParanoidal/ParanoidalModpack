local vehicles = require("vehicles")
local M = {setting = "SFX_alternate_effect"}
local alternate
local sin, tau = math.sin, 2 * math.pi

function M.read_settings()
  alternate = settings.global[M.setting].value
end

-- Offsets are in tiles, after projecting one tick of movement. Preserve the
-- distinct initial double flash and the next seven ticks of trailing smoke.
local offsets = {
  character = {initial = {0, -0.68}, trail = {0, -0.8}, flash = {-0.06, -0.7}},
  car = {initial = {0, -0.18}, trail = {0, -0.18}, flash = {-0.06, -0.08}},
  tank = {initial = {-0.2, -0.49}, trail = {-0.2, -0.5}, flash = {-0.22, -0.48}, big = true},
  ["spider-vehicle"] = {initial = {0, -1.58}, trail = {0, -1.7}, flash = {0, -1.58}, big = true},
}

local function live_profile(entity)
  if not (entity and entity.valid) then return end
  local health = entity.health
  if not health or health <= 0 then return end
  local kind = entity.type
  if kind == "car" and vehicles.tank(entity.name) then return offsets.tank end
  return offsets[kind]
end

local function position(entity, shift)
  local p, speed = entity.position, entity.speed or 0
  local x, y = p.x + shift[1], p.y + shift[2]
  if speed ~= 0 then
    local o = entity.orientation
    x, y = x + sin(o * tau) * speed, y + sin((o + 0.75) * tau) * speed
  end
  return {x, y}
end

local function remove_effect(record)
  local effect = record.effect
  local active = effect and effect.valid
  if active then effect.destroy() end
  record.effect = nil
  return active
end

-- Never mutate storage during on_load. Synchronize active effects on writable changes only.
function M.apply_settings()
  M.read_settings()
  for unit, record in pairs(storage.shields) do
    if (record.trail and alternate) or (not record.trail and not alternate) then
      remove_effect(record)
      storage.shields[unit] = nil
    end
  end
end

local function smoke(entity, spec, first)
  local s = {name = spec.big and "shield-effect-big" or "shield-effect",
    position = position(entity, first and spec.initial or spec.trail)}
  local surface = entity.surface
  surface.create_trivial_smoke(s)
  if first then surface.create_trivial_smoke(s) end
end

function M.hit(event)
  if event.original_damage_amount <= 0 then return end
  local e = event.entity
  local spec = live_profile(e)
  if not spec then return end
  local unit = e.unit_number
  if not unit then return end
  local grid = e.grid
  if not grid then return end
  local shield = grid.shield
  if shield < 0.1 or shield == grid.max_shield then return end
  local tick = event.tick
  local record = storage.shields[unit]
  if not record then
    record = {entity = e}
    storage.shields[unit] = record
  end
  if alternate then
    if not record.trail and record.tick and tick - record.tick <= 5 then return true end
    local repeat_hit = remove_effect(record)
    record.trail = nil
    local name = spec.big and "shield-effect-alternate-big" or "shield-effect-alternate"
    record.effect = e.surface.create_entity{
      name = repeat_hit and name .. "2" or name, position = position(e, spec.flash), force = "neutral",
    }
  else
    remove_effect(record)
    record.trail = true
    smoke(e, spec, true)
  end
  record.tick = tick
  return true
end

function M.tick(tick)
  for unit, record in pairs(storage.shields) do
    local e, fx = record.entity, record.effect
    local spec = live_profile(e)
    local age = tick - (record.tick or 0)
    if not spec then
      remove_effect(record)
      storage.shields[unit] = nil
    elseif fx and fx.valid then
      -- Smoke-with-trigger cannot be teleported across surfaces. Retire the
      -- old flash without replaying the hit or resetting the cooldown.
      if fx.surface ~= e.surface or not fx.teleport(position(e, spec.flash)) then remove_effect(record) end
    elseif record.trail and not alternate and age < 7 then
      smoke(e, spec, false)
    elseif record.trail or age > 5 then
      storage.shields[unit] = nil
    end
  end
end
return M

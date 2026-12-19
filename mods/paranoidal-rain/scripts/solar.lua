-- Solar power while it rains: the surface property "solar-power" is set to prain-solar-percent of the value it had
-- when the rain began (75 % by default) and restored exactly afterwards (baseline read at the start, Real Rain).
-- -1 turns the effect off.
local R = require("scripts.registry")

local M = {}
R.solar = M

local PROPERTY = "solar-power"

local function st(index)
  storage.solar = storage.solar or {}
  local s = storage.solar[index]
  if not s then
    s = { active = false }
    storage.solar[index] = s
  end
  return s
end

local function reset(surface, s)
  if s.active and surface and surface.valid and type(s.baseline) == "number" then
    surface.set_property(PROPERTY, s.baseline)
  end
  s.active, s.baseline, s.applied = false, nil, nil
end

function M.sync(index, surface, raining)
  local percent = storage.cfg.solar_percent
  if not raining or percent < 0 or not storage.cfg.enabled then
    local s = storage.solar and storage.solar[index]
    if s then
      reset(surface, s)
      storage.solar[index] = nil
    end
    return
  end
  local s = st(index)
  if not s.active then
    s.baseline = surface.get_property(PROPERTY)
    if type(s.baseline) ~= "number" then return end
  end
  local target = s.baseline * percent / 100
  if not s.active or s.applied ~= target then
    surface.set_property(PROPERTY, target)
    s.active, s.applied = true, target
  end
end

-- Read-only. A permanent consumer must not copy our temporary discount into another surface.
function M.base_power(index)
  local surface = type(index) == "number" and game.surfaces[index]
  if not surface or not surface.valid then return end
  local s = storage.solar and storage.solar[index]
  if s and s.active and type(s.baseline) == "number" then return s.baseline end
  return surface.get_property(PROPERTY)
end

-- A rename can revoke eligibility without deleting the surface. Return its baseline
-- immediately; retain the exact baseline of every still-wet surface across settings changes.
function M.reconcile()
  if not storage.solar then return end
  for index in pairs(storage.solar) do
    local surface = game.surfaces[index]
    if surface then M.sync(index, surface, R.weather.is_raining(index))
    else storage.solar[index] = nil end
  end
end

function M.forget(index)
  if storage.solar then storage.solar[index] = nil end
end

return M

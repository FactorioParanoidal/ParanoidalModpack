-- Damage is already scaled by the shooter's research. Apply each secondary
-- victim's resistance once, not the resistance of the previous link.
local M = {}
local fractions = {0.60, 0.35, 0.20}
local chaining = false

-- Distinct Lua wrappers may represent the same entity. Compare the few
-- previous targets with LuaEntity equality, not raw table-key identity.
local function already_hit(seen, entity)
  for _, previous in ipairs(seen) do if previous == entity then return true end end
  return false
end

local function nearest(surface, from, force, seen)
  local best, distance
  for _, e in pairs(surface.find_entities_filtered{position = from, radius = 8}) do
    if e.valid and e.is_entity_with_health and e.destructible and e.is_military_target
        and e.health > 0 and force.is_enemy(e.force) and not already_hit(seen, e) then
      local p = e.position
      local d = (p.x-from.x)^2 + (p.y-from.y)^2
      if not best or d < distance then best, distance = e, d end
    end
  end
  return best
end

function M.damaged(event)
  local first = event.entity
  if not (first and first.valid) then return end
  if first.name == "pd-relic-champion-banner" and event.final_damage_amount > 0 then
    local L = storage.legend
    local r = L and L.relics and L.relics[first.unit_number]
    if r then r.repair_after = event.tick + 20 * 60 end
  end
  local source = event.cause
  if chaining or not (source and source.valid and source.name == "pd-relic-prism-turret")
      or event.damage_type.name ~= "laser" or event.original_damage_amount <= 0
      or not source.force.is_enemy(first.force) then return end
  local surface, force, from = first.surface, source.force, first.position
  local seen = {first}
  for _, fraction in ipairs(fractions) do
    if not (source.valid and surface.valid and source.surface == surface) then break end
    local target = nearest(surface, from, force, seen)
    if not target then break end
    seen[#seen+1] = target
    local to = target.position
    if prototypes.entity["pd-relic-prism-beam"] then
      surface.create_entity{name = "pd-relic-prism-beam", position = from,
        source_position = from, target_position = to, duration = 10, force = force}
    end
    -- LuaEntity.damage raises on_entity_damaged synchronously.
    chaining = true
    target.damage(event.original_damage_amount * fraction, force, "laser", source, source)
    chaining = false
    from = to
  end
end

return M

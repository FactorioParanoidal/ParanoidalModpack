local quality = require("runtime.quality")
local factions = require("runtime.factions")
local territories = require("runtime.territories")
local M = {}
local supers = settings.startup["bobmods-enemies-superspawner"].value
local vanilla = {["biter-spawner"] = true, ["spitter-spawner"] = true}
local worms = {["small-worm-turret"] = true, ["medium-worm-turret"] = true, ["big-worm-turret"] = true,
  ["behemoth-worm-turret"] = true}
local generated = {"biter-spawner", "spitter-spawner", "small-worm-turret", "medium-worm-turret", "big-worm-turret"}
local function enemy(entity)
  return entity and entity.valid and entity.force.name == "enemy" and entity.surface.name == "nauvis"
end
local function track(state, entity)
  if not enemy(entity) or entity.type ~= "unit-spawner" then return end
  local faction, id = state.spawner_faction[entity.name], entity.unit_number
  if not faction or not id or state.census[id] then return end
  script.register_on_object_destroyed(entity)
  state.census[id] = faction
  local counts = state.nauvis_faction_table
  counts[faction] = counts[faction] + 1
end
function M.retire(state, id)
  local name = state.census and state.census[id]
  if not name then return end
  state.census[id] = nil
  local counts = state.nauvis_faction_table
  counts[name] = math.max(0, counts[name] - 1)
  return true
end
function M.died(event)
  local state, entity = storage.bobmods.enemies, event.entity
  if enemy(entity) and M.retire(state, entity.unit_number) then territories.retire(state.faction_flags, entity) end
end

-- Create quietly before retiring the donor. An unavailable or unplaceable
-- variant leaves the source alive. Publish only after committing the count;
-- a synchronous listener may destroy the new base or change its force.
local function replace(state, old, target, requested_quality, initial)
  local prototype = prototypes.entity[target]
  if not prototype or prototype.type ~= old.type then return end
  local new = old.surface.create_entity{
    name = target, position = old.position, force = old.force, quality = requested_quality or old.quality,
    move_stuck_players = not initial, spawn_decorations = false, raise_built = false,
  }
  if not (new and new.valid) then return end
  local id = old.unit_number
  local health = old.get_health_ratio()
  if health and health > 0 and health < 1 and new.health then new.health = new.health * health end
  if not old.destroy() then new.destroy(); return end
  if id then M.retire(state, id) end
  track(state, new)
  local new_id = new.unit_number
  script.raise_script_built{entity = new}
  if not enemy(new) then M.retire(state, new_id) end
  return true
end
function M.recount(state, initial)
  state.census = {}
  local surface = game.surfaces.nauvis
  if not surface then state.faction_flags = {}; return end
  local existing = surface.find_entities_filtered{type = "unit-spawner", force = "enemy"}
  for _, entity in ipairs(existing) do
    if enemy(entity) then
      if initial and game.tick > 600 and vanilla[entity.name] then
        if not replace(state, entity, "bob-0-" .. entity.name, nil, true) then track(state, entity) end
      else track(state, entity) end
    end
  end
  factions.unlock(state, game.forces.enemy.get_evolution_factor(surface))
end
local function choose(flag)
  local list = flag.factions
  return list[2] and list[math.random(#list)] or list[1]
end
local function spawner(state, entity, flag, evo)
  if not enemy(entity) or not vanilla[entity.name] then return end
  local unlocked = #state.nauvis_faction_unlock_table > 1
  local faction = unlocked and choose(flag) or "basic"
  local prefix = evo < 0.5 and "bob-0-" or "bob-"
  if faction ~= "basic" then prefix = prefix .. faction .. "-" end
  local kind
  if unlocked and evo >= 0.8 and supers then
    local roll = math.random(11)
    kind = roll <= 5 and "biter" or roll <= 10 and "spitter" or "super"
  else kind = math.random(2) == 2 and "biter" or "spitter" end
  local q = unlocked and quality.roll(flag) or nil
  if not replace(state, entity, prefix .. kind .. "-spawner", q) then track(state, entity) end
end
local function worm_tier(evo)
  if evo >= 0.95 then return 9 - math.random(4) end
  if evo >= 0.9 then return 8 - math.random(4) end
  if evo >= 0.8 then return 7 - math.random(4) end
  if evo >= 0.7 then return 6 - math.random(4) end
  if evo >= 0.6 then return 5 - math.random(4) end
  if evo >= 0.45 then return 4 - math.random(3) end
  if evo >= 0.3 then return 3 - math.random(2) end
  return 1
end
local function worm(state, entity, flag, evo)
  if not enemy(entity) or not worms[entity.name] or #state.nauvis_faction_unlock_table == 1 then return end
  local faction, tier = choose(flag), worm_tier(evo)
  local size = factions.tiers[tier]
  local q = quality.roll(flag)
  local name
  if faction == "basic" then
    if tier == 1 then return end
    local base = tier == 2 or tier == 3 or tier == 7
    name = (base and "" or "bob-") .. size .. "-worm-turret"
  else name = "bob-" .. size .. "-" .. faction .. "-worm-turret" end
  replace(state, entity, name, q)
end
function M.chunk(event)
  local surface = event.surface
  if surface.name ~= "nauvis" then return end
  local found = surface.find_entities_filtered{area = event.area, name = generated, force = "enemy"}
  if not found[1] then return end
  local state = storage.bobmods.enemies
  -- Compact bases into the already visited part of the result array. Classify
  -- everything before raising build events: a listener may remove a later unit.
  local bases, turrets = 0, nil
  for i, entity in ipairs(found) do
    if vanilla[entity.name] then
      bases = bases + 1
      if bases ~= i then found[bases] = entity end
    else
      turrets = turrets or {}
      turrets[#turrets + 1] = entity
    end
  end
  local point = found[1].position -- first base, or first turret when there are no bases
  local evo = game.forces.enemy.get_evolution_factor(surface)
  local flag = territories.near(state.faction_flags, point, 96, bases > 0 and 64 or nil)
    or factions.determine(state, point, event.tick, evo)
  for i = 1, bases do spawner(state, found[i], flag, evo) end
  if turrets then
    for _, entity in ipairs(turrets) do worm(state, entity, flag, evo) end
  end
end
function M.arrived(event)
  local builder = event.group
  if not (builder and builder.valid) then builder = event.unit end
  if not enemy(builder) then return end
  local state = storage.bobmods.enemies
  local evo = game.forces.enemy.get_evolution_factor(builder.surface)
  if evo >= state.factions_appear then factions.determine(state, builder.position, event.tick, evo) end
end
function M.built(event)
  local entity = event.entity
  if not enemy(entity) then return end
  local state = storage.bobmods.enemies
  local nest = vanilla[entity.name]
  if not nest and not worms[entity.name] then track(state, entity); return end
  local evo, point = game.forces.enemy.get_evolution_factor(entity.surface), entity.position
  local flag = territories.near(state.faction_flags, point, 96) or factions.determine(state, point, event.tick, evo)
  if nest then spawner(state, entity, flag, evo) else worm(state, entity, flag, evo) end
end
function M.created(event)
  track(storage.bobmods.enemies, event.destination or event.entity)
end
return M

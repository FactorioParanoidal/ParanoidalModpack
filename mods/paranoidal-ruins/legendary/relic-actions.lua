-- Per-body relic actions. A charge belongs to the placed entity, not a
-- player, a position, a force or a stack in somebody's backpack.
local C = require("legendary.config")
local M = {}
local HOUR, LIFETIME = 60 * 60 * 60, 5 * 60 * 60
local MINE, SCALES = "pd-relic-minelayer", "pd-relic-themis-scales"
local BELL, SPRING = "pd-relic-funeral-bell", "pd-relic-eternal-spring"
local GAS, OIL = "angels-gas-natural-1", "crude-oil"
local function msg(key, ...) return {"pd-relic-action." .. key, ...} end

function M.release(r, tick)
  if r.ready_at and tick >= r.ready_at then
    if r.restore_mining then r.entity.minable_flag = true end
    r.ready_at, r.restore_mining = nil, nil
  end
end

local function charge(r)
  r.ready_at, r.restore_mining = game.tick + HOUR, r.entity.minable_flag
  r.entity.minable_flag = false
end

function M.clone(r, source)
  if not source or source.name ~= r.name then return end
  r.mine, r.fluid, r.reagent = source.mine, source.fluid, source.reagent
  r.cycles, r.repair_after = source.cycles, source.repair_after
  if source.ready_at then
    r.ready_at, r.restore_mining = source.ready_at, source.restore_mining
    r.entity.minable_flag = false
  end
end

-- Only plain, identical inputs. The player explicitly offers the first two
-- items in slot 1 (or one in each of slots 1 and 2). Other slots are never spent.
local function upgrade(r, exchangeable)
  local e = r.entity
  local inv = e.get_inventory(defines.inventory.chest)
  local last = inv.supports_bar() and inv.get_bar() - 1 or #inv
  local first = inv[1]
  if last < 1 or not exchangeable(first) then return msg("pair") end
  local split = first.count == 1
  local name, quality = first.name, first.quality.name
  if split and (last < 2 or not exchangeable(inv[2]) or inv[2].name ~= name or inv[2].quality.name ~= quality) then
    return msg("pair")
  end
  -- A rank is a step in the build's positive ladder, not a quality.level point.
  local ladder, current, cap = C.ladder(), quality == "normal" and 0 or nil, nil
  for i, id in ipairs(ladder) do
    if id == quality then current = i end
    if id == "unique-t5" then cap = i end
  end
  if not current or not cap or current >= cap then return msg("limit") end
  local target = ladder[math.min(current + 10, cap)]
  if not e.force.is_quality_unlocked(target) then return msg("limit") end
  local output = {name = name, quality = target, count = 1}
  local trial = game.create_inventory(1)
  local slot
  if trial[1].set_stack(output) then
    for i = 1, last do
      local dst = inv[i]
      local freed = (i == 1 and first.count <= 2) or (i == 2 and split and dst.count == 1)
      if (freed or not dst.valid_for_read) and dst.can_set_stack(output) then
        local filter = inv.supports_filters() and inv.get_filter(i)
        if not filter or trial.get_item_count_filtered(filter) > 0 then slot = i; break end
      end
    end
  end
  trial.destroy()
  -- Commit the output first. No remote call, event or speculative debit in between.
  if not slot or not inv[slot].set_stack(output) then return msg("space") end
  local function take(index, n)
    if index == slot then return end
    local stack = inv[index]
    if stack.count == n then stack.clear() else stack.count = stack.count - n end
  end
  take(1, split and 1 or 2)
  if split then take(2, 1) end
  charge(r)
  return msg("upgraded", prototypes.item[name].localised_name, prototypes.quality[target].localised_name)
end

local SOLDIERS = {"bm_fake_human_melee_3", "bm_fake_human_melee_4", "bm_fake_human_pistol_gunner_3"}
local FOLLOW_RADIUS, REGROUP_RADIUS = 3, 8

local function follow(unit, char, on_spawn)
  local ai = unit.commandable
  if not ai then return end
  if not (char and char.valid and char.surface == unit.surface and char.force == unit.force) then
    -- Don't pursue a disconnected player or a character left behind after a switch.
    local current = ai.command
    if current and current.type == defines.command.go_to_location then
      ai.set_command{type = defines.command.stop, distraction = defines.distraction.by_enemy}
    end
    return
  end

  local a, b = unit.position, char.position
  local distance2 = (a.x-b.x)^2 + (a.y-b.y)^2
  if not on_spawn and distance2 <= FOLLOW_RADIUS^2 then return end
  -- Fight nearby, but break off a chase when the summoner pulls ahead.
  local mode = distance2 > REGROUP_RADIUS^2 and defines.distraction.none or defines.distraction.by_enemy
  local current = ai.command
  if current and current.type == defines.command.go_to_location
      and current.destination_entity == char and current.distraction == mode then return end
  ai.set_command{type = defines.command.go_to_location, destination_entity = char,
    radius = FOLLOW_RADIUS, distraction = mode}
end

local function summon(r, player)
  local e, char = r.entity, player.character
  local squad = {owner = player.index, expires = game.tick + LIFETIME, members = {}}
  for _, name in ipairs(SOLDIERS) do
    if prototypes.entity[name] and prototypes.entity[name].type == "unit" then
      local pos = e.surface.find_non_colliding_position(name, e.position, 6, 0.5)
      if pos then
        local unit = e.surface.create_entity{name = name, position = pos, force = e.force}
        if unit then
          squad.members[#squad.members+1] = unit
          follow(unit, char, true)
        end
      end
    end
  end
  if #squad.members == 0 then return msg("no-squad") end
  -- Independent of the bell's lifetime: destroying the bell cannot strand an immortal squad.
  local L = storage.legend
  L.bell_squads = L.bell_squads or {}
  L.bell_squads[e.unit_number] = squad
  charge(r)
  return msg("summoned", #squad.members)
end

function M.squads(L, tick)
  for id, squad in pairs(L.bell_squads) do
    local expired, live = tick >= squad.expires, false
    local player = game.get_player(squad.owner)
    local char = player and player.connected and player.character
    for _, unit in ipairs(squad.members) do
      if unit.valid then
        if expired then unit.destroy()
        else
          live = true
          follow(unit, char)
        end
      end
    end
    if not live then L.bell_squads[id] = nil end
  end
end

function M.flow(r)
  local e, name = r.entity, r.fluid or OIL
  r.flow = 0
  if not prototypes.fluid[name] or e.fluids_count < 1 then return end
  -- Never flush a connected pipeline just because the user toggled the spring.
  local stored = e.get_fluid(1)
  if stored and stored.name ~= name then return end
  if e.has_fluid_segment(1) then
    local pipe = e.get_fluid_segment_fluid(1)
    if pipe and pipe.name ~= name then return end
  end
  r.flow = e.insert_fluid{name = name, amount = 1200}
end

local function select_mine(r, types)
  local force, selected = r.entity.force, r.mine == nil
  for _, name in ipairs(types) do
    if selected then
      local recipe = force.recipes[name]
      if recipe and recipe.enabled then
        r.mine, r.mine_failed = name, nil
        return msg("mine", prototypes.item[name].localised_name)
      end
    elseif name == r.mine then selected = true end
  end
  r.mine, r.mine_failed = nil, nil
  return msg("auto")
end

function M.activate(event, api)
  if event.in_gui then return end
  local player = game.get_player(event.player_index)
  local e = player and player.selected
  if not (e and e.valid) then return end
  local name = e.name
  if name ~= MINE and name ~= SCALES and name ~= SPRING and name ~= BELL then return end
  local L = storage.legend
  local r = L and L.relics and L.relics[e.unit_number]
  local char = player.character
  if not (r and r.entity == e and char and char.valid and e.force == player.force
      and char.surface == e.surface and char.can_reach_entity(e)) or e.to_be_deconstructed() then
    player.print(msg("reach")); return
  end
  M.release(r, game.tick)
  local response
  if r.ready_at then response = msg("wait", math.ceil((r.ready_at - game.tick) / 60))
  elseif name == SCALES then response = upgrade(r, api.exchangeable)
  elseif name == BELL then response = summon(r, player)
  elseif name == MINE then response = select_mine(r, api.mine_names())
  else
    local fluid = r.fluid == GAS and OIL or GAS
    if prototypes.fluid[fluid] then
      r.fluid, r.flow = fluid, nil
      response = msg("fluid", prototypes.fluid[fluid].localised_name)
    else response = msg("unavailable") end
  end
  player.print(response)
end

return M

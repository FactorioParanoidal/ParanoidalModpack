-- Her own errands, now and then, while the engineer stands about in a quiet spot: she checks an idle machine and says
-- what is wrong with it (technical debt), rummages in a wreck or a ruin's chest (memory cards turn up there), or just
-- looks round the base. Half a minute at most; she drops it when he walks off or enemies come near.
local shared = require("nane.shared")
local speech = require("nane.script.speech")
local chatter = require("nane.script.chatter")
local memory = require("nane.script.memory")
local motion = require("nane.script.motion")
local sandbox = require("nane.script.sandbox")

local errands = {}

local minute = 3600
local gaps = {often = {3, 5}, rare = {5, 9}, silent = {6, 10}}  -- minutes between errands
local scan_radius = 40
local errand_ticks = 45 * 60
local leash = 40                 -- he walks farther than that from her: she comes back

local machine_types = {"assembling-machine", "furnace", "mining-drill", "lab"}
local S = defines.entity_status
-- Status -> locale key of [nan-e-debt] and how much it matters.
local debt =
{
  [S.not_plugged_in_electric_network] = {"not_plugged", 5},
  [S.no_power] = {"no_power", 5},
  [S.no_recipe] = {"no_recipe", 4},
  [S.no_minable_resources] = {"no_minable_resources", 4},
  [S.no_fuel] = {"no_fuel", 3},
  [S.missing_required_fluid] = {"missing_fluid", 3},
  [S.fluid_ingredient_shortage] = {"missing_fluid", 2},
  [S.no_input_fluid] = {"missing_fluid", 2},
  [S.low_power] = {"low_power", 2},
  [S.full_output] = {"full_output", 2},
  [S.no_research_in_progress] = {"no_research", 2},
  [S.item_ingredient_shortage] = {"no_ingredients", 1},
  [S.no_ingredients] = {"no_ingredients", 1},
  [S.missing_science_packs] = {"missing_science", 1}
}
errands.debt_keys = {"not_plugged", "no_power", "no_recipe", "no_minable_resources", "no_fuel", "missing_fluid",
  "low_power", "full_output", "no_research", "no_ingredients", "missing_science"}

local distance = function(a, b)
  local dx, dy = a.x - b.x, a.y - b.y
  return math.sqrt(dx * dx + dy * dy)
end

-- The machines round the engineer and what is wrong with them; kept for the window's summary.
errands.scan = function(data, player, char)
  local counts, candidates, total = {}, {}, 0
  local found = char.surface.find_entities_filtered{position = char.position, radius = scan_radius,
    force = player.force, type = machine_types, limit = 400}
  for _, entity in ipairs(found) do
    local entry = debt[entity.status]
    if entry and not entity.to_be_deconstructed() then
      counts[entry[1]] = (counts[entry[1]] or 0) + 1
      total = total + entry[2]
      candidates[#candidates + 1] = {entity = entity, key = entry[1], upto = total}
    end
  end
  data.scan = {tick = game.tick, counts = counts, machines = #found}
  return candidates, total
end

local quiet_spot = function(player, char)
  if player.vehicle or player.walking_state.walking then return false end
  return not char.surface.find_nearest_enemy{position = char.position, max_distance = 30, force = player.force}
end

function errands.cancel(data)
  if data.task and data.task.carrying then data.pending_cards = (data.pending_cards or 0) + 1 end
  data.task, data.moving, data.motion = nil, nil, nil
end

local begin = function(data, kind, target, position, radius)
  errands.cancel(data)
  data.task = {kind = kind, target = target, position = position, deadline = game.tick + errand_ticks, phase = "go"}
  motion.go(data, position, radius)
end

local start_inspect = function(data, player, candidates, total)
  -- The same random ticket and entity order as the old expanded list, without repeated rows.
  local ticket, lo, hi = math.random(total), 1, #candidates
  while lo < hi do
    local mid = math.floor((lo + hi) / 2)
    if ticket <= candidates[mid].upto then hi = mid else lo = mid + 1 end
  end
  local choice = candidates[lo]
  local entity = choice.entity
  local box = entity.prototype.collision_box
  local size = math.max(box.right_bottom.x - box.left_top.x, box.right_bottom.y - box.left_top.y)
  begin(data, "inspect", entity, entity.position, size / 2 + 1)
  data.task.key = choice.key
  chatter.occasion(data, player, "debt-go", {"nan-e.debt-go"}, "neutral", 15 * minute)
  return true
end

local function searchable(entity, player)
  local name = entity.name
  return name ~= shared.husk and name:find("paranoidal-shipwreck-mining-", 1, true) ~= 1 and (name:find("wreck", 1, true)
    or entity.type == "container" and entity.force ~= player.force and not entity.force.get_friend(player.force))
end

local start_search = function(data, player, char)
  local candidates = {}
  for _, entity in pairs(char.surface.find_entities_filtered{position = char.position, radius = scan_radius,
    type = {"simple-entity", "simple-entity-with-owner", "container"}, limit = 200}) do
    if searchable(entity, player) then
      candidates[#candidates + 1] = entity
    end
  end
  if #candidates == 0 then return false end
  local target = candidates[math.random(#candidates)]
  begin(data, "search", target, target.position, 2)
  chatter.occasion(data, player, "search-go", {"nan-e.search-go"}, "neutral", 20 * minute)
  return true
end

local start_wander = function(data, player, char)
  local around = char.surface.find_entities_filtered{position = char.position, radius = 30, force = player.force,
    type = machine_types, limit = 50}
  if #around == 0 then return false end
  local target = around[math.random(#around)]
  begin(data, "wander", nil, target.position, 3)
  return true
end

-- When she is free near him: perhaps an errand. Returns whether one started.
errands.maybe_start = function(data, player, char)
  if game.tick < (data.next_errand or 0) then return false end
  local mode = chatter.mode(player)
  local gap = gaps[mode] or gaps.rare
  data.next_errand = game.tick + math.random(gap[1] * 60, gap[2] * 60) * 60
  if not player.mod_settings[shared.settings.errands].value then return false end
  if not quiet_spot(player, char) then return false end
  local candidates, total = errands.scan(data, player, char)
  local roll = math.random()
  if roll < 0.55 and chatter.allowed(data, player) then
    if total > 0 then
      return start_inspect(data, player, candidates, total)
    end
    chatter.occasion(data, player, "debt-none", {"nan-e.debt-none"}, "surprised", 60 * minute)
    return false
  elseif roll < 0.85 then
    return start_search(data, player, char)
  end
  return start_wander(data, player, char)
end

-- Started from the outside (the remote interface): "inspect", "search" or "wander".
errands.force_start = function(data, player, kind)
  local char = sandbox.character(player)
  if not (char and sandbox.allowed(player, data) and data.unit and data.unit.valid and data.unit.surface == char.surface) then return false end
  if kind == "inspect" then
    local candidates, total = errands.scan(data, player, char)
    return total > 0 and start_inspect(data, player, candidates, total)
  elseif kind == "search" then
    return start_search(data, player, char)
  end
  return start_wander(data, player, char)
end

function errands.deliver_pending(data, player, char)
  local unit = data.unit
  if not data.pending_cards or not (unit and unit.valid and unit.force == player.force and char == sandbox.character(player)
      and unit.surface == char.surface and distance(unit.position, char.position) <= 4) then return end
  local card = {name = shared.card, count = 1}
  if player.insert(card) == 0 then
    local dropped = char.surface.spill_item_stack{position = char.position, stack = card, allow_belts = false}
    if #dropped == 0 then return end
  end
  data.pending_cards = data.pending_cards > 1 and data.pending_cards - 1 or nil
  speech.sound(data, shared.sounds.card)
  speech.say(data, {"nan-e.search-found"}, {mood = "happy", silent = true})
end

-- Every 30 ticks while she is on an errand.
errands.update = function(data, player, char)
  local task = data.task
  local unit = data.unit
  if distance(unit.position, char.position) > leash or game.tick > task.deadline
    or (task.phase ~= "back" and not quiet_spot(player, char)) then
    errands.cancel(data)
    return
  end
  if task.kind == "search" and task.phase ~= "back" then
    local target = task.target
    if not (target and target.valid and target.surface == unit.surface and searchable(target, player)
        and target.position.x == task.position.x and target.position.y == task.position.y)
        or task.phase == "look" and distance(unit.position, target.position) > 3 then
      errands.cancel(data)
      return
    end
  end
  if task.phase == "go" then
    if task.target and not task.target.valid then
      errands.cancel(data)
      return
    end
    local reach = task.kind == "inspect" and 4 or 3
    if distance(unit.position, task.position) <= reach then
      task.phase = "look"
      task.until_tick = game.tick + (task.kind == "search" and 180 or 120)
      motion.stop(data, 200)
      if task.kind == "search" then
        speech.sound(data, shared.sounds.vacuum, true)
      end
    end
  elseif task.phase == "look" then
    if game.tick < task.until_tick then return end
    if task.kind == "inspect" then
      if task.target.valid and chatter.allowed(data, player) then
        speech.say(data, {"nan-e-debt." .. task.key .. "-" .. math.random(2), "[entity=" .. task.target.name .. "]"},
          {mood = "stern", ticks = 540})
      end
      errands.cancel(data)
    elseif task.kind == "search" then
      if memory.search_card(player.force) then
        task.carrying = true
        task.phase = "back"
        motion.track(data, char.position, 2)
      else
        chatter.occasion(data, player, "search-nothing", {"nan-e.search-nothing-" .. math.random(3)}, "neutral", 10 * minute)
        errands.cancel(data)
      end
    else
      if math.random() < 0.3 then
        chatter.occasion(data, player, "wander", {"nan-e.wander-" .. math.random(3)}, "neutral", 15 * minute)
      end
      errands.cancel(data)
    end
  elseif task.phase == "back" then
    if distance(unit.position, char.position) <= 4 then
      errands.cancel(data)
      errands.deliver_pending(data, player, char)
    else
      motion.track(data, char.position, 2)
    end
  end
end

return errands

-- Research goal shared by a force. Only fills free slots at the back of the normal
-- Factorio queue through force.add_research; never grants research or reorders player items.
local G = require("graph")
local Effects = require("effects")
local Prefs = require("prefs")
local M = {queue_slots=7}

-- Only synchronous, same-force cancellation callbacks belong to our write.
-- A nested action for another force must still observe its own cancellation.
local writing = {}
local function enter(force)
  local id = force.index
  writing[id] = (writing[id] or 0) + 1
  return id
end
local function leave(id)
  if writing[id] == 1 then writing[id] = nil else writing[id] = writing[id] - 1 end
end
function M.rewrite(force, list)
  local id = enter(force)
  force.research_queue = list
  leave(id)
end

function M.permitted(player, action)
  local group = player.permission_group
  return not group or group.allows_action(defines.input_action[action])
end

local function identify(goal)
  storage.ptt_goal_serial = (storage.ptt_goal_serial or 0) + 1
  goal.serial = storage.ptt_goal_serial
end

-- Goal messages go to the force's players who keep "goal messages in chat" on (window settings).
function M.announce(force, message)
  for _, p in pairs(force.connected_players) do
    if Prefs.peek(p.index, "chat_goal") then p.print(message) end
  end
end

local function goals()
  storage.ptt_goals = storage.ptt_goals or {}
  return storage.ptt_goals
end

function M.get(force)
  if not (force and force.valid) then return nil end
  local goal = goals()[force.index]
  if not goal then return nil end
  -- A legacy goal attached to a surviving force keeps its settings. New records have a real owner.
  if goal.force == nil then
    goal.force = force
  elseif not goal.force.valid or goal.force ~= force then
    goals()[force.index] = nil
    return nil
  end
  if not goal.serial then identify(goal) end
  return goal
end

-- A prerequisite-only update can keep both mod versions and the visible set unchanged.
local GRAPH_REVISION = 2
function M.graph(force, rebuild)
  storage.native_graphs = storage.native_graphs or {}
  local index = force.index
  local g = storage.native_graphs[index]
  if rebuild or not g or g.force ~= force or g.revision ~= GRAPH_REVISION then
    g = G.build(force.technologies, function(item)
      local proto = prototypes.item[item]
      local subgroup = proto and proto.subgroup
      return subgroup and subgroup.name == "science-pack" or false
    end)
    -- Serial of this build: background translation restarts its walk when the graph is replaced.
    storage.ptt_graph_serial = (storage.ptt_graph_serial or 0) + 1
    g.serial = storage.ptt_graph_serial
    g.revision = GRAPH_REVISION
    g.force = force
    storage.native_graphs[index] = g
  end
  return g
end

function M.plan(force, done)
  local goal = M.get(force)
  if not goal then return nil end
  return G.plan(M.graph(force), force, goal.tech, done or G.snapshot(force), false, Effects.path_units)
end

local function name_of(force, tech)
  local t = force.technologies[tech]
  return t and t.localised_name or tech
end

function M.clear(force, reason)
  local goal = M.get(force)
  if not goal then return end
  goals()[force.index] = nil
  if reason then M.announce(force, { reason, name_of(force, goal.tech) }) end
end

-- Fill free queue slots with path technologies. Candidates whose path prerequisites are
-- neither researched nor queued are skipped; the engine decides the rest.
local function fill_once(force)
  local goal = M.get(force)
  if not goal then return end
  local t = force.technologies[goal.tech]
  if not t then M.clear(force, "ptt.goal-removed"); return end
  if t.researched then M.clear(force, "ptt.goal-reached"); return end
  -- Pause stops automatic queue writes, not completion by hand or another mod.
  if goal.paused or not force.research_enabled then return end
  local queue, queued = G.queue(force)
  goal.ours = goal.ours or {}
  for n in pairs(goal.ours) do if not queued[n] then goal.ours[n] = nil end end
  if #queue >= M.queue_slots then return end
  local g = M.graph(force)
  local done = G.snapshot(force)
  local plan = G.plan(g, force, goal.tech, done, true)
  if not plan then return end
  for _, n in ipairs(plan.order) do
    if not queued[n] then
      local ready = true
      for _, p in ipairs(g.pre[n] or {}) do
        if not done[p] and not queued[p] then ready = false; break end
      end
      if ready then
        local id = enter(force)
        local ok = force.add_research(n)
        leave(id)
        -- A callback can complete this step, replace the goal or merge forces.
        if not force.valid or M.get(force) ~= goal or goal.paused then return end
        queue, queued = G.queue(force)
        if ok and queued[n] then goal.ours[n] = true end
        if #queue >= M.queue_slots then return end
        -- A rejected step with free slots must not starve independent branches.
        if ok and not queued[n] then return end
      end
    end
  end
end

-- add_research can finish a technology synchronously (Creative Mod instant research,
-- other scripts), which raises on_research_finished and calls fill again. Nested calls
-- only request another pass, so the chain runs as a loop instead of a recursion.
local filling, pending = false, {}

function M.retire_force(index)
  goals()[index] = nil
  pending[index] = nil
  if storage.native_graphs then storage.native_graphs[index] = nil end
  if storage.ptt_new then storage.ptt_new[index] = nil end
end

function M.fill(force)
  pending[force.index] = force
  if filling then return end
  filling = true
  while true do
    local index, f = next(pending)
    if not index then break end
    pending[index] = nil
    if f.valid then fill_once(f) end
  end
  filling = false
end

function M.set(force, tech, player)
  if player and (not player.valid or player.force ~= force or not M.permitted(player, 'start_research')) then return false end
  local t = force.technologies[tech]
  if not t or t.researched then return false end
  local name = player and player.valid and player.name
  if name == "" then name = nil end
  local goal = { force = force, tech = tech, by = name or nil, ours = {} }
  identify(goal)
  goals()[force.index] = goal
  M.announce(force, name and { "ptt.goal-set", name, t.localised_name }
    or { "ptt.goal-set-anonymous", t.localised_name })
  M.fill(force)
  return true
end

function M.pause(force, tech)
  local goal = M.get(force)
  if not goal or goal.paused then return end
  goal.paused = tech
  identify(goal)
  M.announce(force, { "ptt.goal-paused", name_of(force, goal.tech), name_of(force, tech) })
end

function M.resume(force)
  local goal = M.get(force)
  if not goal then return end
  goal.paused = nil
  identify(goal)
  M.fill(force)
end

-- Is `tech` still needed for the goal (part of its unresearched closure)?
function M.needed(force, tech)
  local goal = M.get(force)
  if not goal then return false end
  local done = G.snapshot(force)
  return G.closure(M.graph(force), goal.tech, done)[tech] or false
end

function M.on_finished(e)
  local force = e.research.force
  local goal = M.get(force)
  if not goal then return end
  if goal.ours then goal.ours[e.research.name] = nil end
  -- A repeatable infinite technology never becomes `researched`. The goal
  -- refers to the level the player asked for, not an endless queue reservation.
  if e.research.name == goal.tech and e.research.prototype.max_level == 4294967295 then
    M.clear(force, 'ptt.goal-reached'); return
  end
  M.fill(force)
end

-- A player removing a technology the goal needs pauses the goal (user decision).
-- Script cancellations (including this mod's queue writes) do not pause.
function M.on_cancelled(e)
  local force = e.force
  if writing[force.index] then return end
  local goal = M.get(force)
  if not goal then return end
  local needed, removed
  if e.player_index and not goal.paused then
    local done = G.snapshot(force)
    needed = G.closure(M.graph(force), goal.tech, done)
  end
  for name in pairs(e.research or {}) do
    if goal.ours then goal.ours[name] = nil end
    if needed and needed[name] and (not removed or name < removed) then removed = name end
  end
  if removed then M.pause(force, removed) else M.fill(force) end
end

function M.on_merged(event)
  M.retire_force(event.source_index)
  local destination = event.destination
  -- The destination keeps its own goal (including pause). The engine owns queue merging.
  if storage.native_graphs then storage.native_graphs[destination.index] = nil end
  local goal = M.get(destination)
  if goal and goal.ours then
    local _, queued = G.queue(destination)
    for name in pairs(goal.ours) do if not queued[name] then goal.ours[name] = nil end end
  end
  M.fill(destination)
end

function M.validate()
  for index, goal in pairs(goals()) do
    local force = game.forces[index]
    if not force then goals()[index] = nil
    elseif not force.technologies[goal.tech] then M.clear(force, "ptt.goal-removed")
    else M.fill(force) end
  end
end

return M

local Shared = require("nane.shared")
local Nanny = require("nane.script.nanny")
local Speech = require("nane.script.speech")
local Chatter = require("nane.script.chatter")
local Memory = require("nane.script.memory")
local Abilities = require("nane.script.abilities")
local Errands = require("nane.script.errands")
local Dispatch = require("nane.script.dispatch")
local View = require("nane.script.gui")
local State = require("nane.script.state")
local Sandbox = require("nane.script.sandbox")
local Menu = require("menu")

local M = {}
Memory.spawn_husk = Nanny.spawn_husk
Speech.on_said = View.on_said
Memory.on_changed = View.on_memory_changed
Nanny.on_first_meeting = function(player) Menu.open(player, "nane", "nanny") end
View.on_action = function(player, action)
  if action == "service" then return Errands.round(Nanny.get(player.index),player)
  elseif action == "show-service" then
    local role,focus = Dispatch.focus(player,Nanny.get(player.index).service_note)
    if role then return Menu.open(player,role,focus) end
  elseif action == "call" then Nanny.call(player)
  elseif action == "quiet" then Nanny.toggle_quiet(player)
  elseif action == "talk" then Chatter.talk(Nanny.get(player.index), player) end
end

local foreign = {}
local function subscribe(key, id, handler)
  if foreign[key] == id then return end
  if foreign[key] then script.on_event(foreign[key], nil) end
  if id then script.on_event(id, handler) end
  foreign[key] = id
end

function M.register_foreign_events()
  local rain = remote.interfaces["paranoidal-rain"]
  local events = rain and rain.get_events and remote.call("paranoidal-rain", "get_events")
  subscribe("rain", events and events.on_lightning_strike or nil, Abilities.on_strike)
  local ruins = remote.interfaces.AbandonedRuins
  local id = ruins and ruins.get_on_ruin_spawned_event and remote.call("AbandonedRuins", "get_on_ruin_spawned_event")
  subscribe("ruins", id or nil, Memory.on_ruin_spawned)
end

-- A manual inspection has no owner while the engineer is gone. Stop the
-- movement command too, without disturbing other errands or pending cards.
function M.cancel_round(event)
  local data = Nanny.get(event.player_index)
  if data and data.task and data.task.kind == "service" then Errands.abort(data) end
end

function M.player_died(event)
  M.cancel_round(event)
  local data = Nanny.get(event.player_index)
  local player = data and game.get_player(event.player_index)
  if player and Sandbox.allowed(player, data) then data.died = true end
end

function M.player_respawned(event)
  local data = Nanny.get(event.player_index)
  local player = game.get_player(event.player_index)
  if data and data.died and player and data.status == "active" and Sandbox.allowed(player, data) then
    data.died = nil
    Chatter.occasion(data, player, "died", {"nan-e.died-" .. math.random(2)}, "stern", 10 * 3600)
  end
end

local memory_tech = {}
for _, name in ipairs(Shared.tech.memory) do memory_tech[name] = true end

function M.research_finished(event)
  local research = event.research
  if Sandbox.force(research.force) then return end
  -- A scripted unlock also removes the chapter lock; only speech is probabilistic.
  if memory_tech[research.name] then View.on_memory_changed(research.force, "reading") end
  if event.by_script or math.random() > 0.15 then return end
  for _, player in pairs(research.force.connected_players) do
    local data = Nanny.get(player.index)
    if data and data.status == "active" and Sandbox.allowed(player, data) then
      Chatter.occasion(data, player, "research",
        {"nan-e.research-" .. math.random(2), "[technology=" .. event.research.name .. "]"}, "happy", 10 * 3600)
    end
  end
end

function M.second(event)
  Nanny.poll_husks(event)
  Memory.poll(event)
  Memory.poll_camps()
  Memory.poll_tags()
  Memory.poll_players()
  View.on_second()
end

-- Preserve the existing event getter and payload; achievements consume it by interface name.
remote.add_interface("nan-e", {
  get_memory_stage_event = Memory.get_memory_stage_event,
  status = function(player_index)
    local player = game.get_player(player_index)
    local data = Nanny.get(player_index)
    if not player or not Sandbox.allowed(player, data) then return nil end
    local f = Memory.force_data(player.force)
    return {
      status = data and data.status or "none",
      task = data and data.task and data.task.kind or nil,
      unit = data and data.unit and data.unit.valid and data.unit or nil,
      husk = data and data.husk and data.husk.valid and data.husk or nil,
      journal = data and #data.journal or 0,
      last_line = data and data.journal[#data.journal] and data.journal[#data.journal][2] or nil,
      fragments = f.count,
      solved = Memory.solved_count(player.force),
      decrypting = f.decrypting ~= nil,
      scan = data and data.scan or nil,
      lamp = data and data.lamp and data.lamp.valid or false,
      rod = data and data.rod and data.rod.valid and data.rod or nil,
      trail = data and #data.trail.objects or 0,
      camp = f.camp,
      epilogue = f.epilogue
    }
  end,
  axiom6 = function()
    local a6 = State.s.axiom6
    return {state = a6.state, position = a6.position, cards_due = a6.cards_due,
      husk = a6.husk and a6.husk.valid and a6.husk or nil}
  end,
  ruins = function() return {count = #State.s.ruins.list, seeded = State.s.ruins.seeded} end,
  open = function(player_index, page)
    local player = game.get_player(player_index)
    return player and Menu.open(player, "nane", page) or false
  end,
  decrypt = function(player_index)
    local player = game.get_player(player_index)
    return player and Memory.start_decrypt(player) or false
  end,
  answer = function(player_index, question, option)
    local player = game.get_player(player_index)
    return player and Memory.answer(player, question, option) or nil
  end,
  errand = function(player_index, kind)
    local player = game.get_player(player_index)
    local data = Nanny.get(player_index)
    if kind ~= "inspect" and kind ~= "search" and kind ~= "wander" then return false end
    return player and data and data.status == "active" and Errands.force_start(data, player, kind) or false
  end,
  talk = function(player_index)
    local player = game.get_player(player_index)
    local data = Nanny.get(player_index)
    return player and data and data.status == "active" and Sandbox.allowed(player, data) and Chatter.talk(data, player) or false
  end
})

return M

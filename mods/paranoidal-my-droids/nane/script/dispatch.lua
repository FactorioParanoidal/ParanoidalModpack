-- NAN-E's requested round. Read the other services' complaints without touching
-- their reservations, inventory or dispatch rights. No background searches.
local U = require("field.runtime.common")
local R = require("field.runtime.registry")
local Feedback = require("field.runtime.feedback")
local Mo = require("mo.shared")
local Droid = require("mo.script.droid")
local Speech = require("nane.script.speech")
local Chatter = require("nane.script.chatter")
local M = {}

local bay_urgency = {bin_full=5, unplugged=4, no_power=4, no_path=4, low_power=1}

local function local_entity(player,e)
  return U.valid(e) and e.force==player.force and e.surface==player.physical_surface and not e.to_be_deconstructed()
end

local function incident(player,target,id)
  if not local_entity(player,target) then return end
  if not id then
    if target.name~=Mo.dock then return end
    local status,label = Droid.alarm(target)
    return bay_urgency[status],label
  end
  local s = R.state()
  local r = s.by_id[id]
  if not r or not U.scope(r,target) or not U.scope(r,r.dock) or r.input_pending then return end
  if r.phase=="stranded" and r.body==target and not s.claims[r.body_unit] or
      r.phase=="home" and r.dock==target then
    local priority=Feedback.priority(r)
    if priority then return priority,U.label("why-"..r.reason) end
  end
end

function M.choose(player,char,radius)
  local best,id,severity,distance
  local function offer(e,number)
    if not U.valid(e) or e.surface~=char.surface then return end
    local d = U.dist(char.position,e.position)
    if d>radius^2 then return end
    local priority = incident(player,e,number)
    if priority and (not best or priority>severity or priority==severity and
        (d<distance or d==distance and e.unit_number<best.unit_number)) then
      best,id,severity,distance = e,number,priority,d
    end
  end
  for _,r in pairs(R.state().slots) do
    if r.force==player.force_index and r.surface==char.surface_index and Feedback.priority(r) then
      offer(r.phase=="stranded" and r.body or r.dock,r.id)
    end
  end
  if not severity or severity<6 then
    for _,dock in ipairs(char.surface.find_entities_filtered{name=Mo.dock,force=player.force,
        position=char.position,radius=radius,limit=32}) do offer(dock) end
  end
  return best,id
end

function M.note(data,key)
  data.service_note={caption={"nan-e-gui.service-"..key}}
end

function M.finish(data,player,task)
  local target,id = task.target,task.service_id
  local priority,reason = incident(player,target,id)
  task.phase = "done"
  if not priority then M.note(data,"cleared"); return end
  local name = target.localised_name
  local p = target.position
  local where = string.format("%.1f, %.1f",p.x,p.y)
  data.service_note = {target=target,id=id,force=player.force,surface=target.surface,
    caption={"nan-e-gui.service-report",name,where,reason}}
  rendering.draw_circle{surface=target.surface,target=target,players={player},draw_on_ground=true,
    color={1,0.64,0.14},width=3,radius=1.1,time_to_live=600}
  if Chatter.allowed(data,player) then
    Speech.say(data,{"nan-e-gui.service-notice",name,where},{mood="worried",ticks=420})
  end
end

-- A report can go stale. Focus only the exact station, never a replacement
-- at the same coordinates. Selecting its page does not authorize an order.
function M.focus(player,note)
  if not (note and note.target and note.surface==player.physical_surface and note.force==player.force and
      local_entity(player,note.target)) then return end
  if not note.id then
    if U.dist(player.physical_position,note.target.position)<=40^2 then return "mo",note.target end
    return
  end
  local r=R.state().by_id[note.id]
  if r and (r.dock==note.target or r.body==note.target) and U.scope(r,note.target) and U.scope(r,r.dock) then
    return r.role,"r"..r.id
  end
end

return M

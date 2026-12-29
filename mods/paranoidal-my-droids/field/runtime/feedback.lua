local C = require("field.shared")
local U = require("field.runtime.common")
local M = {}

-- The dock, the body and NAN-E report the same incident. An idle service
-- isn't a call for supplies; a stranded body or a blocked return always is.
local urgency = {
  ["home-full"]=5, ["unpowered"]=4, ["no-net"]=4, ["same-net"]=4, ["no-path"]=4,
  ["full"]=3, ["supply-full"]=3, ["pair-room"]=3, ["wrong-supply"]=3, ["unsupported-stack"]=3,
  ["no-pack"]=2, ["no-kit"]=2, ["no-seedling"]=2, ["no-cargo"]=2, ["no-reagents"]=2,
  ["no-port"]=1, ["choose-item"]=1, ["nursery-locked"]=1, ["nursery-grade"]=2,
}
function M.priority(r)
  if r.phase=="stranded" then return 6 end
  if r.phase=="home" and (r.enabled or r.reason=="home-full" or r.reason=="unpowered") then
    return urgency[r.reason]
  end
end

-- Use the native hover line, not a per-tick overlay or a stored render object.
local diode = defines.entity_status_diode
function M.indicate(r,incoming)
  local priority=M.priority(r)
  local colour=incoming and diode.yellow or priority and (priority>=4 and diode.red or diode.yellow) or diode.green
  local reason=incoming and "rescue-incoming" or r.reason
  local status={diode=colour,label=U.label("station-status", r.id, U.label("phase-"..r.phase), U.label("why-"..reason))}
  if U.scope(r,r.dock) then r.dock.custom_status=status end
  if U.scope(r,r.body) then r.body.custom_status=status end
  r.indicated=true
end

function M.service(r, outcome, tick)
  if (r.last_voice or -600)+600>tick then return end
  if not U.scope(r,r.body) then return end
  r.last_voice = tick
  local here=r.body.position
  local line=(outcome=="planted" or outcome=="seedlings-delivered" or outcome=="boosted") and outcome or r.role
  for _,p in pairs(r.body.force.connected_players) do
    if p.character and p.physical_surface.index==r.surface and U.dist(p.physical_position,here)<=12^2 then
      local preferences=p.mod_settings
      if preferences["bnl-field-sounds"].value then p.play_sound{path=C.sound .. r.role,position=here} end
      if preferences["bnl-field-quips"].value then
        p.create_local_flying_text{text=U.label("quip-" .. line),position=here,surface=r.body.surface,time_to_live=120}
      end
    end
  end
end
return M

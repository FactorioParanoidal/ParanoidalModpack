local C = require("field.shared")
local U = require("field.runtime.common")
local M = {}

function M.service(r, outcome, tick)
  if (r.last_voice or -600)+600>tick then return end
  if not U.scope(r,r.body) then return end
  r.last_voice = tick
  local here=r.body.position
  for _,p in pairs(r.body.force.connected_players) do
    if p.character and p.physical_surface.index==r.surface and U.dist(p.physical_position,here)<=12^2 then
      local preferences=p.mod_settings
      if preferences["bnl-field-sounds"].value then p.play_sound{path=C.sound .. r.role,position=here} end
      if preferences["bnl-field-quips"].value then
        p.create_local_flying_text{text=U.label("quip-" .. r.role),position=here,surface=r.body.surface,time_to_live=120}
      end
    end
  end
end
return M

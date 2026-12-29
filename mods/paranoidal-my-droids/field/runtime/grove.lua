-- DEW brings a cutting back intact. ASSAY can root it; actual tree growth,
-- fertility and the fate of a planted seedling belong to Bio Industries.
local C = require("field.shared")
local U = require("field.runtime.common")
local Stock = require("field.runtime.stock")
local Sandbox = require("nane.script.sandbox")
local M = {}

local plant = prototypes.item[C.seedling]
M.planting = not not (script.active_mods["Bio_Industries_2"] and plant and plant.place_result
  and plant.place_result.name == C.seedling and prototypes.recipe["bi-seedling-1"])
M.nursery = M.planting and prototypes.item[C.soil] ~= nil and prototypes.recipe[C.soil] ~= nil

function M.unlocked(force, nursery)
  if not M.planting then return false end
  local seedlings = force.recipes["bi-seedling-1"]
  if not (seedlings and seedlings.enabled) then return false end
  if not nursery then return true end
  local soil = M.nursery and force.recipes[C.soil]
  return soil and soil.enabled or false
end

function M.outdoors(dock)
  local surface = dock.surface
  if surface.platform or Sandbox.entity(dock) or surface.name:find("factory-floor", 1, true) then return false end
  local api = remote.interfaces.factorissimo
  return not (api and api.is_factorissimo_surface and remote.call("factorissimo", "is_factorissimo_surface", surface.index))
end

-- A wet cutting needs no soaking. Snapshot the weather once on reaching the tree.
function M.wet(index)
  local api = remote.interfaces["paranoidal-rain"]
  return api and api.is_raining and remote.call("paranoidal-rain", "is_raining", index) == true
end

local corners = {{-1,-1},{1,-1},{1,1},{-1,1}}
local function site(r, p)
  local surface, force = r.dock.surface, r.dock.force
  if U.dist(p,r.body.position)>3.5^2 or not U.radius("scout",r.dock.position,p) or not U.point(surface,force,p) then return end
  local tile = surface.get_tile(p)
  if tile.collides_with("water_tile") or tile.collides_with("out_of_map") or tile.prototype.mineable_properties.minable then return end
  -- Do not replace resources, blueprints, existing trees, drops or buildings.
  if surface.count_entities_filtered{position=p,radius=0.48,limit=1}>0 then return end
  return surface.can_place_entity{name=C.seedling,position=p,force=force,build_check_type=defines.build_check_type.manual}
end

-- One attempt per service slice. Settle the physical item before notifying the
-- owning mod: a raised event can immediately invalidate either body or station.
function M.step(r,j,tick)
  if tick < j.finish_at then return end
  if not M.unlocked(r.dock.force,false) then return "nursery-locked" end
  local stack = r.stock[1]
  if not Stock.plain(stack,C.seedling) then return "transfer-blocked" end
  local offset = corners[j.site]
  local p = {x=math.floor(j.point.x)+0.5+offset[1], y=math.floor(j.point.y)+0.5+offset[2]}
  j.site, j.finish_at = j.site+1, tick+60
  if site(r,p) then
    local tree = r.dock.surface.create_entity{name=C.seedling,position=p,force=r.dock.force,quality=stack.quality,
      move_stuck_players=false,create_build_effect_smoke=false,preserve_ghosts_and_corpses=true,raise_built=false}
    if U.valid(tree) then
      if stack.count==1 then stack.clear() else stack.count=stack.count-1 end
      j.planted = j.planted+1
      script.raise_script_built{entity=tree}
      if r.job~=j or r.phase~="working" or not U.scope(r,r.dock) or not U.scope(r,r.body)
          or not U.valid(r.stock) then return end
    end
  end
  if j.site>#corners or not stack.valid_for_read then
    if j.planted==0 then return "barren" end
    return stack.valid_for_read and "partial-grove" or "planted"
  end
end

return M

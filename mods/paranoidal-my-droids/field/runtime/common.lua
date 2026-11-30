local C = require("field.shared")
local M = {}

function M.valid(o) return o ~= nil and o.valid end
function M.xy(position) return {x = position.x, y = position.y} end
function M.dist(a, b)
  return (a.x - b.x)^2 + (a.y - b.y)^2
end
function M.box_dist(point, entity)
  local b = entity.bounding_box
  local dx = math.max(b.left_top.x - point.x, point.x - b.right_bottom.x, 0)
  local dy = math.max(b.left_top.y - point.y, point.y - b.right_bottom.y, 0)
  return dx*dx + dy*dy
end
function M.scope(r, e)
  return M.valid(e) and e.force.index == r.force and e.surface.index == r.surface
end
function M.radius(role, a, b)
  local def = C.role[role]
  local d = M.dist(a, b)
  return d >= def.min^2 and d <= def.max^2
end
function M.point(surf, force, position)
  local chunk = {math.floor(position.x / 32), math.floor(position.y / 32)}
  return surf.is_chunk_generated(chunk) and force.is_chunk_charted(surf, chunk)
end
function M.near(p, entity)
  return M.valid(entity) and p.character and p.character.valid and p.controller_type == defines.controllers.character
    and p.force == entity.force and p.physical_surface == entity.surface and p.can_reach_entity(entity)
end
function M.label(key, ...)
  return {C.prefix .. "ui." .. key, ...}
end

return M

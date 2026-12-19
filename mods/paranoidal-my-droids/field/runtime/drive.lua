local C = require("field.shared")
local U = require("field.runtime.common")
local M = {}

function M.clear(e)
  if U.valid(e) and e.commandable then
    e.commandable.set_command{type=defines.command.stop, distraction=defines.distraction.none}
  end
end

local function can_place(r, p)
  local e = r.dock
  local surface = e.surface
  -- Unit placement in script context is not a substitute for explicit ground support.
  local b=prototypes.entity[C.role[r.role].body].collision_box
  for x=math.floor(p.x+b.left_top.x),math.ceil(p.x+b.right_bottom.x)-1 do
    for y=math.floor(p.y+b.left_top.y),math.ceil(p.y+b.right_bottom.y)-1 do
      local tile=surface.get_tile(x,y)
      if tile.collides_with("water_tile") or tile.collides_with("out_of_map") then return false end
    end
  end
  return surface.can_place_entity{name=C.role[r.role].body, position=p, force=e.force,
    build_check_type=defines.build_check_type.script}
end

local function around(entity)
  local b, p = entity.bounding_box, entity.position
  local l, q, eps = b.left_top, b.right_bottom, 0.53
  return {{x=p.x,y=l.y-eps}, {x=q.x+eps,y=p.y}, {x=p.x,y=q.y+eps}, {x=l.x-eps,y=p.y}}
end

function M.spawn_point(r)
  for _, p in ipairs(around(r.dock)) do if can_place(r, p) then return p end end
end

local function set_course(r, dest, retry)
  if not (U.scope(r, r.body) and r.body.commandable) then return false end
  -- The native stop tolerance includes the body's half diagonal (~0.325 tiles).
  -- Keep it strictly inside our observed arrival radius (0.58), not the other way around.
  r.body.commandable.set_command{type=defines.command.go_to_location, destination=dest, radius=0.14,
    distraction=defines.distraction.none, pathfind_flags={prefer_straight_paths=true,cache=not retry}}
  return true
end

local function get_waypoints(r, spec)
  local here = r.body.position
  if spec.entity then
    if not U.valid(spec.entity) then return {} end
    local points = {}
    for i, p in ipairs(around(spec.entity)) do
      local distance=U.dist(here,p)
      if distance <= 0.58^2 or can_place(r, p) then
        points[#points+1] = {position=p, dist=distance, index=i}
      end
    end
    table.sort(points, function(a,b) return a.dist < b.dist or a.dist == b.dist and a.index < b.index end)
    local out = {}
    for _, p in ipairs(points) do out[#out+1] = p.position end
    return out
  end
  -- Survey waypoints are approximate: approach the selected spot, not an occupied tree center.
  local p = spec.point
  local points = {U.xy(p), {x=p.x,y=p.y-1.8}, {x=p.x+1.8,y=p.y}, {x=p.x,y=p.y+1.8}, {x=p.x-1.8,y=p.y}}
  local out = {}
  for _, q in ipairs(points) do
    if U.dist(here,q) <= 0.58^2 or can_place(r,q) then out[#out+1] = q end
  end
  return out
end

function M.start(r, spec, tick, deadline)
  if tick >= deadline then return false end
  local points = get_waypoints(r, spec)
  if #points == 0 then return false end
  local point = points[1]
  if not set_course(r, point) then return false end
  r.travel = {options=points, at=1, second=false, last_pos=U.xy(r.body.position),
    last_progress=tick, deadline=deadline, target=spec.entity}
  return true
end

function M.step(r, tick)
  local path = r.travel
  if not path or not U.scope(r, r.body) then return "no-path" end
  if path.target and not path.target.valid then return "target-lost" end
  local p = r.body.position
  if U.dist(p, path.options[path.at]) <= 0.58^2 then
    M.clear(r.body)
    return "arrived"
  end
  if tick >= path.deadline then return "no-path" end
  if U.dist(p, path.last_pos) >= 0.11^2 then
    path.last_pos, path.last_progress = U.xy(p), tick
  elseif tick - path.last_progress >= C.retry_ticks then
    if path.second then return "no-path" end
    path.second = true
    -- Keep one retry and the original deadline, but skip a newly obstructed alternative.
    for i=2,#path.options do
      if can_place(r,path.options[i]) then path.at=i; break end
    end
    if not set_course(r, path.options[path.at], true) then return "no-path" end
    path.last_pos, path.last_progress = U.xy(p), tick
  end
  return "travel"
end

return M

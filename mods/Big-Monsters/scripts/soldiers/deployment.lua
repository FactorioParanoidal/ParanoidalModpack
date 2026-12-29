-- Work in strips perpendicular to the approach. A gap in one line of
-- occupied chunks is not a frontier: follow the lane to the generated rim.
local deployment = {}
local directions = {{1,0}, {0,1}, {-1,0}, {0,-1}}
local offsets = {0,128,-128}
local frontier = {'wall','gate','ammo-turret','electric-turret','fluid-turret','artillery-turret',
  'radar','roboport','mining-drill','furnace','assembling-machine','boiler','generator','lab','rocket-silo'}
local weak = {'radar','electric-pole','accumulator','roboport','generator'}
local function box(p, x, y)
  return {{p.x-x,p.y-y},{p.x+x,p.y+y}}
end

local function generated(surface, p)
  return surface.is_chunk_generated{x=math.floor(p.x/32), y=math.floor(p.y/32)}
end

local function advance(p, d, length, side)
  return {x=p.x+d[1]*length-d[2]*side, y=p.y+d[2]*length+d[1]*side}
end

-- A single check covers the entire 32x32 staging area, including every
-- non-colliding adjustment. Repeat immediately before each deployment.
function deployment.clear(op)
  local p, s = op.site, op.surface
  local teams = {op.force}
  for _, name in ipairs(storage.player_forces) do
    local force = game.forces[name]
    if force and force ~= op.force then teams[#teams+1] = force end
  end
  for x = -16, 16, 32 do
    for y = -16, 16, 32 do
      if not generated(s, {x=p.x+x,y=p.y+y}) then return false end
    end
  end
  if s.count_entities_filtered{area=box(p,273,273),force=teams,limit=1} > 0 then return false end
  -- A hole in generated terrain may itself be enclosed. Probe beyond the
  -- first gap for a far wall, along the actual (possibly shifted) exit lane.
  local d = op.direction
  local corridor = box(advance(p,d,2688,0),d[1] == 0 and 32 or 2432,d[2] == 0 and 32 or 2432)
  return s.count_entities_filtered{area=corridor,force=teams,limit=1} == 0
end

function deployment.member_position(op, name)
  local p = op.site
  local start = advance(p,op.direction,math.random(7,11),math.random(-9,9))
  local pos = op.surface.find_non_colliding_position(name,start,5,0.5)
  if pos and math.abs(pos.x-p.x) <= 16 and math.abs(pos.y-p.y) <= 16 then return pos end
end

local function pick_target(op, origin, d, rim)
  if op.silo then return op.silo end
  local types = op.kind == 'sabotage' and weak or frontier
  for i = rim-9, 0, -1 do
    local p = advance(origin,d,i*32,0)
    local area = box(p,d[1] == 0 and 80 or 16,d[2] == 0 and 80 or 16)
    local choices = op.surface.find_entities_filtered{area=area,force=op.force,type=types,limit=12}
    for _, entity in ipairs(choices) do
      if entity.destructible and entity.health then return entity end
    end
  end
end

-- Probe the same tile positions as advance(..., distance, 0), rounding
-- only after the offset. The query consumes the chunk coordinates immediately.
local function find_rim(surface, origin, d)
  local chunk = {}
  for i = 1, 160 do
    local distance = 32*i
    chunk.x = math.floor((origin.x+d[1]*distance)/32)
    chunk.y = math.floor((origin.y+d[2]*distance)/32)
    if not surface.is_chunk_generated(chunk) then return i-1 end
  end
  return 160
end

local function lane(op, base, d, side)
  local s = op.surface
  local origin = advance(base,d,0,side)
  local rim = find_rim(s,origin,d)
  -- A capped probe did not find the outside. Never extrapolate past it.
  if rim < 10 or rim == 160 then return end
  local target = pick_target(op,origin,d,rim)
  if not target then return end
  local dest = target.position
  local function accept(point)
    local pos = s.find_non_colliding_position('rocket-silo',point,24,1)
    if not pos then return end
    pos = {x=math.floor(pos.x),y=math.floor(pos.y)}
    local forward = (pos.x-dest.x)*d[1] + (pos.y-dest.y)*d[2]
    if forward < 274 or math.abs((pos.y-dest.y)*d[1]-(pos.x-dest.x)*d[2]) > 80 then return end
    op.site, op.direction = pos, d
    if not deployment.clear(op) then return end
    op.target, op.destination = target, dest
    return true
  end
  for distance = 304, 560, 64 do
    local point = advance(dest,d,distance,0)
    if not generated(s,point) then break end
    if storage.spawn_near_nests then
      local near = get_pos_near_enemy_nest(s,point,op.force)
      if near ~= point and generated(s,near) and accept(near) then return true end
    end
    if accept(point) then return true end
  end
end

function deployment.choose(op)
  -- A surviving scout brings back a bearing and coordinates, not a bypass
  -- for a newly built perimeter. Try that flank under the same safety rules.
  if op.report and lane(op,op.report.position,op.report.direction,0) then return true end
  local origin = op.silo and op.silo.position or op.force.get_spawn_position(op.surface)
  local start = math.random(4)
  for _, offset in ipairs(offsets) do
    for i = 0, 3 do
      if lane(op,origin,directions[(start+i)%4+1],offset) then return true end
    end
    if op.silo then break end
  end
  op.site = nil
end

return deployment

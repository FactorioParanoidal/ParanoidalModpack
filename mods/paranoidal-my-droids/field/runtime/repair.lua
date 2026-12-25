local C = require("field.shared")
local U = require("field.runtime.common")
local Stock = require("field.runtime.stock")
local M = {}

local function in_zone(r, e)
  return U.scope(r,e) and C.repair_allowed[e.name] and e.unit_number
    and U.dist(r.dock.position,e.position) <= r.range^2
end

local function damage(r,e)
  if not in_zone(r,e) or e.to_be_deconstructed() or e.to_be_upgraded() then return 0 end
  local p = e.prototype
  if (p.repair_speed_modifier or 0) <= 0 or not e.health or e.health <= 0 then return 0 end
  return p.get_max_health(e.quality) - e.health
end

local function region(r)
  if r.split and #r.split > 0 then return table.remove(r.split) end
  local side = r.range / 2 -- 4 tiles per cell: 4x4 or 8x8 grid.
  local index = r.cell % (side*side)
  r.cell = index+1
  local p = r.dock.position
  return {x=p.x-r.range+4*(index%side), y=p.y-r.range+4*math.floor(index/side), w=4}
end

function M.pick(r, ledger, inventory, seek)
  local pack = Stock.index(inventory, Stock.repair)
  if not pack then return nil, "no-pack" end
  if not seek() then return nil, "scanning" end
  local cell = region(r)
  local found = r.dock.surface.find_entities_filtered{area={{cell.x, cell.y},{cell.x+cell.w, cell.y+cell.w}},
    name=C.repair_names, force=r.dock.force, limit=17}
  if #found > 16 and cell.w > 0.5 then
    r.split = r.split or {}
    local w = cell.w / 2
    for _, dx in ipairs({w,0}) do for _,dy in ipairs({w,0}) do
      r.split[#r.split+1] = {x=cell.x+dx,y=cell.y+dy,w=w}
    end end
    return nil, "scanning"
  end
  local best, missing = nil, 0
  for i=1, math.min(16,#found) do
    local e = found[i]
    local d = damage(r,e)
    if d > C.epsilon and not ledger[e.unit_number] and
      (d > missing or d == missing and e.unit_number < best.unit_number) then best, missing = e,d end
  end
  if not best then return nil, "scanning" end
  return {target=best, claim=best.unit_number, pack=pack}
end

function M.step(r,tick)
  local j, pack = r.job, r.stock[1]
  local e = j.target
  if not U.scope(r,e) or U.box_dist(r.body.position,e) > 1.5^2 then return "target-lost" end
  local missing = damage(r,e)
  if missing <= C.epsilon then return j.healed and "repaired" or "nothing-repair" end
  if not Stock.repair(pack) or pack.count ~= 1 then return "pack-empty" end
  if j.steps >= 12 then return "repair-limit" end
  if tick < j.step_tick then return end
  local n = math.min(24*math.min(1,e.prototype.repair_speed_modifier), missing, pack.durability/2)
  if n <= C.epsilon then return "nothing-repair" end
  local before = pack.durability
  pack.drain_durability(n*2)
  local spent = before - (pack.valid_for_read and pack.durability or 0)
  if math.abs(spent - n*2) > 0.00001 then return "transfer-blocked" end
  local hp = e.health
  e.health = hp + math.min(n,spent/2)
  j.steps, j.step_tick = j.steps+1, j.step_tick+60
  if e.health > hp then j.healed = (j.healed or 0) + e.health-hp end
  if damage(r,e) <= C.epsilon then return "repaired" end
  if not pack.valid_for_read then return "pack-empty" end
end

return M

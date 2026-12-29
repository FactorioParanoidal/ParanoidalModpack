local C = require("field.shared")
local U = require("field.runtime.common")
local Stock = require("field.runtime.stock")
local M = {}

-- Rebuilt from the final prototype set on load, not once per dispatch. Include Bob's
-- infrastructure tiers, but never wires' invisible endpoints or internal power inputs.
local names, rates = {}, {}
local function register(p)
  if not p or rates[p.name] or not p.selectable_in_game or not p.has_flag("player-creation")
    or p.has_flag("not-repairable") or (p.repair_speed_modifier or 0) <= 0 then return end
  local items = p.items_to_place_this
  if not (items and items[1]) then return end
  names[#names+1], rates[p.name] = p.name, p.repair_speed_modifier
end
for _, p in pairs(prototypes.get_entity_filtered{{filter="type",type=C.infrastructure}}) do register(p) end
-- Flow Control's public fittings AND its cursor-generated variants are tanks.
-- Use its explicit family ledger, never a partial name match on arbitrary tanks.
local function fitting(name)
  local p = prototypes.entity[name]
  if p and p.type == "storage-tank" then register(p) end
end
for _, name in ipairs{"pipe-elbow", "pipe-junction", "pipe-straight"} do fitting(name) end
local cursor = prototypes.mod_data["flow-control-cursor"]
if cursor then
  for _, family in pairs(cursor.data.families or {}) do
    for i=2,#family do fitting(family[i]) end
  end
end
for _, name in ipairs(C.docks) do register(prototypes.entity[name]) end
for name in pairs(C.ports) do register(prototypes.entity[name]) end
register(prototypes.entity[require("mo.shared").dock])

local function damage(r,e)
  if not U.scope(r,e) or not rates[e.name] or not e.unit_number then return 0 end
  local hp, max = e.health, e.max_health
  if not hp or hp<=0 or hp>=max or not e.destructible then return 0 end
  if U.dist(r.dock.position,e.position)>r.range^2 or e.to_be_deconstructed() or e.to_be_upgraded() then return 0 end
  return max-hp, max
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
  if #names == 0 then return nil, "no-infrastructure" end
  if not seek() then return nil, "scanning" end
  local cell = region(r)
  local found = r.dock.surface.find_entities_filtered{area={{cell.x, cell.y},{cell.x+cell.w, cell.y+cell.w}},
    name=names, force=r.dock.force, limit=17}
  if #found > 16 and cell.w > 0.5 then
    r.split = r.split or {}
    local w = cell.w / 2
    for _, dx in ipairs({w,0}) do for _,dy in ipairs({w,0}) do
      r.split[#r.split+1] = {x=cell.x+dx,y=cell.y+dy,w=w}
    end end
    return nil, "scanning"
  end
  -- Triage within this cell: a failing pole takes precedence over a scratched heavy wall.
  local best, deficit = nil, 0
  for i=1, math.min(16,#found) do
    local e = found[i]
    local d, max = damage(r,e)
    if d > C.epsilon and not ledger[e.unit_number] then
      local ratio = d/max
      if ratio>deficit or ratio==deficit and e.unit_number<best.unit_number then best,deficit=e,ratio end
    end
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
  -- A speed-2 pack still stitches 24 HP on a standard pipe. Better tools increase
  -- the throughput of the clamp, not the amount of health bought by one charge.
  local pulse = (18 + 3*math.min(10, pack.prototype.speed)) * rates[e.name]
  local n = math.min(72, pulse, missing, pack.durability/2)
  if n <= C.epsilon then return "nothing-repair" end
  local before = pack.durability
  pack.drain_durability(n*2)
  local spent = before - (pack.valid_for_read and pack.durability or 0)
  if spent <= C.epsilon then return "transfer-blocked" end
  local hp = e.health
  e.health = hp + math.min(n,spent/2)
  j.steps, j.step_tick = j.steps+1, j.step_tick+60
  if e.health > hp then j.healed = (j.healed or 0) + e.health-hp end
  if damage(r,e) <= C.epsilon then return "repaired" end
  if not pack.valid_for_read then return "pack-empty" end
end

return M

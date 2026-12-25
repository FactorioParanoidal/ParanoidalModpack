local deployment = require('scripts.soldiers.deployment')
local camp = {}
local function live(e) return e and e.valid end

-- All coordinates are relative to an integer grid corner. Do not clear trees,
-- flatten terrain, replace existing buildings or give a blocked site free kit.
local function build(op,key,name,x,y,direction)
  local p = {x=op.site.x+x,y=op.site.y+y}
  local spec = {name=name,position=p,force=op.team,direction=direction}
  if not prototypes.entity[name] or not op.surface.can_place_entity(spec) then return end
  local e = op.surface.create_entity(spec)
  if not live(e) then return end
  e.minable_flag, e.operable = false,false
  op.structures[#op.structures+1] = e
  op[key] = e
  return e
end

function camp.build(op, stage)
  if not live(op.engineer) or not deployment.clear(op) then return end
  if stage == 1 then
    local generator = build(op,'generator','electric-energy-interface',-2,-1)
    if generator then
      generator.electric_buffer_size = 1000000
      generator.power_production = 1000000/60
    end
    build(op,'pole','medium-electric-pole',0.5,0.5)
    build(op,'lamp','small-lamp',1.5,0.5)
  elseif stage == 2 then
    local relay = build(op,'relay','radar',2.5,-1.5)
    if relay then relay.backer_name = 'CH–0' .. op.sign end
    build(op,'store','steel-chest',1.5,2.5)
  elseif stage == 3 and op.kind ~= 'recon' then
    -- W -> E: the inserter picks up physically transported ammunition.
    for i = 1, 4 do build(op,'belt' .. i,'transport-belt',i-4.5,2.5,defines.direction.east) end
    build(op,'arm','inserter',0.5,2.5,defines.direction.west)
    local gun = build(op,'gun','gun-turret',4,2)
    if gun and prototypes.item['firearm-magazine'] then gun.insert{name='firearm-magazine',count=4} end
  end
end

function camp.online(op)
  return live(op.radio) and live(op.relay) and live(op.pole) and live(op.generator) and op.relay.energy > 0
end

local function operating(op)
  if not (live(op.store) and live(op.arm) and live(op.engineer) and camp.online(op)) then return false end
  for i = 1, 4 do if not live(op['belt' .. i]) then return false end end
  return true
end

function camp.supply(op)
  if not operating(op) or op.crates >= 12 then return end
  local ammo = op.kind == 'outpost' and 'rocket' or 'firearm-magazine'
  if not prototypes.item[ammo] then return end
  local line = op.belt1.get_transport_line(1)
  if line.insert_at_back{name=ammo,count=1} then op.crates = op.crates+1 end
end

-- The ammunition must actually have reached the field store. No implicit
-- production if an inserter, the power network or the supply belt is lost.
function camp.consume(op)
  if not operating(op) then return false end
  local ammo = op.kind == 'outpost' and 'rocket' or 'firearm-magazine'
  return prototypes.item[ammo] and op.store.remove_item{name=ammo,count=1} == 1
end

function camp.ready(op)
  if not (live(op.gun) and live(op.target) and op.target.force == op.force and prototypes.entity.rocket and operating(op)) then return false end
  local inventory = op.store.get_inventory(defines.inventory.chest)
  return inventory and prototypes.item.rocket and inventory.get_item_count('rocket') > 0
end

function camp.fire(op)
  if not camp.ready(op) then return end
  if camp.consume(op) then
    op.surface.create_entity{name='rocket',position=op.gun.position,force=op.team,source=op.gun,target=op.target,speed=0.3}
  end
end

function camp.remove(op, salvage)
  local pos = op.site
  for _, e in ipairs(op.structures) do
    if live(e) and e.force == op.team then e.destroy() end
  end
  if not salvage or not op.surface.valid then return end
  local function spill(item, count)
    if prototypes.item[item] then
      op.surface.spill_item_stack{position=pos,stack={name=item,count=count},enable_looted=true,
        allow_belts=false,max_radius=8,use_start_position_on_failure=true}
    end
  end
  spill('electronic-circuit',math.min(12,#op.members))
  spill('firearm-magazine',math.min(8,1+op.crates))
  if op.evo >= 0.6 then spill('advanced-circuit',2) end
end

return camp

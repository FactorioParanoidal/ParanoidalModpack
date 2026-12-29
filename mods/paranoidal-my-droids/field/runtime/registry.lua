local C = require("field.shared")
local U = require("field.runtime.common")
local Stock = require("field.runtime.stock")
local Drive = require("field.runtime.drive")
local Power = require("field.runtime.power")
local Field = require("field.runtime.field")
local Feedback = require("field.runtime.feedback")
local M = {}

function M.state() return storage.field_service end
function M.init()
  storage.field_service = {schema=1, next_id=0, active=0, slots={}, by_id={}, docks={}, bodies={}, reg={}, assigned={}, claims={}, views={}}
  Field.tree_list(M.state())
end

-- A retained cargo record occupies a slot but has no schedulable body. Do not initialize
-- the counter during on_load; the next normal event can persist the legacy count.
local function count_active(s)
  if s.active~=nil then return s.active end
  local n=0
  for _,r in pairs(s.slots) do if r.phase~="recovery" then n=n+1 end end
  return n
end

function M.has_service()
  local s=M.state()
  return s~=nil and count_active(s)>0
end

function M.active(s)
  if s.active==nil then s.active=count_active(s) end
  return s.active
end

function M.register(entity,r,kind,port)
  local id = script.register_on_object_destroyed(entity)
  M.state().reg[id] = {id=r.id, kind=kind, slot=port, unit=entity.unit_number}
  return id
end

function M.find(dock)
  local s=M.state()
  return U.valid(dock) and s.by_id[s.docks[dock.unit_number]] or nil
end

local function indicate(r)
  if r.phase~="recovery" then
    Feedback.indicate(r,r.phase=="stranded" and M.state().claims[r.body_unit])
  end
end

function M.mark(r,phase,reason)
  if r.phase~=phase or r.reason~=reason then
    r.phase, r.reason = phase, reason
    r.rev=r.rev+1
    indicate(r)
  end
end

function M.unclaim(r)
  local j=r.job
  if j and j.claim and M.state().claims[j.claim]==r.id then
    M.state().claims[j.claim]=nil
    local target=j.rescue and M.state().by_id[j.rescue]
    if target and target.body_unit==j.claim and target.phase=="stranded" then
      target.rev=target.rev+1
      indicate(target)
    end
  end
end

function M.unbind(r,slot)
  local p=r.ports[slot]
  if not p then return end
  local s=M.state()
  if s.assigned[p.unit]==r.id then s.assigned[p.unit]=nil end
  if p.reg then s.reg[p.reg]=nil end
  r.ports[slot]=nil
  r.rev,r.config_rev=r.rev+1,r.config_rev+1
end

function M.bind(r,slot,entity)
  if r.phase~="home" or r.job or not r.stock.is_empty() then return false,"busy" end
  if not (r.role=="courier" or r.role=="lab" or r.role=="power") or (slot~=1 and (slot~=2 or r.role~="lab")) then
    return false,"wrong-port"
  end
  if not U.valid(entity) then M.unbind(r,slot); return true end
  if not U.scope(r,entity) or not U.radius(r.role,r.dock.position,entity.position) then return false,"wrong-port" end
  local supply=r.role=="courier" and Stock.supply[entity.name]
  if not supply and entity.name~=C.role[r.role].port then return false,"wrong-port" end
  if supply and r.item and not Stock.accepts(entity.name,r.item) then return false,"wrong-supply" end
  local unit=entity.unit_number
  if r.ports[slot] and r.ports[slot].entity==entity then return true end
  if not supply and M.state().assigned[unit] then return false,"port-used" end
  M.unbind(r,slot)
  -- A shared stop is a live reference checked by validate, not another owner of
  -- the dock/bench's single on_object_destroyed registration or exclusive route.
  local port={entity=entity,unit=unit,mode="wood",supply=supply}
  r.ports[slot]=port
  if not supply then
    port.reg=M.register(entity,r,"port",slot)
    M.state().assigned[unit]=r.id
  end
  r.rev,r.config_rev=r.rev+1,r.config_rev+1
  r.wake=0
  return true
end

function M.enroll(dock)
  local s=M.state()
  if not U.valid(dock) or not C.station[dock.name] then return nil,"wrong-port" end
  if M.find(dock) then return nil,"stale" end
  local role=C.station[dock.name]
  local tech=dock.force.technologies[C.role[role].tech]
  if not (tech and tech.researched) then return nil,"research" end
  local slot
  for i=1,C.slots do if not s.slots[i] then slot=i;break end end
  if not slot then return nil,"limit" end
  local inv=Stock.chest(dock)
  local n=Stock.index(inv,Stock.plain,C.chassis)
  if not n then return nil,"no-chassis" end
  local chassis=inv[n]
  local r={id=s.next_id+1, slot=slot, dock=dock, dock_unit=dock.unit_number, rev=1, config_rev=0, job_seq=0, force=dock.force.index,
    surface=dock.surface.index, role=role, quality=chassis.quality.name, phase="home", reason="charging",
    enabled=false, energy=0, freight=0, range=8, cell=0, ports={}, mode="wood", next_port=1,
    last_tick=game.tick, wake=game.tick, old_minable=dock.minable_flag, last_pos=U.xy(dock.position)}
  local spawn=Drive.spawn_point(r)
  if not spawn then return nil,"no-place" end
  local body=dock.surface.create_entity{name=C.role[role].body, position=spawn, force=dock.force,
    quality=chassis.quality, create_build_effect_smoke=false, snap_to_grid=false, raise_built=false}
  if not (U.valid(body) and body.commandable and U.scope(r,body)) then
    if U.valid(body) then body.destroy() end
    return nil,"no-place"
  end
  local input=dock.surface.create_entity{name=role=="power" and C.charge_power or C.charge,
    position=dock.position,force=dock.force,quality=dock.quality,raise_built=false,
    create_build_effect_smoke=false,snap_to_grid=false}
  if not U.scope(r,input) or U.dist(dock.position,input.position)>C.epsilon^2 then
    body.destroy()
    if U.valid(input) then input.destroy() end
    return nil,"no-place"
  end
  input.energy=0
  Drive.clear(body)
  r.stock=game.create_inventory(C.escrow_size)
  -- No user calls, raised events or tasks between successful validation, payment and registration.
  if chassis.count==1 then chassis.clear() else chassis.count=chassis.count-1 end
  r.body, r.input, r.body_unit=body, input, body.unit_number
  r.dock_reg, r.body_reg, r.input_reg=M.register(dock,r,"dock"),M.register(body,r,"body"),M.register(input,r,"input")
  s.active=M.active(s)+1
  s.next_id, s.slots[slot], s.by_id[r.id], s.docks[r.dock_unit], s.bodies[r.body_unit]=r.id,r,r,r.id,r.id
  dock.minable_flag=false
  indicate(r)
  if s.active==1 then M.activity_changed() end
  return r
end

function M.release_record(r)
  if U.valid(r.stock) then
    if not r.stock.is_empty() then return false end
    r.stock.destroy()
  end
  local s=M.state()
  s.slots[r.slot],s.by_id[r.id]=nil,nil
  return true
end

function M.retire(r,reason,deleted,dying)
  if r.phase=="recovery" then
    if deleted then r.surface_deleted=true; r.rev=r.rev+1 end
    return
  end
  local s=M.state()
  s.active=M.active(s)-1
  M.unclaim(r)
  M.unbind(r,1); M.unbind(r,2)
  s.docks[r.dock_unit], s.bodies[r.body_unit]=nil,nil
  s.reg[r.dock_reg], s.reg[r.body_reg], s.reg[r.input_reg]=nil,nil,nil
  -- These are the record's exact entities. A change of force or surface ends service,
  -- not ownership of its helpers or our responsibility for the dock's mining lock.
  if U.valid(r.body) then
    if r.body.surface.index==r.surface then r.last_pos=U.xy(r.body.position) end
    if r.body~=dying then r.body.destroy() end
  end
  if U.valid(r.input) and r.input~=dying then r.input.destroy() end
  if U.valid(r.dock) and r.dock~=dying then
    r.dock.minable_flag=r.old_minable
    if r.indicated then r.dock.custom_status=nil end
  end
  if U.valid(r.tag) then r.tag.destroy() end
  r.dock,r.body,r.input,r.tag,r.travel,r.job=nil,nil,nil,nil,nil,nil
  r.output_tag=nil -- An undelivered specimen isn't a field discovery.
  r.input_pending,r.input_energy,r.pending_abort=nil,nil,nil
  r.surface_deleted=deleted or nil
  r.energy,r.freight,r.enabled=0,0,false
  M.mark(r,"recovery",reason)
  M.release_record(r)
  if s.active==0 then M.activity_changed() end
end

-- A same-unit move keeps the body and escrow; only the stationary consumer is rebuilt.
function M.reanchor(r,tick)
  if r.phase=="recovery" or not U.scope(r,r.dock) then return false end
  local dock, old = r.dock, r.input
  if not r.input_pending then
    if not U.scope(r,old) or U.dist(dock.position,old.position)<=C.epsilon^2 then return false end
    r.input_pending,r.input_energy=true,old.energy
    -- Split repair cells contain absolute coordinates. A move invalidates that search.
    if r.role=="repair" then r.cell,r.split=0,nil end
    M.state().reg[r.input_reg]=nil
    r.input=nil
    old.destroy() -- Cannot charge at the abandoned footprint while placement is retried.
    if r.phase=="returning" then Drive.clear(r.body) end
  end
  local input=dock.surface.create_entity{name=r.role=="power" and C.charge_power or C.charge,
    position=dock.position,force=dock.force,quality=dock.quality,raise_built=false,
    create_build_effect_smoke=false,snap_to_grid=false}
  if not U.scope(r,input) or U.dist(dock.position,input.position)>C.epsilon^2 then
    if U.valid(input) then input.destroy() end
    return false
  end
  -- Restore only the old physical buffer, once, at the same prototype and dock quality.
  input.energy=math.min(r.input_energy or 0,input.electric_buffer_size)
  r.input,r.input_reg=input,M.register(input,r,"input")
  r.input_pending,r.input_energy=nil,nil
  r.charge_since,r.rev,r.config_rev=tick,r.rev+1,r.config_rev+1
  return true
end

function M.validate(r)
  if r.phase=="recovery" then return false end
  if not U.scope(r,r.dock) then M.retire(r,"dock-lost");return false end
  if not U.scope(r,r.body) then M.retire(r,"body-lost");return false end
  if r.input_pending then return false end -- Same chassis/escrow; no work before re-attachment.
  if not U.scope(r,r.input) then M.retire(r,"input-lost");return false end
  if not U.valid(r.stock) then M.retire(r,"no-stock");return false end
  if not r.indicated then indicate(r) end -- existing bodies, on a normal event, never on_load
  for i=1,2 do
    local p=r.ports[i]
    if p and (not U.scope(r,p.entity) or not U.radius(r.role,r.dock.position,p.entity.position)) then M.unbind(r,i) end
  end
  return true
end

function M.get(id,rev,player)
  local r=M.state().by_id[id]
  if not r or r.rev~=rev or r.force~=player.force.index then return end
  return r
end

-- An unassigned table can be stocked before commissioning. Once assigned, its
-- operator's mode defines demand, even if a courier is already en route.
function M.bench_mode(entity)
  local s=M.state()
  local lab=s.by_id[s.assigned[entity.unit_number]]
  if not lab or lab.role~="lab" or not U.scope(lab,entity) then return end
  for i=1,2 do
    local port=lab.ports[i]
    if port and port.entity==entity then return port.mode end
  end
end

function M.claimed(r,entity)
  if not U.scope(r,entity) then return false end
  local port=r.ports[1]
  if port and port.supply then
    return r.role=="courier" and port.entity==entity and port.unit==entity.unit_number and Stock.supply[entity.name]
  end
  local s=M.state()
  return s.assigned[entity.unit_number]==r.id and
    (r.ports[1] and r.ports[1].entity==entity or r.ports[2] and r.ports[2].entity==entity)
end

function M.recover(r,destination)
  if r.phase~="recovery" or not U.valid(destination) or destination.force.index~=r.force then return false,"stale" end
  if not r.surface_deleted and destination.surface.index~=r.surface then return false,"wrong-surface" end
  local inv=Stock.chest(destination)
  if not inv then return false,"need-port" end
  if Stock.move_all(r.stock,inv) then M.release_record(r);return true end
  r.rev=r.rev+1
  return false,"full"
end

function M.built(entity)
  if U.valid(entity) and entity.name==C.terminal then Power.set_terminal(entity,false) end
end

function M.cloned(destination)
  if not U.valid(destination) then return end
  local name=destination.name
  if C.bodies[name] or name==C.charge or name==C.charge_power then
    destination.destroy()
  elseif name==C.terminal then
    Power.set_terminal(destination,true)
  else
    local inv=Stock.chest(destination)
    if inv then
      inv.clear()
      destination.minable_flag=true
      if C.station[name] then destination.custom_status=nil end
    end
  end
end

function M.destroyed(registration)
  local s=M.state()
  local reg=s.reg[registration]
  if not reg then return end
  s.reg[registration]=nil
  local r=s.by_id[reg.id]
  if not r then return end
  if reg.kind=="port" then
    local p=r.ports[reg.slot]
    if p and p.reg==registration then M.unbind(r,reg.slot) end
  elseif r[reg.kind.."_reg"]==registration then M.retire(r,reg.kind.."-lost") end
end

function M.died(e)
  local s=M.state()
  if not (C.station[e.name] or C.bodies[e.name]) then return end
  local which=C.station[e.name] and "dock" or "body"
  local id=(which=="dock" and s.docks or s.bodies)[e.unit_number]
  local r=s.by_id[id]
  if r and r[which]==e then M.retire(r,which.."-lost",false,e) end
end

function M.surface(index,deleted)
  for i=1,C.slots do
    local r=M.state().slots[i]
    if r and not r.surface_deleted and r.surface==index then
      M.retire(r,deleted and "surface-deleted" or "surface-cleared",deleted)
    end
  end
end

return M

-- One scheduled owner per mobile body. A terminal event from the native AI does not authorize work.
local C = require("field.shared")
local U = require("field.runtime.common")
local R = require("field.runtime.registry")
local D = require("field.runtime.drive")
local S = require("field.runtime.stock")
local F = require("field.runtime.field")
local Grove = require("field.runtime.grove")
local P = require("field.runtime.power")
local Repair = require("field.runtime.repair")
local Feedback = require("field.runtime.feedback")
local M = {}

local function mark_done(r,why,amount)
  r.outcome,r.amount=why,amount
end

local function settle(r,tick)
  if not U.scope(r,r.dock) or U.box_dist(r.body.position,r.dock)>1.2^2 then return false end
  D.clear(r.body)
  local output=r.output_tag
  local all,delivered=S.move_all(r.stock,S.chest(r.dock),3)
  if output and (delivered or not r.stock[3].valid_for_read) then
    r.output_tag=nil
    if delivered and delivered.name==C.sample and delivered.count==1 then
      F.tag(r,output,tick)
      r.last_sample=output
      mark_done(r,"sample-delivered",1)
      Feedback.service(r,"sample-delivered",tick)
    else
      mark_done(r,"transfer-blocked")
    end
  end
  r.travel,r.job=nil,nil
  R.mark(r,"home",all and (r.outcome or "idle") or "home-full")
  r.wake=tick+(all and 16 or 120)
  return all
end

local function stranded(r,tick,why)
  D.clear(r.body)
  R.unclaim(r)
  r.travel,r.job,r.enabled=nil,nil,false
  r.wake=tick+300
  R.mark(r,"stranded",why)
end

local function home(r,tick,why,amount)
  R.unclaim(r)
  r.job=nil
  mark_done(r,why,amount)
  if U.box_dist(r.body.position,r.dock)<=0.58^2 then settle(r,tick);return end
  if r.energy>C.epsilon and D.start(r,{entity=r.dock},tick,tick+C.travel_ticks) then
    R.mark(r,"returning",why)
  else
    stranded(r,tick,r.energy<=C.epsilon and "empty-traction" or "no-return")
  end
end

local function batch_size(stack,j)
  local recipe=F.recipes[j.mode]
  if recipe and stack and stack.valid_for_read and stack.name==recipe.product and stack.quality.name==j.q then return stack.count end
end

local function lab_put_back(r)
  local j=r.job
  if not j or r.role~="lab" or not R.claimed(r,j.target) or U.box_dist(r.body.position,j.target)>1.2^2 then return end
  local _,delivered=S.move_all(r.stock,S.chest(j.target),3)
  if j.committed then return batch_size(delivered,j) end
end

local function return_batch(r,tick)
  local count=batch_size(r.stock[3],r.job)
  home(r,tick,count and "product-aboard" or "transfer-blocked",count)
end

local function depart(r,j,tick,spec)
  j.deadline=tick+C.travel_ticks
  if not D.start(r,spec,tick,j.deadline) then return false end
  if j.claim then R.state().claims[j.claim]=r.id end
  r.job_seq=r.job_seq+1
  j.seq=r.job_seq
  r.job=j
  R.mark(r,"outbound","to-work")
  return true
end

local function abort(r,tick,why)
  local delivered=lab_put_back(r)
  if delivered then
    local result=r.job.mode=="nursery" and "seedlings-delivered" or "batch-delivered"
    Feedback.service(r,result,tick)
    home(r,tick,result,delivered)
  elseif r.job and r.job.committed then
    return_batch(r,tick)
  else
    -- Recall does not undo work already paid for on site.
    local j=r.job
    home(r,tick,why,j and (j.healed or j.planted))
  end
end

local function repair(r,tick,seek)
  local dock_inv=S.chest(r.dock)
  local j,why=Repair.pick(r,R.state().claims,dock_inv,seek)
  if not j then return why end
  if not depart(r,j,tick,{entity=j.target}) then return "no-path" end
  if not S.take(dock_inv[j.pack],r.stock[1],1) then home(r,tick,"transfer-blocked") end
end

local function delivery_slot(dst,target,stack)
  if not stack.valid_for_read then return nil,"transfer-blocked" end
  local demand,why,partner
  if target.name==C.role.lab.port then
    local mode=R.bench_mode(target)
    if mode then
      if mode=="nursery" and not Grove.unlocked(target.force,true) then return nil,"nursery-locked" end
      demand,why,partner=F.demand(mode,stack)
      if not demand then return nil,why end
    end
  end
  return S.delivery_slot(dst,target.name,stack,demand,partner)
end

local function courier(r,tick)
  local port=r.ports[1]
  if not port then return "no-port" end
  if not r.item then return "choose-item" end
  local dst=S.chest(port.entity)
  if not S.free(dst) then return "full" end
  local dock_inv=S.chest(r.dock)
  local rejected,refusal,fallback
  local i=S.index(dock_inv,function(s)
    if not s.valid_for_read or s.name~=r.item or (r.filter_quality and s.quality.name~=r.filter_quality) then return false end
    if not S.shippable(s) then rejected="unsupported-stack"; return false end
    if not port.supply then return true end
    -- With an open grade filter a stocked or unusable first stack must not
    -- hide a requested grade later in the eight-slot dock.
    local slot,why,unpaired=delivery_slot(dst,port.entity,s)
    if not slot then
      if not refusal or refusal=="nursery-grade" then refusal=why end
      return false
    end
    -- Any-grade orders complete a bench batch before stocking a new grade.
    if unpaired and not r.filter_quality then fallback=fallback or s; return false end
    return true
  end)
  local selected=i and dock_inv[i] or fallback
  if not selected then return refusal or rejected or "no-cargo" end
  if not depart(r,{target=port.entity},tick,{entity=port.entity}) then return "no-path" end
  if not S.swap(selected,r.stock[1]) then home(r,tick,"transfer-blocked") end
end

local function scout(r,tick)
  if not r.point or not r.order then return "choose-point" end
  if not U.radius(r.role,r.dock.position,r.point) or not U.point(r.dock.surface,r.dock.force,r.point) then return "uncharted" end
  local planting=r.order=="plant"
  if planting and not Grove.unlocked(r.dock.force,false) then M.pause(r); return "nursery-locked" end
  local dock_inv=S.chest(r.dock)
  local index=S.index(dock_inv,S.plain,planting and C.seedling or C.kit)
  if not index then return planting and "no-seedling" or "no-kit" end
  local src=dock_inv[index]
  local amount=planting and math.min(src.count,4) or 1
  if not depart(r,{point=U.xy(r.point),planting=planting},tick,{point=r.point}) then return "no-path" end
  r.order,r.enabled=nil,false
  if not S.take(src,r.stock[1],amount) then home(r,tick,"transfer-blocked") end
end

local function lab(r,tick)
  if not (r.ports[1] or r.ports[2]) then return "no-port" end
  local found_recipe,blocked=false,nil
  for turn=1,2 do
    local i=turn==1 and r.next_port or 3-r.next_port
    local p=r.ports[i]
    if p and p.mode=="nursery" and not Grove.unlocked(r.dock.force,true) then
      blocked="nursery-locked"
    elseif p then
      local batch,why=F.batch(S.chest(p.entity),p.mode)
      blocked=blocked or why
      if batch then
        found_recipe=true
        if depart(r,{target=p.entity,mode=p.mode},tick,{entity=p.entity}) then
          r.next_port=3-i
          return
        end
      end
    end
  end
  return found_recipe and "no-path" or blocked or "no-reagents"
end

local function power(r,tick)
  local port=r.ports[1]
  if not port then return r.freight>=C.reserve/C.efficiency and "on-call" or "charging-freight" end
  local e=port.entity
  local ok,why=P.networks(r,e)
  if not ok then return why end
  if e.energy>250000 then return "terminal-ready" end
  if r.freight<C.freight-C.epsilon then return "charging-freight" end
  local j={target=e,source_net=r.input.electric_network_id,dest_net=e.electric_network_id}
  if not depart(r,j,tick,{entity=e}) then return "no-path" end
end

local function at_home(r,tick,elapsed,seek)
  local charged=P.charge(r,elapsed)
  if tick<r.wake then return end
  if not r.stock.is_empty() then settle(r,tick);return end
  if not r.enabled then
    R.mark(r,"home",r.energy<C.dispatch_energy and (charged and "charging" or "unpowered") or (r.outcome or "paused"))
    return
  end
  if r.energy<C.dispatch_energy then
    R.mark(r,"home",charged and "charging" or "unpowered")
    return
  end
  local tech=r.dock.force.technologies[C.role[r.role].tech]
  if not (tech and tech.researched) then M.pause(r); R.mark(r,"home","research"); return end
  local reason
  if r.role=="repair" then reason=repair(r,tick,seek)
  elseif r.role=="courier" then reason=courier(r,tick)
  elseif r.role=="scout" then reason=scout(r,tick)
  elseif r.role=="lab" then reason=lab(r,tick)
  else reason=power(r,tick) end
  if reason then
    if reason=="charging-freight" and not charged and elapsed>0 then reason="unpowered" end
    R.mark(r,"home",reason)
    r.wake=tick+((reason=="scanning" or reason=="charging-freight") and 16 or 120)
  end
end

local function working(r,tick,kind,duration)
  local j=r.job
  j.work_until,j.finish_at=tick+C.work_ticks,tick+duration
  R.mark(r,"working",kind)
end

local function awaiting(r,j)
  local state=R.state()
  local other=state.by_id[j.rescue]
  if other and other.phase=="stranded" and other.body==j.target and other.body_unit==j.claim and
     state.claims[j.claim]==r.id and U.scope(r,j.target) and U.scope(r,other.dock) and
     not other.input_pending and U.scope(r,other.input) and U.valid(other.stock) and
     U.dist(r.dock.position,j.target.position)<=C.role.power.max^2 then return other end
end

local function arrive(r,tick)
  local j=r.job
  if j.rescue then
    local other=awaiting(r,j)
    if not other or U.box_dist(r.body.position,j.target)>1.2^2 then abort(r,tick,"target-lost");return end
    local amount=P.jump(r,other)
    if amount<=C.epsilon then abort(r,tick,"target-lost");return end
    other.last_tick=tick
    home(other,tick,"boosted",amount)
    Feedback.service(r,"boosted",tick)
    home(r,tick,"boosted",amount)
  elseif r.role=="scout" then
    if j.planting then
      if not Grove.outdoors(r.dock) then abort(r,tick,"outdoors");return end
      j.site,j.planted=1,0
      working(r,tick,"planting",60)
    elseif j.target then
      if not F.tree_is_eligible(r,j.target,R.state()) or U.box_dist(r.body.position,j.target)>2^2 then abort(r,tick,"target-lost");return end
      local wet=Grove.wet(r.surface)
      working(r,tick,wet and "wet-sample" or "sampling",wet and 120 or 240)
    else R.mark(r,"seeking","find-tree") end
  elseif r.role=="repair" then
    j.steps,j.step_tick=0,tick
    working(r,tick,"repairing",0)
  else
    if not R.claimed(r,j.target) or U.box_dist(r.body.position,j.target)>1.2^2 then abort(r,tick,"target-lost");return end
    if r.role=="courier" then
      working(r,tick,"unloading",360)
    elseif r.role=="power" then
      if r.input.electric_network_id~=j.source_net or j.target.electric_network_id~=j.dest_net then
        abort(r,tick,"net-changed");return
      end
      local amount,why=P.deliver(r,j.target)
      if amount>C.epsilon then Feedback.service(r,"charge-delivered",tick) end
      home(r,tick,amount>0 and "charge-delivered" or why,amount)
    else
      if j.mode=="nursery" and not Grove.unlocked(r.dock.force,true) then abort(r,tick,"nursery-locked");return end
      local inv=S.chest(j.target)
      local batch,why=F.batch(inv,j.mode)
      if not batch then abort(r,tick,why or "no-reagents");return end
      if not F.take_batch(inv,r.stock,batch) then abort(r,tick,"transfer-blocked");return end
      j.q=batch.q
      local recipe=F.recipes[j.mode]
      working(r,tick,recipe.reason,recipe.duration)
    end
  end
end

local function seek_tree(r,tick,seek)
  local j=r.job
  if tick>=j.deadline then abort(r,tick,"no-path");return end
  local tree,why=F.tree(r,R.state(),seek)
  if why=="seek" then return end
  if not tree then abort(r,tick,why);return end
  j.target=tree
  if not D.start(r,{entity=tree},tick,j.deadline) then abort(r,tick,"no-path");return end
  R.mark(r,"outbound","to-tree")
end

local function do_work(r,tick)
  local j=r.job
  if j.work_until<tick then
    if j.committed then return_batch(r,tick) else abort(r,tick,"work-limit") end
    return
  end
  if r.role=="repair" then
    local why=Repair.step(r,tick)
    if why then
      if why=="repaired" then Feedback.service(r,why,tick) end
      home(r,tick,why,j.healed)
    end
  elseif r.role=="scout" and j.planting then
    local why=Grove.step(r,j,tick)
    if why then
      if j.planted>0 then Feedback.service(r,"planted",tick) end
      home(r,tick,why,j.planted)
    end
  elseif r.role=="scout" then
    if not F.tree_is_eligible(r,j.target,R.state()) or U.box_dist(r.body.position,j.target)>2^2 then abort(r,tick,"target-lost");return end
    if tick<j.finish_at then return end
    local kit=r.stock[1]
    if not S.plain(kit,C.kit) or kit.count~=1 or not S.convert(r.stock,{1},3,C.sample,1,kit.quality.name) then
      abort(r,tick,"transfer-blocked");return
    end
    r.output_tag=U.xy(j.target.position)
    home(r,tick,"sample-aboard")
  else
    if not R.claimed(r,j.target) or U.box_dist(r.body.position,j.target)>1.2^2 then abort(r,tick,"target-lost");return end
    if r.role=="courier" then
      local to,why=delivery_slot(S.chest(j.target),j.target,r.stock[1])
      if to and S.swap(r.stock[1],to) then
        Feedback.service(r,"cargo-delivered",tick)
        home(r,tick,"cargo-delivered",to.count)
      elseif (why~="full" and why~="supply-full") or tick>=j.finish_at then
        home(r,tick,why or "transfer-blocked")
      else R.mark(r,"working",why=="supply-full" and why or "wait-full") end
    else
      if not j.committed then
        if tick<j.finish_at then return end
        if j.mode=="nursery" and not Grove.unlocked(r.dock.force,true) then abort(r,tick,"nursery-locked");return end
        if not F.convert(r.stock,j) then
          abort(r,tick,"transfer-blocked");return
        end
        j.committed=true
        j.finish_at=math.min(j.work_until,tick+120)
      end
      local quantity=batch_size(r.stock[3],j)
      if not quantity then home(r,tick,"transfer-blocked");return end
      local to=S.free(S.chest(j.target))
      if to and S.swap(r.stock[3],to) then
        local result=j.mode=="nursery" and "seedlings-delivered" or "batch-delivered"
        Feedback.service(r,result,tick)
        home(r,tick,result,quantity)
      elseif tick>=j.finish_at then return_batch(r,tick) else R.mark(r,"working","wait-full") end
    end
  end
end

local function refresh_return(r,tick)
  if U.box_dist(r.body.position,r.dock)<=0.58^2 then settle(r,tick);return end
  local deadline=r.travel and r.travel.deadline or tick
  if not D.start(r,{entity=r.dock},tick,deadline) then stranded(r,tick,"no-return") end
end

local function reconcile_dock(r,tick)
  local moved=R.reanchor(r,tick)
  if not moved or not R.validate(r) then return end
  if r.pending_abort then
    local why=r.pending_abort
    r.pending_abort=nil
    abort(r,tick,why)
  elseif r.phase=="returning" then
    refresh_return(r,tick)
  elseif r.phase=="home" and U.box_dist(r.body.position,r.dock)>1.2^2 then
    home(r,tick,r.outcome or "idle",r.amount)
  end
end

function M.on_dock_moved(dock,tick)
  if not R.state() then return end
  local r=R.find(dock)
  if r and r.dock==dock then reconcile_dock(r,tick) end
end

local function step(r,tick,seek)
  reconcile_dock(r,tick)
  if not R.validate(r) then return end
  local elapsed = math.max(0,math.min(C.buckets,tick-r.last_tick))
  r.last_tick=tick
  if r.phase=="home" then
    if U.box_dist(r.body.position,r.dock)>1.2^2 then stranded(r,tick,"not-docked");return end
    local charge_elapsed=r.charge_since and math.min(elapsed,math.max(0,tick-r.charge_since)) or elapsed
    r.charge_since=nil
    at_home(r,tick,charge_elapsed,seek)
    return
  end
  if r.phase=="stranded" then return end
  local travelling=r.phase=="outbound" or r.phase=="returning"
  r.energy=math.max(0,r.energy-elapsed*(travelling and C.travel_rate or C.work_rate))
  if r.energy<=C.epsilon then stranded(r,tick,"empty-traction");return end
  if r.phase=="returning" then
    local outcome=D.step(r,tick)
    if outcome=="arrived" then
      if not settle(r,tick) and r.phase=="returning" then refresh_return(r,tick) end
    elseif outcome~="travel" then stranded(r,tick,"no-return") end
    return
  end
  local j=r.job
  if not j or j.seq~=r.job_seq then stranded(r,tick,"stale");return end
  -- A configuration change can revoke an unlock without a research-reversed notification.
  local tech=r.dock.force.technologies[C.role[r.role].tech]
  if not (tech and tech.researched) then M.pause(r);abort(r,tick,"research");return end
  if r.energy<=C.reserve then abort(r,tick,"reserve");return end
  if j.rescue then
    if not awaiting(r,j) then abort(r,tick,"target-lost");return end
  elseif j.target and not (r.role=="scout" and F.tree_is_eligible(r,j.target,R.state()) or
      r.role=="repair" and U.scope(r,j.target) or R.claimed(r,j.target)) then abort(r,tick,"target-lost");return end
  if r.phase=="outbound" then
    local outcome=D.step(r,tick)
    if outcome=="arrived" then arrive(r,tick) elseif outcome~="travel" then abort(r,tick,outcome) end
  elseif r.phase=="seeking" then seek_tree(r,tick,seek)
  elseif r.phase=="working" then do_work(r,tick) end
end

function M.tick(tick)
  local state=R.state()
  if R.active(state)==0 then return end
  local size=C.slots/C.buckets
  local base=(tick%C.buckets)*size+1
  local first=math.floor(tick/C.buckets)%size
  local take_search
  for i=0,size-1 do
    local r=state.slots[base+(first+i)%size]
    if r and r.phase~="recovery" then
      if not take_search then
        local searches=0
        take_search=function()
          if searches>=2 then return false end
          searches=searches+1
          return true
        end
      end
      step(r,tick,take_search)
    end
  end
end

function M.configure(r,o)
  if not R.validate(r) or r.phase~="home" or r.job or not r.stock.is_empty() then return false,"busy" end
  if r.role=="repair" then
    if o.range~=8 and o.range~=16 then return false,"bad-choice" end
    r.range,r.cell,r.split=o.range,0,nil
  elseif r.role=="courier" then
    if not (type(o.item)=="string" and prototypes.item[o.item] and o.item~=C.chassis) or
      (o.quality and not prototypes.quality[o.quality]) then return false,"choose-item" end
    local port=r.ports[1]
    if port and port.supply and not S.accepts(port.entity.name,o.item) then return false,"wrong-supply" end
    r.item,r.filter_quality=o.item,o.quality
  elseif r.role=="scout" then
    local x,y=o.x,o.y
    if not (type(x)=="number" and type(y)=="number" and math.abs(x)<1000000 and math.abs(y)<1000000) then return false,"bad-point" end
    local p={x=x,y=y}
    if not U.radius(r.role,r.dock.position,p) then return false,"range-point" end
    if not U.point(r.dock.surface,r.dock.force,p) then return false,"uncharted" end
    r.point=p
  elseif r.role=="lab" then
    if not r.ports[o.slot] or not F.recipes[o.mode] then return false,"bad-choice" end
    if o.mode=="nursery" and not Grove.unlocked(r.dock.force,true) then return false,"nursery-locked" end
    r.ports[o.slot].mode=o.mode
  else return false,"bad-choice" end
  r.rev,r.config_rev,r.wake=r.rev+1,r.config_rev+1,0
  return true
end

function M.start(r,planting)
  if not R.validate(r) or r.phase~="home" or r.enabled or not r.stock.is_empty() then return false,"busy" end
  if planting and r.role~="scout" then return false,"bad-choice" end
  local tech=r.dock.force.technologies[C.role[r.role].tech]
  if not tech or not tech.researched then return false,"research" end
  if r.role=="scout" then
    if not r.point then return false,"choose-point" end
    if planting and not Grove.unlocked(r.dock.force,false) then return false,"nursery-locked" end
    if planting and not Grove.outdoors(r.dock) then return false,"outdoors" end
    r.order=planting and "plant" or true
  end
  r.enabled,r.rev,r.wake=true,r.rev+1,0
  return true
end

function M.pause(r)
  r.enabled,r.order,r.rev=false,nil,r.rev+1
  -- A waiting order may be asleep for two seconds. Withdraw its request from
  -- the dock and body as soon as NAN-E stops considering it. Physical faults stay.
  if r.phase=="home" and r.reason~="home-full" and r.reason~="unpowered" and r.reason~="charging" then
    R.mark(r,"home","paused")
  end
  return true
end

-- The only search for a rescuer is the operator's explicit call. A dispatch
-- claims this exact body, not its position. Recall, loss or capture cancels it.
function M.rescue(target,tick)
  if target.phase~="stranded" or not R.validate(target) then return false,"stale" end
  local state=R.state()
  if state.claims[target.body_unit] then return false,"rescue-incoming" end
  local tech=target.dock.force.technologies[C.role.power.tech]
  if not (tech and tech.researched) then return false,"rescue-tech" end
  local cost=P.jump_cost(target)
  if cost<=C.epsilon then return false,"enough-traction" end
  if target.role=="power" and target.freight>=cost then
    local amount=P.jump(target,target)
    home(target,tick,"boosted",amount)
    return true
  end
  local best,distance
  for i=1,C.slots do
    local r=state.slots[i]
    if r and r.role=="power" and r.force==target.force and r.surface==target.surface and
       r.phase=="home" and r.enabled and not r.job and r.energy>=C.dispatch_energy and r.freight>=cost and
       U.scope(r,r.body) and U.scope(r,r.dock) and U.scope(r,r.input) and U.valid(r.stock) and r.stock.is_empty() and
       U.dist(r.dock.position,r.input.position)<=C.epsilon^2 and U.box_dist(r.body.position,r.dock)<=1.2^2 then
      local d=U.dist(r.dock.position,target.body.position)
      if d<=C.role.power.max^2 and (not best or d<distance or d==distance and r.id<best.id) then best,distance=r,d end
    end
  end
  if not best then return false,"no-rescuer" end
  local j={target=target.body,claim=target.body_unit,rescue=target.id}
  if not depart(best,j,tick,{entity=target.body}) then return false,"no-path" end
  best.last_tick=tick
  R.mark(best,"outbound","rescuing")
  Feedback.indicate(target,true)
  target.rev=target.rev+1
  return true
end

function M.recall(r,tick)
  if not R.validate(r) then return false,"stale" end
  if r.phase=="stranded" and R.state().claims[r.body_unit] then return false,"rescue-incoming" end
  if r.phase=="stranded" and tick<r.wake then return false,"wait-recall" end
  if r.phase=="stranded" and r.energy<=C.epsilon then return false,"empty-traction" end
  M.pause(r)
  if r.phase=="returning" then return true end
  abort(r,tick,"recalled")
  return true
end

-- Stop permission now, even between physical inputs. Only the return needs to wait for reattachment.
local function stop_for_event(r,tick,why,all_phases)
  local ready=R.validate(r)
  if not ready and (r.phase=="recovery" or not r.input_pending) then return end
  M.pause(r)
  if all_phases or (r.phase~="returning" and r.phase~="stranded") then
    if ready then abort(r,tick,why)
    elseif all_phases or not r.pending_abort then r.pending_abort=why end
  end
end

function M.merge(source,destination,tick)
  local s=R.state()
  for i=1,C.slots do
    local r=s.slots[i]
    if r and r.force==source then
      r.force=destination.index
      r.rev=r.rev+1
      if r.phase~="recovery" then stop_for_event(r,tick,"force-merged",true) end
    end
  end
end

function M.force_reset(force,tick)
  for i=1,C.slots do
    local r=R.state().slots[i]
    if r and r.force==force.index and r.phase~="recovery" then
      local tech=force.technologies[C.role[r.role].tech]
      if not tech or not tech.researched then stop_for_event(r,tick,"research",false) end
    end
  end
end

function M.audit(tick)
  local s=R.state()
  F.tree_list(s)
  for i=1,C.slots do
    local r=s.slots[i]
    if r and r.role=="courier" and (r.item and not prototypes.item[r.item] or
        r.filter_quality and not prototypes.quality[r.filter_quality]) then
      -- Removing a grade must not silently turn an exact route into an any-grade one.
      r.item,r.filter_quality=nil,nil
      r.config_rev=r.config_rev+1
      if r.phase~="recovery" then stop_for_event(r,tick,"choose-item",false) end
    end
    if r and R.validate(r) then
      r.last_tick=tick
      if r.role=="power" and r.ports[1] then P.set_terminal(r.ports[1].entity,false) end
    end
  end
end

return M

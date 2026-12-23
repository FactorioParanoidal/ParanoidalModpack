-- One scheduled owner per mobile body. A terminal event from the native AI does not authorize work.
local C = require("field.shared")
local U = require("field.runtime.common")
local R = require("field.runtime.registry")
local D = require("field.runtime.drive")
local S = require("field.runtime.stock")
local F = require("field.runtime.field")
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
  if stack and stack.valid_for_read and stack.name==C.fiber and stack.quality.name==j.q then return stack.count end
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
    Feedback.service(r,"batch-delivered",tick)
    home(r,tick,"batch-delivered",delivered)
  elseif r.job and r.job.committed then
    return_batch(r,tick)
  else home(r,tick,why) end
end

local function repair(r,tick,seek,dock_inv)
  local j,why=Repair.pick(r,R.state().claims,dock_inv,seek)
  if not j then return why end
  if not depart(r,j,tick,{entity=j.target}) then return "no-path" end
  if not S.take(dock_inv[j.pack],r.stock[1],1) then home(r,tick,"transfer-blocked") end
end

local function courier(r,tick,dock_inv)
  local port=r.ports[1]
  if not port then return "no-port" end
  if not r.item then return "choose-item" end
  local dst=S.chest(port.entity)
  if not S.free(dst) then return "full" end
  local rejected=false
  local i=S.index(dock_inv,function(s)
    if not s.valid_for_read or s.name~=r.item or (r.filter_quality and s.quality.name~=r.filter_quality) then return false end
    if S.shippable(s) then return true end
    rejected=true
    return false
  end)
  if not i then return rejected and "unsupported-stack" or "no-cargo" end
  if not depart(r,{target=port.entity},tick,{entity=port.entity}) then return "no-path" end
  if not S.swap(dock_inv[i],r.stock[1]) then home(r,tick,"transfer-blocked") end
end

local function scout(r,tick,dock_inv)
  if not r.point or not r.order then return "choose-point" end
  if not U.radius(r.role,r.dock.position,r.point) or not U.point(r.dock.surface,r.dock.force,r.point) then return "uncharted" end
  local kit=S.index(dock_inv,S.plain,C.kit)
  if not kit then return "no-kit" end
  if not depart(r,{point=U.xy(r.point)},tick,{point=r.point}) then return "no-path" end
  r.order,r.enabled=nil,false
  if not S.take(dock_inv[kit],r.stock[1],1) then home(r,tick,"transfer-blocked") end
end

local function lab(r,tick)
  if not (r.ports[1] or r.ports[2]) then return "no-port" end
  local found_recipe=false
  for turn=1,2 do
    local i=turn==1 and r.next_port or 3-r.next_port
    local p=r.ports[i]
    if p then
      local chest=S.chest(p.entity)
      if F.batch(chest,p.mode) then
        found_recipe=true
        if depart(r,{target=p.entity,mode=p.mode},tick,{entity=p.entity}) then
          r.next_port=3-i
          return
        end
      end
    end
  end
  return found_recipe and "no-path" or "no-reagents"
end

local function power(r,tick)
  local port=r.ports[1]
  if not port then return "no-port" end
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
  local inv=S.chest(r.dock)
  if r.role=="repair" then reason=repair(r,tick,seek,inv)
  elseif r.role=="courier" then reason=courier(r,tick,inv)
  elseif r.role=="scout" then reason=scout(r,tick,inv)
  elseif r.role=="lab" then reason=lab(r,tick)
  else reason=power(r,tick) end
  if reason then
    R.mark(r,"home",reason)
    r.wake=tick+((reason=="scanning" or reason=="charging-freight") and 16 or 120)
  end
end

local function working(r,tick,kind,duration)
  local j=r.job
  j.work_until,j.finish_at=tick+C.work_ticks,tick+duration
  R.mark(r,"working",kind)
end

local function arrive(r,tick)
  local j=r.job
  if r.role=="scout" then
    if j.target then
      if not F.tree_is_eligible(r,j.target,R.state()) or U.box_dist(r.body.position,j.target)>2^2 then abort(r,tick,"target-lost");return end
      working(r,tick,"sampling",240)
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
      local inv=S.chest(j.target)
      local batch=F.batch(inv,j.mode)
      if not batch then abort(r,tick,"no-reagents");return end
      if not F.take_batch(inv,r.stock,batch) then abort(r,tick,"transfer-blocked");return end
      j.q=batch.q
      working(r,tick,j.mode=="specimen" and "assay-sample" or "assay-wood",j.mode=="specimen" and 480 or 720)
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
      local to=S.free(S.chest(j.target))
      if to and S.swap(r.stock[1],to) then
        Feedback.service(r,"cargo-delivered",tick)
        home(r,tick,"cargo-delivered",to.count)
      elseif tick>=j.finish_at then home(r,tick,"full") else R.mark(r,"working","wait-full") end
    else
      if not j.committed then
        if tick<j.finish_at then return end
        local specimen=j.mode=="specimen"
        local a,b=r.stock[1],r.stock[2]
        if not S.plain(a,"wood") or a.count~=(specimen and 1 or 3) or (specimen and (not S.plain(b,C.sample) or b.count~=1)) or
          not S.convert(r.stock,specimen and {1,2} or {1},3,C.fiber,4,j.q) then
          abort(r,tick,"transfer-blocked");return
        end
        j.committed=true
        j.finish_at=math.min(j.work_until,tick+120)
      end
      local quantity=batch_size(r.stock[3],j)
      if not quantity then home(r,tick,"transfer-blocked");return end
      local to=S.free(S.chest(j.target))
      if to and S.swap(r.stock[3],to) then
        Feedback.service(r,"batch-delivered",tick)
        home(r,tick,"batch-delivered",quantity)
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
  if j.target and not (r.role=="scout" and F.tree_is_eligible(r,j.target,R.state()) or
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
    r.item,r.filter_quality=o.item,o.quality
  elseif r.role=="scout" then
    local x,y=o.x,o.y
    if not (type(x)=="number" and type(y)=="number" and math.abs(x)<1000000 and math.abs(y)<1000000) then return false,"bad-point" end
    local p={x=x,y=y}
    if not U.radius(r.role,r.dock.position,p) then return false,"range-point" end
    if not U.point(r.dock.surface,r.dock.force,p) then return false,"uncharted" end
    r.point=p
  elseif r.role=="lab" then
    if not r.ports[o.slot] or (o.mode~="wood" and o.mode~="specimen") then return false,"bad-choice" end
    r.ports[o.slot].mode=o.mode
  else return false,"bad-choice" end
  r.rev,r.config_rev,r.wake=r.rev+1,r.config_rev+1,0
  return true
end

function M.start(r)
  if not R.validate(r) or r.phase~="home" or not r.stock.is_empty() then return false,"busy" end
  local tech=r.dock.force.technologies[C.role[r.role].tech]
  if not tech or not tech.researched then return false,"research" end
  if r.role=="scout" then
    if not r.point then return false,"choose-point" end
    r.order=true
  end
  r.enabled,r.rev,r.wake=true,r.rev+1,0
  return true
end

function M.pause(r)
  r.enabled,r.order,r.rev=false,nil,r.rev+1
  return true
end

function M.recall(r,tick)
  if not R.validate(r) then return false,"stale" end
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

-- Quantities in the ground, not machine output. No total across contours.
local M={}
function M.calculate(history)
  local n=#history
  if n==0 then return "insufficient" end
  local remaining=history[n].amount
  if remaining==0 then return "exhausted" end
  if n>1 and remaining==history[n-1].amount then return "stopped" end
  if n<4 then return "insufficient" end
  local speeds={}
  for i=n-2,n do
    local a,b=history[i-1],history[i]
    local dt=(b.finish+b.start-a.finish-a.start)/7200
    if dt<=0 or a.amount<b.amount or a.revision~=b.revision then return "reset" end
    speeds[#speeds+1]=(a.amount-b.amount)/dt
  end
  table.sort(speeds)
  if speeds[1]<=0 or speeds[3]>3*speeds[1] then return "unstable" end
  return "running",remaining/speeds[2],speeds[2],remaining/speeds[3],remaining/speeds[1]
end
function M.break_series(w,reason)
  w.history={}; w.revision=w.revision+1; w.reset=reason
  w.minutes,w.rate,w.fast,w.slow=nil,nil,nil,nil
  w.state=reason; w.stale=true
  for _,alert in pairs(w.alerts) do alert.above=0 end
end
function M.record(w,snapshot)
  w.latest=snapshot
  if not snapshot.complete then
    M.break_series(w,snapshot.problem or "partial")
    return
  end
  local previous=w.history[#w.history]
  if previous and snapshot.amount>previous.amount then M.break_series(w,"growth") end
  snapshot.revision=w.revision
  if #w.history==4 then table.remove(w.history,1) end
  w.history[#w.history+1]={start=snapshot.start,finish=snapshot.finish,amount=snapshot.amount,revision=w.revision}
  w.stale=false
  w.state,w.minutes,w.rate,w.fast,w.slow=M.calculate(w.history)
  if #w.history>=4 then w.reset=nil end
end
-- Latch is per recipient and contour. An explicit snooze gets one reminder on
-- the next eligible observation, not an independent timer or extra reading.
function M.transition(alert,w,tick)
  if w.stale or not w.latest or not w.latest.complete then return end
  local value
  if alert.mode=="units" then value=w.latest.amount else value=w.minutes end
  if w.state=="exhausted" then value=0 end
  if not value then alert.above=0; return end
  if value>1.2*alert.limit then
    alert.above=(alert.above or 0)+1
    if alert.above>=2 then alert.latched=nil; alert.snooze=nil; alert.empty=nil end
  else alert.above=0 end
  if value> alert.limit then return end
  local empty=w.state=="exhausted"
  if alert.latched and not (empty and not alert.empty) and not (alert.snooze and tick>=alert.snooze) then return end
  alert.latched=true; alert.empty=empty; alert.snooze=nil
  return empty and "alert-empty" or alert.mode=="units" and "alert-units" or "alert-time",value
end
return M

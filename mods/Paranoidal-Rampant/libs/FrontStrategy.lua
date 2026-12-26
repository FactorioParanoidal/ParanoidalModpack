-- One objective per surface, several paid operations. The board owns the
-- lifetime (orders, diplomacy, base generation); the objective stores only
-- an address and evidence, never a squad, a live target or a second queue.
local strategy = {}
local life = require('ColonyLife')
local roles = require('FrontRoles')
local C = require('Constants')
local count, min = life.count, math.min
local HORIZON, IDLE, SECTOR = 43200, 10800, 144

local function inside(p,r)
    return p.force==r.force and (p.x-r.x)^2+(p.y-r.y)^2<=SECTOR^2
end

local function close(b,p,tick,reason)
    count(b,reason)
    b.plan=nil
    -- Keep one short exclusion, not a blacklist of all previous targets.
    -- An actual reduction in cover can reopen a costly front early.
    b.lastPlan={id=p.id,reason=reason,force=p.force,x=p.x,y=p.y,seat=p.seat,at=tick,cover=p.cover,
        rounds=p.rounds,wins=p.wins,setbacks=p.setbacks,
        rest=tick+(reason=='lapsed' and 0 or reason=='disengaged' and 14400 or 7200)}
end

local function resting(b,r,tick)
    local last=b.lastPlan
    return last and last.seat==r.seat and tick<last.rest and inside(last,r) and not (last.reason=='disengaged'
        and not r.air and r.seen>last.at and r.cover<last.cover)
end

-- Also used by the read-only report. A command must not advance the clock
-- or retire a plan before the ordinary sweep gets its turn.
local function state(map,p,tick)
    local hostile=map.universe.activePlayerForceSet
    if tick>=p.expires or (not p.active and tick-p.progress>=IDLE)
        or not hostile or not hostile[p.force] or not life.resolve(map,p.base,p.seat) then return 'lapsed' end
    if not p.active and tick>=(p.settle or 0) then
        if p.wins>=2 then return 'completed' end
        if p.setbacks>=2 or p.rounds>=4 then return 'disengaged' end
        if p.phase=='await' then return 'recon' end
    end
    return p.phase
end

local function answers(p,r)
    return p.seat==r.seat and r.seen>p.question and inside(p,r) and roles.priority(r.kind)>=3
        and (not p.resisted or r.cover<p.resisted or (r.number~=p.stoppedAt and r.cover<=1))
end

local function reopen(b,p,tick)
    p.phase,p.progress,p.resisted,p.review='prepare',tick,nil,nil
    count(b,'reopened')
end

-- A new sighting can arrive while the old assault is still pinned, or
-- before its costly result reaches us. Reconcile after settlement, using
-- only surviving receipts. Retry a reversible barrier only at an ordinary
-- opportunity, not on every sweep. Never refresh an observation's time.
local function reconcile(map,b,p,tick,intel)
    local d=life.resolve(map,p.base,p.seat)
    if not d or d.recovery>tick then return end
    p.review=nil
    for _,r in ipairs(b.reports) do
        if not r.air and r.fromTile and r.tile and not r.dangerSide and r.expires-tick>=1800
            and answers(p,r) and not resting(b,r,tick) and intel.current(map,r,tick) then
            if not intel.blocked(map,b,d,r,tick) then
                reopen(b,p,tick)
                return
            end
            p.review='blocked'
        end
    end
end

-- No timer of its own. Run on a delivery, an admission or the existing
-- operations sweep. Silence asks a question; it never scores a defeat.
function strategy.update(map,b,tick,intel,admission)
    local p=b.plan
    if not p then return end
    local phase=state(map,p,tick)
    if phase=='lapsed' or phase=='completed' or phase=='disengaged' then
        close(b,p,tick,phase)
        return
    end
    p.phase=phase
    if intel and p.review and (admission or p.review~='blocked')
        and not p.active and phase=='recon' and tick>=p.settle then
        reconcile(map,b,p,tick,intel)
    end
    return p
end

function strategy.snapshot(map,b,tick,data)
    local p=b.plan or b.lastPlan
    if not p then return end
    data.planId,data.planPhase=p.id,p.reason or state(map,p,tick)
    data.planRounds,data.planGains,data.planSetbacks=p.rounds,p.wins,p.setbacks
end

local function start(b,d,r,tick)
    count(b,'plans')
    local p={id=b.stats.plans,base=d.base,seat=d.id,x=r.x,y=r.y,force=r.force,
        number=r.number,rank=roles.priority(r.kind),cover=r.cover,seen=r.seen,
        fromX=r.fromX,fromY=r.fromY,phase='prepare',progress=tick,expires=tick+HORIZON,
        rounds=0,wins=0,setbacks=0}
    b.plan=p
    return p
end

-- Only ground reports delivered to their own living seat can nominate a
-- strategic objective. A fresh, more important report can replace an idea,
-- not pre-empt a committed force. Repeated looks do not prolong the plan.
function strategy.observe(map,b,d,r,tick,blocked)
    if r.air or r.dangerSide or not r.fromTile or r.fromRevision~=r.fromTile.passRevision or not r.tile
        or r.expires-tick<1800 or d.recovery>tick then return end
    local p=strategy.update(map,b,tick)
    if resting(b,r,tick) then return end
    local rank=roles.priority(r.kind)
    if p and p.seat==d.id and inside(p,r) then
        if p.number==r.number and r.seen>p.seen then
            p.seen,p.cover,p.fromX,p.fromY=r.seen,r.cover,r.fromX,r.fromY
        end
        if not p.active and (p.phase=='recon' or p.phase=='await') and answers(p,r) then
            -- Delivery before the last witnesses return is not permission
            -- to reopen early. Apply the same veto as a deferred report.
            if tick<(p.settle or 0) then p.review=true
            elseif blocked then p.review='blocked'
            else reopen(b,p,tick) end
        end
    end
    if blocked or rank<3 then return end
    local distance=(r.x-d.site.x-16)^2+(r.y-d.site.y-16)^2
    if distance<80^2 or distance>640^2 then return end
    if not p or (not p.active and not p.round and rank>p.rank and r.seen>=p.seen) then start(b,d,r,tick) end
end

-- Change the axis of effort only when the primary attack has stalled AND
-- a different squad has since found a worthwhile continuation at the
-- successful partner. Merely sending the other army isn't evidence.
local function pivot(p,d,r,tick)
    local o=p and p.opening
    return o and not p.active and p.phase=='recon' and tick>=p.settle and tick<o.expires
        and o.seat==d.id and r.seat==d.id and not r.air and r.fromTile and r.tile
        and r.source and r.source~=o.group and r.seen>o.at
        and r.number~=o.hit and inside(o,r) and r.cover<=1 and roles.priority(r.kind)>=3
end

-- Baseline viability, access, terrain and tactical lesson vetoes always
-- precede this preference. Never promote a blind target through a bad route.
function strategy.score(b,d,r,tick)
    if resting(b,r,tick) then return end
    local p=b.plan
    if pivot(p,d,r,tick) then return 12 end
    if not p or p.seat~=d.id or not inside(p,r) then return 0 end
    if p.active or p.phase=='recon' or p.phase=='await' or tick<(p.settle or 0) then return end
    if r.air or r.seat~=d.id then return 0 end
    if p.phase=='exploit' then
        if roles.priority(r.kind)>=3 and r.cover<=1 and r.number~=p.lastHit then return 10 end
    elseif p.cover>=2 and r.turret and r.cover<=2 and (p.x-r.x)^2+(p.y-r.y)^2<=96^2 then
        -- A gun on the near side of a defended installation is a first
        -- objective in its own right. Never infer a gap from its removal.
        local x,y=d.site.x+16,d.site.y+16
        if (x-r.x)^2+(y-r.y)^2+32^2 < (x-p.x)^2+(y-p.y)^2 then return 12 end
    end
    if r.number==p.number then return 6 end
    return roles.priority(r.kind)>=3 and 3 or 0
end

function strategy.begin(b,d,op,tick)
    local p,r=b.plan,op.main.report
    if pivot(p,d,r,tick) then
        close(b,p,tick,'pivots')
        p=nil
    end
    if not p and not r.air and r.fromTile and r.tile and r.seat==d.id and roles.priority(r.kind)>=3 then
        -- An old but still usable receipt can guide a local raid. It cannot
        -- by itself restart a campaign whose clock has run out.
        local last=b.lastPlan
        if last and last.reason=='lapsed' and last.seat==d.id and inside(last,r) and r.seen<=last.at then return end
        p=start(b,d,r,tick)
    end
    if not p or p.seat~=d.id or r.seat~=d.id or r.air or not inside(p,r)
        or (not r.turret and roles.priority(r.kind)<3) then return end
    p.active,p.round,p.phase,p.saveUntil=op.id,op.id,'attack',nil
    p.result,p.fought,p.settle,p.resisted=nil,nil,nil,nil
    p.opening,p.contested,p.review=nil,nil,nil
end

function strategy.issued(b,op,a,tick,w)
    local p=b.plan
    if not p then return end
    if op.link and not op.link.broken and op.link.round==p.round and p.round~=op.id then
        w.supports=p.round
    end
    if p.active~=op.id or a.role=='diversion' or p.fought then return end
    p.fought,p.progress,p.question=tick,tick,tick
    p.rounds=p.rounds+1
    count(b,'rounds')
end

function strategy.release(b,op,tick)
    local p=b.plan
    if not p or p.active~=op.id then return end
    p.active=nil
    if not p.result then
        p.phase,p.question,p.review='await',p.fought or op.started or tick,true
        local r=op.main.report
        local reinforced=r.revision and r.revision.reinforced
        if not p.fought and type(reinforced)=='number' then p.resisted,p.stoppedAt=reinforced,r.number end
        p.settle=tick+900 -- allow the last witness to finish reporting
    end
end

-- One account for the whole operation, not a vote per casualty or arm.
-- A surviving witness may correct a loss to a costly gain. No surviving
-- witness, late report from an earlier round, or mere disappearance: no win.
function strategy.result(b,w,m,tick)
    local p=b.plan
    if not p or p.force~=m.force or w.role=='diversion' or not w.issued or w.issued~=m.strike
        or tick>=p.expires or not w.site then return end
    local hit=m.destroyed and (m.defence or roles.priority(m.kind)>=3)
    if m.hit and not hit then return end
    local costly=m.corrects or (m.cost or m.lost or 0)*3>=w.size
    if w.supports and w.supports==p.round then
        -- A beaten wing vetoes the pivot even if the other arm reported
        -- success first. Losing the messenger instead is not a defeat.
        if not hit or costly then
            p.contested,p.opening=true,nil
        elseif w.role=='main' and not p.contested then
            local o=p.opening
            if m.updates and o and o.group==m.group then
                o.at,o.hit=m.hitTick,m.destroyed -- same opportunity, no extra time
            else
                p.opening={seat=w.seat,group=m.group,at=m.hitTick,expires=tick+7200,hit=m.destroyed,
                    x=w.site.x,y=w.site.y,force=m.force}
            end
        end
        return
    end
    if not p.fought or p.round~=w.operation then return end
    local old=p.result
    if m.updates and hit and m.destroyed==w.site.number and (old=='gain' or old=='costly') then
        p.lastHit=m.destroyed -- refine the address, never increment the round twice
    end
    if old=='costly' then return end
    if old=='gain' then
        if hit and not costly then return end
        -- Losses delivered by the other arm can turn a gain into an
        -- expensive one, but cannot create a second battle or two defeats.
        p.wins,p.setbacks,p.result=p.wins-1,p.setbacks+1,'costly'
        count(b,'advances',-1)
    elseif hit then
        if p.lastHit==m.destroyed then return end
        p.lastHit=m.destroyed
        if old=='loss' or costly then p.result='costly'
        else p.result='gain' end
    elseif not old and not m.corrects then p.result='loss'
    else return end
    if p.result=='gain' then
        p.wins=p.wins+1
        p.phase='exploit'
        if p.wins<2 and p.rounds<4 then p.saveUntil=tick+5400 end
        count(b,'advances')
    else
        if not old then p.setbacks=p.setbacks+1 end
        p.phase,p.resisted,p.stoppedAt='recon',not hit and m.cover or nil,w.site.number
        p.saveUntil,p.review=nil,true
    end
    p.progress,p.question,p.settle=tick,m.hitTick or m.tick,tick+900
end

-- A question can steer a normal paid patrol back to its own last actual
-- vantage point, never to a replacement building or to another seat's map.
function strategy.inquiry(map,b,d,tick)
    local p=b and b.plan
    if not p or not d or p.seat~=d.id or p.phase~='recon' or p.active or d.recovery>tick
        or tick>=p.expires or tick-p.progress>=IDLE or tick<(p.scoutedUntil or 0) or tick<p.settle
        or p.setbacks>=2 or p.rounds>=4 or map.universe.colonySurface==map.surface.index then return end
    local c=life.at(map,p.fromX,p.fromY)
    if c and c.terrainPass and c.terrainPass~=C.CHUNK_IMPASSABLE then return p,c end
end

function strategy.patrol(map,b,d,tick,plan)
    local p,c=strategy.inquiry(map,b,d,tick)
    if not p then return end
    p.scoutedUntil=tick+7200
    count(b,'patrols')
    return {kind='approach',x=p.fromX,y=p.fromY,reach=24,untilTick=min(plan.expires,p.expires),
        approachSite=c,approachRevision=c.passRevision,epoch=b.diplomacy,board=b.id,recon=p.id}
end

return strategy

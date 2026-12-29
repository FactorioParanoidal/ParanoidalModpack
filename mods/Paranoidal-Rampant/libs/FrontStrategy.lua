-- One objective per surface, several paid operations. The board owns the
-- lifetime (orders, diplomacy, base generation); the objective stores only
-- an address and evidence, never a squad, a live target or a second queue.
local strategy = {}
local life = require('ColonyLife')
local roles = require('FrontRoles')
local C = require('Constants')
local count, min, max, floor, sqrt = life.count, math.min, math.max, math.floor, math.sqrt
local HORIZON, IDLE, SECTOR, NETWORK = 43200, 10800, 144, 256

local function inside(p,r)
    return p.force==r.force and (p.x-r.x)^2+(p.y-r.y)^2<=SECTOR^2
end

-- The district of a campaign: its leading seat and the seats around it.
function strategy.kin(p,d)
    return p.seat==d.id or (p.homeX~=nil and (d.site.x-p.homeX)^2+(d.site.y-p.homeY)^2<=NETWORK^2)
end

local function lead(p,d)
    p.base,p.seat,p.homeX,p.homeY=d.base,d.id,d.site.x,d.site.y
end

-- A witnessed gun position under three or more guns is worth a campaign of
-- its own, but only until a scout brings home anything more valuable.
local function bastion(r) return r.turret and not r.air and r.cover>=3 end
local function worth(r) return bastion(r) or roles.priority(r.kind)>=3 end

-- Any gun of the same wall serves the siege; scouts rarely name one twice.
-- The operation itself still needs a second arm or a living leader there.
function strategy.siege(b,r)
    local p=b.plan
    return p and p.rank<3 and p.seat==r.seat and inside(p,r) and bastion(r) or false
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
    -- The site rests for the whole district, not only for the beaten seat.
    return last and tick<last.rest and inside(last,r) and not (last.reason=='disengaged'
        and not r.air and r.seen>last.at and roles.guard(r.cover)<roles.guard(last.cover))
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

local function answers(p,r,relay)
    return (relay or p.seat==r.seat) and r.seen>(p.question or 0) and inside(p,r) and worth(r)
        and (not p.resisted or roles.guard(r.cover)<roles.guard(p.resisted) or (r.number~=p.stoppedAt and r.cover<=1))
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

-- The death of the leading seat does not end the war of the district. The
-- heir knows the place and the price paid, but the reports died with the
-- old seat: it has to scout again unless it saw the site itself.
local function inherit(map,b,p,tick)
    local hostile=map.universe.activePlayerForceSet
    if tick>=p.expires or (not p.active and tick-p.progress>=IDLE) or not hostile or not hostile[p.force]
        or life.resolve(map,p.base,p.seat) then return end
    local d=life.heir(map,p,tick)
    if not d then return end
    local since=p.fought or p.seen or tick
    lead(p,d)
    p.active,p.round,p.fought,p.result,p.opening,p.contested,p.saveUntil,p.scoutedUntil=nil
    p.phase,p.progress,p.question,p.settle,p.review='recon',tick,since,tick,true
    count(b,'handovers')
    return true
end

-- No timer of its own. Run on a delivery, an admission or the existing
-- operations sweep. Silence asks a question; it never scores a defeat.
function strategy.update(map,b,tick,intel,admission)
    local p=b.plan
    if not p then return intel and admission and strategy.elect(map,b,tick,intel) or nil end
    local phase=state(map,p,tick)
    if phase=='lapsed' and inherit(map,b,p,tick) then phase=state(map,p,tick) end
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
        rounds=0,wins=0,setbacks=0,homeX=d.site.x,homeY=d.site.y}
    b.plan=p
    return p
end

-- The main front is a comparison, not the first building a scout met. Only
-- what the hive has: delivered reports, its own battles nearby, the player
-- scent it already follows, a heart behind the seat or a leader at the site.
local function merit(map,b,d,r,tick)
    local fought=0
    for _,n in ipairs(b.lessons) do
        if not n.air and n.force==r.force and tick<n.untilTick and (n.x-r.x)^2+(n.y-r.y)^2<=96^2
            and strategy.access(map,d,n) then -- set by FrontIntel: only lessons this seat has received
            fought=fought+n.value
        end
    end
    local distance=sqrt((r.x-d.site.x-16)^2+(r.y-d.site.y-16)^2)
    return 2*roles.priority(r.kind)-roles.guard(r.cover)-floor(distance/192)+max(-3,min(3,fought))
        + (d.core and 2 or 0) + (roles.leader(map,b,r) and 2 or 0) + (r.rebuilt and 1 or 0)
        - ((r.tile[C.PLAYER_PHEROMONE] or 0)>0 and 2 or 0)
end

local function suitable(map,d,r)
    if not worth(r) then return false end
    -- A wall beyond the waves of today would only hold the single plan slot.
    if roles.priority(r.kind)<3 and r.cover*4>(map.attackWaveUpperBound or math.huge) then return false end
    local distance=(r.x-d.site.x-16)^2+(r.y-d.site.y-16)^2
    return distance>=80^2 and distance<=640^2
end

-- A finished or broken campaign moves its effort at once to the best front
-- among reports already delivered. No new knowledge: the same age, rest,
-- terrain and repulse vetoes apply. At most 16 reports every 600 ticks.
function strategy.elect(map,b,tick,intel)
    if b.plan or tick<(b.electAfter or 0) then return end
    b.electAfter=tick+600
    local last=b.lastPlan
    local best,seat,top
    for _,r in ipairs(b.reports) do
        if not r.air and not r.dangerSide and r.fromTile and r.tile and r.expires-tick>=3600 and not resting(b,r,tick)
            and not (last and last.reason=='lapsed' and inside(last,r) and r.seen<=last.at)
            and intel.current(map,r,tick) then
            local d=life.resolve(map,r.base,r.seat)
            if d and d.recovery<=tick and suitable(map,d,r) and not intel.blocked(map,b,d,r,tick) then
                -- Any real target goes before any wall.
                local v=merit(map,b,d,r,tick)+(roles.priority(r.kind)>=3 and 100 or 0)
                if not top or v>top or (v==top and r.number<best.number) then best,seat,top=r,d,v end
            end
        end
    end
    if not best then return end
    local p=start(b,seat,best,tick)
    p.merit=merit(map,b,seat,best,tick)
    count(b,'elected')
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
    -- A neighbour that brought the answer takes the lead: the assault will
    -- rely on its report and its own approach.
    if p and p.seat~=d.id and not p.active and p.phase=='recon' and tick>=(p.settle or 0) and not blocked
        and strategy.kin(p,d) and answers(p,r,true) and suitable(map,d,r) then
        lead(p,d)
        count(b,'handovers')
    end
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
    if blocked or not suitable(map,d,r) then return end
    if p and (p.active or p.round or r.seen<p.seen) then return end
    local value=merit(map,b,d,r,tick)
    if p then
        -- Do not swing between fronts of nearly the same worth.
        local real,known=rank>=3,p.rank>=3
        if known and not real then return end
        if known==real and value<(p.merit or 2*p.rank-roles.guard(p.cover))+2 then return end
    end
    start(b,d,r,tick).merit=value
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
    -- The plan belongs to the seat that saw the target; any seat with access
    -- to its report (checked by the caller) can carry it out.
    if not p or p.seat~=r.seat or not inside(p,r) then return 0 end
    if p.active or p.phase=='recon' or p.phase=='await' or tick<(p.settle or 0) then return end
    if r.air then return 0 end
    if p.phase=='exploit' then
        if roles.priority(r.kind)>=3 and r.cover<=1 and r.number~=p.lastHit then return 10 end
    elseif p.cover>=2 and r.turret and r.cover<=2 and (p.x-r.x)^2+(p.y-r.y)^2<=96^2 then
        -- A gun on the near side of a defended installation is a first
        -- objective in its own right. Never infer a gap from its removal.
        local x,y=d.site.x+16,d.site.y+16
        if (x-r.x)^2+(y-r.y)^2+32^2 < (x-p.x)^2+(y-p.y)^2 then return 12 end
    end
    if r.number==p.number or strategy.siege(b,r) then return 6 end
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
    if not p or p.seat~=r.seat or r.air or not inside(p,r)
        or (not r.turret and roles.priority(r.kind)<3) then return end
    p.active,p.round,p.phase,p.saveUntil=op.id,op.id,'attack',nil
    p.result,p.fought,p.settle,p.resisted=nil,nil,nil,nil
    p.opening,p.contested,p.review=nil,nil,nil
    if strategy.siege(b,r) then count(b,'sieges') end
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

-- An assault wiped out to the last unit is a defeat even without a
-- messenger. The other arm can still turn it into a costly gain.
function strategy.lost(b,w,tick)
    local p=b.plan
    if not p or not w.issued or not w.site or w.role=='diversion' or tick>=p.expires then return end
    if w.supports then
        -- a wing beaten to the last unit vetoes the pivot, as a reported defeat does
        if w.supports==p.round then p.contested,p.opening=true,nil end
        return
    end
    if not p.fought or p.round~=w.operation or (p.result and p.result~='gain') then return end
    -- The order of the two events does not matter: a gain already reported
    -- becomes the same costly one as when the arm is lost first.
    local gained=p.result=='gain'
    if gained then
        p.wins=p.wins-1
        count(b,'advances',-1)
    end
    p.result,p.setbacks=gained and 'costly' or 'loss',p.setbacks+1
    p.phase,p.resisted,p.stoppedAt='recon',not gained and w.site.cover or nil,w.site.number
    p.saveUntil,p.review=nil,true
    p.progress,p.question,p.settle=tick,tick,tick+900
    count(b,'silent')
end

-- A question can steer a normal paid patrol back to its own last actual
-- vantage point, never to a replacement building or to another seat's map.
function strategy.inquiry(map,b,d,tick)
    local p=b and b.plan
    if not p or not d or not strategy.kin(p,d) or p.phase~='recon' or p.active or d.recovery>tick
        or tick>=p.expires or tick-p.progress>=IDLE or tick<(p.scoutedUntil or 0) or tick<p.settle
        or p.setbacks>=2 or p.rounds>=4 or life.engaged(map) then return end
    if p.seat~=d.id and (d.site.x+16-p.fromX)^2+(d.site.y+16-p.fromY)^2>640^2 then return end
    local c=life.at(map,p.fromX,p.fromY)
    if c and c.terrainPass and c.terrainPass~=C.CHUNK_IMPASSABLE then return p,c end
end

-- Ordinary squads near the front lean towards what the campaign needs now:
-- arms while it gathers, eyes while it is blind, distractions while it
-- fights. A preference among usual tactics, never an order or a discount.
local posture={
    prepare={assault=0.15,flank=0.1}, exploit={assault=0.15,flank=0.1},
    recon={probe=0.15}, attack={raider=0.1,sabotage=0.1,feint=0.1}
}
function strategy.posture(b,x,y)
    local p=b and b.plan
    if p and (x-p.x)^2+(y-p.y)^2<=640^2 then return posture[p.phase] end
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

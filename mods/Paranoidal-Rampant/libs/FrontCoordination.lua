-- Distant seats coordinate intent and timing, not target lists. Each arm
-- has to pay for, observe, reach and revalidate its own local objective.
local team = {}
local life = require('ColonyLife')
local roles = require('FrontRoles')
local intel = require('FrontIntel')
local strategy = require('FrontStrategy')
local pace = require('FrontPace')
local count, near = life.count, intel.near
local min, max, floor, sqrt = math.min, math.max, math.floor, math.sqrt

local function delay(a,b)
    return 90+floor(sqrt((a.x-b.x)^2+(a.y-b.y)^2)/16)
end

-- Neither cheap isolated buildings nor a message about a distant shore
-- justify committing two fronts. A local diversion already owns its clock.
local function independent(map,op,d,r)
    local a=op.main
    local other=a.report
    if not a.seat or op.release or op.link or op.air or (op.second and op.second.role=='diversion')
        or r.force~=other.force or r.air or other.air
        or not r.fromTile or not other.fromTile or not r.tile or not other.tile
        or roles.priority(r.kind)<3 or roles.priority(other.kind)<3
        or near(r,other,384) or r.cover>2 or other.cover>2 then return end
    local home=life.resolve(map,a.base,a.seat)
    if home and not near(home.site,d.site,320) then return home end
end

-- At most one other operation. No references back to an operation or to
-- its groups. This small shared clock dies with the assignments.
function team.join(map,b,d,op,tick)
    local other=b.operations[1]
    local home=other and independent(map,other,d,op.main.report)
    if not home or home.recovery>tick then return end
    local lag=delay(d.site,home.site)
    local untilTick=min(other.muster,op.muster,other.ends-1200,op.ends-1200)
    if untilTick-tick<lag+600 then return end
    local link={delay=lag,deadline=untilTick,round=b.plan and b.plan.active}
    local x,y=op.main.report.cover,other.main.report.cover
    if (x==2)~=(y==2) then
        -- Only expose the independently worthwhile, softer target first.
        -- No mobile response is not evidence that the bastion is undefended.
        local probe=x<y and op or other
        if probe.second and probe.second.role=='reserve' then return end
        link.probe=probe.id
    end
    other.link,op.link=link,link
    count(b,'linked')
end

-- An urgent home call frees a remote, independently weak counterstroke.
-- It does not disclose where the player is or certify an unsafe approach.
function team.counter(map,b,op,tick)
    local alarm=b.distress
    local a,r=op.main,op.main.report
    if not alarm or tick>=alarm.expires or alarm.answered or alarm.force~=r.force
        or not a.seat or a.seat==alarm.seat or r.cover>1 or r.air or roles.priority(r.kind)<3
        or (op.link and (op.link.arrival or op.link.started)) then return end
    local d=life.resolve(map,a.base,a.seat)
    local hurt=life.resolve(map,alarm.base,alarm.seat)
    if d and hurt and hurt.alarmUntil==alarm.expires and d.recovery<=tick
        and not near(hurt.site,d.site,320) and not near(hurt.site,r,320)
        and tick>=alarm.at+delay(hurt.site,d.site) then return alarm end
end

-- Missing a rendezvous leaves independent attacks free to proceed. It can
-- never substitute for the mobile contact promised to the guarded front.
function team.conditional(op)
    local link=op.link
    return link and link.probe and link.probe~=op.id and not op.release
end

local function missed(b,op,tick)
    if not op.link.broken then
        op.link.broken=true
        count(b,'missed')
    end
    if team.conditional(op) then return false end
    return tick
end

-- Called after local quorum. Return the earliest local departure, nil to
-- wait, false to break off. The first ready arm starts one patience clock.
function team.depart(map,b,op,tick,travel,ready)
    local link=op.link
    if link.broken then return missed(b,op,tick) end
    if link.arrival then return link.arrival-travel end
    local partner=b.operations[b.operations[1]==op and 2 or 1]
    if not partner or partner.link~=link then partner=nil end
    if link.started and team.conditional(op) then
        if tick>=link.deadline or (link.fresh and tick>=link.fresh) or (not partner and not link.response) then
            return false
        end
        if link.response and tick>=link.response then
            count(b,'openings')
            return tick
        end
        return
    end
    link.wait=link.wait or min(link.deadline,tick+900)
    if not partner or tick>=link.wait or tick+link.delay>=link.deadline then return missed(b,op,tick) end
    -- Only the actual pressure arm can start the response window.
    if team.conditional(op) then return end
    local eta,staffed=ready(map,partner,tick,op)
    if not eta then return end
    if not staffed then return missed(b,op,tick) end
    if not link.probe then
        link.arrival=tick+link.delay+max(eta,travel)
        count(b,'timed')
        return link.arrival-travel
    end
    if tick+travel+link.delay+240>=link.deadline then return missed(b,op,tick) end
    link.started=tick
    link.deadline=min(link.deadline,tick+travel+link.delay+1800)
    count(b,'pressure')
    return tick
end

-- The main seat's own chunk is usually cooling down. Consider only the
-- visiting source, the seat and four adjacent nest centres in this pool.
-- A bid is not a reservation: the assembled squad can still decline it.
local function nearby(map,chunk,pool,d,tick,held,accept)
    local function try(c)
        if c and pool[c] and tick>=(c.nextSquadTick or 0) and not held(map,c,tick) then
            local from=life.source(map,c)
            if from and from.recovery<=tick and tick>=(from.alarmUntil or 0) and accept(c,from) then return c end
        end
    end
    local p=d.site
    return try(chunk) or (p~=chunk and try(p))
        or try(life.at(map,p.x-32,p.y)) or try(life.at(map,p.x+32,p.y))
        or try(life.at(map,p.x,p.y-32)) or try(life.at(map,p.x,p.y+32))
end

-- A paid squad called to this operation is still gathering. The place is
-- taken only by its admission (op.second); a squad lost or refused on the way
-- opens the invitation again. true: an answer recorded by an older save.
function team.answering(map,op)
    local n=op.asked
    if type(n)~='number' then return n end
    local sq=map.universe.groupNumberToSquad[n]
    if sq and sq.map==map and sq.invitation and sq.invitation.op==op.id then return true end
    op.asked=nil
end

local function unstaffed(map,b,op,chunk,pool,tick,held,valid)
    local a=op.main
    local r=a.report
    if r.cover<3 or team.answering(map,op) or (op.asks or 0)>=4 or op.closed or op.second or op.release or op.link
        or tick+600>=min(op.ends,op.muster) or roles.leader(map,b,r) or not valid(map,op,tick) then return end
    local d=a.seat and life.resolve(map,a.base,a.seat)
    if not d then return end
    return nearby(map,chunk,pool,d,tick,held,function(c,from)
        if from.stock<1 or life.saving(b,from,tick,1) or near(c,r,112) or not near(c,r,592) then return end
        local eta=tick+floor(sqrt((c.x+16-r.x)^2+(c.y+16-r.y)^2)*5)
        return eta<op.muster and eta+120<op.ends and intel.access(map,from,r)
            and not intel.blocked(map,b,from,r,tick) and intel.foothold(map,b,from,r,tick)
    end)
end

-- One normal admission, not a second roll. Bid only within the active
-- iterator's own population. Never move a builder, a follow-up, a ticket
-- or emergency forces. At most 16 reports, at most once per 120 ticks on
-- a surface, and always leave the next admission to the ordinary rotation.
-- Third result: the squad size this target asks for. Fourth: the operation
-- that waits for a second arm.
function team.origin(map,chunk,pool,tick,held,valid,patrolSlot,wingOnly)
    local b=life.board(map)
    if not b or not (b.plan or b.operations[1] or b.reports[1]) or tick<(b.bidAfter or 0)
        or life.engaged(map) or map.fieldBreach then return end
    if b.yieldNext then b.yieldNext=nil; return end
    b.bidAfter=tick+120
    local localSeat=life.source(map,chunk)
    if localSeat and localSeat.alarmUntil and localSeat.alarmUntil>tick then return end
    -- Finish staffing a guarded attack before bidding for a different
    -- front. One invitation only; never retry a failed recruitment here.
    for _,current in ipairs(b.operations) do
        local c=unstaffed(map,b,current,chunk,pool,tick,held,valid)
        if c then
            -- An invitation is not an arrival. Until a paid squad answers,
            -- repeat it instead of leaving the first arm alone at the wall.
            current.asks=(current.asks or 0)+1
            b.bidAfter,b.yieldNext=tick+300,true
            count(b,'wingBids')
            return c,false,2*current.main.report.cover,current
        end
    end
    if wingOnly then return end
    local op=b.operations[1]
    if #b.operations>=2 or (op and (op.release or op.link or op.muster<=tick+600 or not valid(map,op,tick)))
        or (pace.enabled() and pace.due(map,b,tick)>tick) then return end
    local p=strategy.update(map,b,tick,intel,true)
    if not p or (not op and (p.active or p.phase=='await')) then return end
    local best,score,need
    for _,r in ipairs(b.reports) do
        if not r.air and not r.pinned and r.force==p.force and r.expires-tick>=3600
            and ((r.cover<=2 and roles.priority(r.kind)>=3) or (not op and strategy.siege(b,r)))
            and r.fromTile and r.fromTile.passRevision==r.fromRevision
            and (op or r.seat==p.seat or (p.opening and r.seat==p.opening.seat)) then
            -- The nest being visited comes first: with the network it can
            -- often act on the report while the informed seat still rests.
            local d=intel.current(map,r,tick) and life.resolve(map,r.base,r.seat)
            local c=d and nearby(map,chunk,pool,d,tick,held,function(seat,from)
                return from.stock>=3 and tick>=(from.ready or 0) and not near(seat,r,112) and near(seat,r,592)
                    and intel.access(map,from,r) and (not op or independent(map,op,from,r))
                    and not intel.blocked(map,b,from,r,tick)
            end)
            if c then
                local priority=strategy.score(b,life.source(map,c),r,tick)
                if priority and (op or priority>0) then
                    local v=priority+roles.priority(r.kind)-2*r.cover
                    if not score or v>score then
                        best,score,need=c,v,not op and strategy.siege(b,r) and max(12,4*r.cover) or nil
                    end
                end
            end
        end
    end
    if best then
        b.bidAfter,b.yieldNext=tick+900,true
        return best,false,need
    end
    -- A stalled campaign can ask for fresh evidence instead of letting
    -- the last report expire. The request never refreshes the report.
    if not op and p.phase=='recon' and patrolSlot then
        local d=life.resolve(map,p.base,p.seat)
        if d then
            -- Any rested seat of the district may send the scouts.
            local c=nearby(map,chunk,pool,d,tick,held,function(candidate,from)
                return tick>=(from.patrolAfter or 0) and strategy.inquiry(map,b,from,tick)
                    and patrolSlot(map,candidate,tick)
            end)
            if c then
                b.bidAfter,b.yieldNext=tick+900,true
                count(b,'patrolBids')
                return c,true
            end
        end
    end
end

return team

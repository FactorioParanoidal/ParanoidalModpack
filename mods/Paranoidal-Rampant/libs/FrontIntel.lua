-- Only a physical member can author a sighting. The surface target index
-- and construction events can invalidate orders, not supply intelligence.
local intel = {}
local life = require('ColonyLife')
local pace = require('FrontPace')
local strategy = require('FrontStrategy')
local roles = require('FrontRoles')
local field = require('FieldTactics')
local gates = require('AIPredicates')
local task = require('SquadTask')
local min, max, abs = math.min, math.max, math.abs
local LIFE, EXPERIENCE = 14400, 21600
local TURRETS = {'turret','ammo-turret','electric-turret','fluid-turret'}
local LOOK = {'radar','roboport','assembling-machine','mining-drill','generator','solar-panel','accumulator'}
local guns = {}
for _,kind in ipairs(TURRETS) do guns[kind]=true; LOOK[#LOOK+1]=kind end

local function near(a,b,r) return (a.x-b.x)^2+(a.y-b.y)^2 <= r*r end
intel.near = near

local function permitted(map,e)
    return field.validObjective(map,e) and e.unit_number and
        (not map.universe.safeBuildings or (field.isProtected and not field.isProtected(e)))
end

-- Only technical vetoes. A moved or replaced building cannot reveal a new
-- target, and a silent change to its surroundings is not a new cover report.
function intel.current(map,r,tick)
    if not r or r.superseded or (r.revision and r.revision.closed) or tick >= r.expires then return false end
    if r.fromTile and (r.fromTile.passRevision~=r.fromRevision or life.at(map,r.fromX,r.fromY)~=r.fromTile) then return false end
    local e = r.entity
    return (not r.tile or life.at(map,r.x,r.y)==r.tile) and permitted(map,e)
        and e.unit_number == r.number and e.force.name == r.force
        and e.position.x == r.x and e.position.y == r.y and e.type == r.kind
end

function intel.access(map,d,r)
    if r.seat == d.id then return true end
    if r.to == d.id then return life.link(map,d,life.resolve(map,r.base,r.seat)) end
    return false
end

-- A split into a flight starts a fresh watch. An air unit that stayed
-- with a walking group can never testify to passage by land.
function intel.assign(map,sq,chunk,tick,air)
    if not life.enabled(map) or sq.external or sq.vengence or sq.settlers or sq.undergoundAttack then return end
    local d = life.source(map,chunk)
    if not d then return end
    local b = life.board(map,true)
    sq.watch = {board=b.id, base=d.base, seat=d.id, air=air, next=tick+60, scans=0,
        untilTick=tick+18000, size=sq.startSize or 1}
end

function intel.owner(map,sq,tick)
    local w = sq.watch
    if not w or w.air ~= (sq.flight == true) or tick >= w.untilTick or sq.merged
        or not task.owns(map,sq,sq.group) or sq.group.force.name ~= 'enemy'
        or sq.group.is_script_driven == false or not field.modeCurrent(map,sq)
        or (sq.orderEpoch or 0) ~= (map.orderEpoch or 0) then return end
    local b = life.board(map)
    if b and b.id == w.board then
        local d = life.resolve(map,w.base,w.seat)
        if d and (not w.air or gates.flyerEvolutionAllows(map.surface)) then return b,d end
    end
end

function intel.origin(map,sq)
    if not sq.watch then return end
    local _,d=intel.owner(map,sq,game.tick)
    if d then return d.site end
end

local function witness(sq,air,site,patrol)
    local members = sq.group.members
    local first,second
    for i=1,min(#members,12) do
        local e=members[i]
        if roles.member(sq,e,air) and (not site or near(e.position,site,80)) then
            if not patrol then return e end
            if not first then first=e
            elseif not second then second=e
            else return first,second,e end
        end
    end
    return first,second
end

-- Keep the direction coarse: a memory of the eastern approach from this
-- seat isn't a veto on the opposite bank, or on a different formation.
local function direction(d,r)
    local x,y=d.site.x+16-r.x,d.site.y+16-r.y
    if abs(x)>abs(y) then return x<0 and 1 or 2 end
    return y<0 and 3 or 4
end
local function band(size) return size < 12 and 1 or size < 32 and 2 or 3 end
local function comparable(n,r,air,size,tick,profile,side)
    return n.untilTick>tick and n.force==r.force and n.air==air and n.profile==profile
        and n.band==band(size) and n.cover==r.cover and n.side==side and near(n,r,64)
end

-- One neighbouring seat, no copying a neighbour's record or refreshing its
-- timestamp on receipt. Both sides must still own the passable boundary.
local function share(map,b,d,r)
    local n=life.neighbour(map,d)
    if n then r.to=n.id; life.count(b,'shared') end
end

-- An operation owns its original report independently of the current list.
-- Update the list on EVERY newer delivery; test the at most four original
-- assignments for contradiction even after multiple unchanged deliveries.
local function differs(old,r)
    return r.cover~=old.cover or r.x~=old.x or r.y~=old.y or r.force~=old.force or r.tile~=old.tile
end

local function contradict(old,r)
    if old.seat==r.seat and old.number==r.number and r.seen>old.seen and differs(old,r) then
        old.superseded=true
        if old.revision then old.revision.closed=true end
    end
end

local function put(map,b,d,r,tick)
    local list,slot,oldest=b.reports
    for i,old in ipairs(list) do
        if old.seat==r.seat and old.number==r.number then
            -- Delivery order is not observation order. An old returning
            -- courier may not reopen a site contradicted by a newer flight.
            if old.seen >= r.seen and (old.air==r.air or differs(old,r)) then return end
            if old.air==r.air then slot=i end
        end
        if not old.pinned and (not oldest or old.expires<list[oldest].expires) then oldest=i end
    end
    slot=slot or (#list<16 and #list+1 or oldest)
    if not slot then life.count(b,'overflow'); return end
    -- Keep air and ground provenance separate, but a change of cover seen
    -- by either revokes both. Validate the entire delivery before mutation.
    for i,old in ipairs(list) do
        if old.seat==r.seat and old.number==r.number then
            contradict(old,r)
            if i==slot and old.air==r.air and not old.superseded and not (old.revision and old.revision.closed) then
                old.revision=old.revision or {}
                r.revision=old.revision
            end
        end
    end
    for _,op in ipairs(b.operations) do
        contradict(op.main.report,r)
        if op.second then contradict(op.second.report,r) end
    end
    -- Outstanding plans (at most six) can also predate this mechanism
    -- or outlive eviction of the matching report from the local register.
    local pending=map.ai and map.ai.followUps
    if pending then
        for _,plan in ipairs(pending) do
            if plan.board==b.id then
                if plan.receipt then contradict(plan.receipt,r) end
                if plan.couriers then
                    for _,a in ipairs(plan.couriers) do
                        if a.receipt then contradict(a.receipt,r) end
                    end
                end
            end
        end
    end
    r.delivered,r.witness=tick,nil
    share(map,b,d,r)
    list[slot]=r
    strategy.observe(map,b,d,r,tick)
    life.count(b,r.air and 'airReports' or 'reports')
    return true
end

-- An aerial sighting can send a probe, not certify passage for an army.
-- Require a recent ground witness on this tile or a still connected strip.
function intel.foothold(map,b,d,r,tick)
    if not r.air then return true end
    if not r.tile then return false end
    for _,land in ipairs(b.reports) do
        local c=land.fromTile
        if not land.air and c and land.force==r.force and tick-land.seen<7200
            and c.passRevision==land.fromRevision and life.at(map,land.fromX,land.fromY)==c
            and intel.access(map,d,land) and intel.current(map,land,tick)
            and (c==r.tile or life.connected(map,c,r.tile)) then return true end
    end
    return false
end

-- A failed local step is not a defeat. A different approach or a new
-- observation after terrain work can try again, even before the timeout.
function intel.blocked(map,b,d,r,tick)
    for _,v in ipairs(b.obstacles or {}) do
        if v.seat==d.id and tick<v.retry and v.number==r.number and v.side==direction(d,r) then
            if v.cover then
                if r.seen<=v.seen or r.cover>=v.cover then return true end
            elseif v.tile and v.tile==life.at(map,v.x,v.y) and v.tile.passRevision==v.revision then
                return true
            end
        end
    end
    return false
end

function intel.obstacle(map,sq,tick,cover)
    local w=sq.watch
    if not w or not w.site or w.barrier or w.air then return end
    local b,d=intel.owner(map,sq,tick)
    if not b then return end
    local p=sq.group.position
    local e=witness(sq,false,p)
    if not e then return end
    local c=life.at(map,p.x,p.y)
    if not cover and not c then return end
    w.barrier={seat=d.id,x=p.x,y=p.y,number=w.site.number,side=direction(d,w.site),
        tile=c,revision=c and c.passRevision,cover=cover,seen=tick,eye=e,retry=tick+3600}
end

function intel.bias(map,b,d,r,air,size,tick,profile)
    if not b.lessons[1] then return 0 end
    local recent,side=nil,direction(d,r)
    for _,n in ipairs(b.lessons) do
        if comparable(n,r,air,size,tick,profile or 'line',side) and intel.access(map,d,n)
            and (not recent or n.tick>recent.tick) then recent=n end
    end
    if not recent then return 0 end
    if recent.value<0 and tick<recent.retry then return -16 end
    return recent.value * (tick-recent.tick<7200 and 3 or 1)
end

local function learn(map,b,d,w,p,tick)
    if p.corrects then
        -- The same ground assault took its observed objective after the
        -- casualty report. Amend only the surviving entry, never resurrect
        -- it, renew its lifetime or send a second lesson to the neighbour.
        for _,n in ipairs(b.lessons) do
            if n.tick==p.corrects and n.group==p.group and n.strike==p.strike and n.seat==d.id
                and not n.air and n.force==p.force and n.cover==p.cover and tick<n.untilTick then
                n.value=0
                life.count(b,'repulses',-1)
                life.count(b,'costly')
                strategy.result(b,w,p,tick)
                break
            end
        end
        return
    end
    -- Sector lessons can coalesce simultaneous reports. An operation must
    -- still hear from both of its arms, even on the same tick.
    if w.operation then strategy.result(b,w,p,tick) end
    local size=p.size or w.size
    local result=p.hit and (p.lost*3<size and 1 or 0) or -1
    local value,profile,side=result,w.profile or 'line',direction(d,p)
    local list,slot,oldest=b.lessons
    for i,n in ipairs(list) do
        if n.seat==d.id and comparable(n,p,w.air,size,tick,profile,side) then
            if n.tick>=p.tick or (n.group==p.group and n.strike==p.strike) then return end
            if value~=0 then value=min(2,max(-2,n.value+value)) end
            slot=i; break
        end
        if not oldest or n.tick<list[oldest].tick then oldest=i end
    end
    slot=slot or (#list<16 and #list+1 or oldest)
    local n={x=p.x,y=p.y,base=d.base,seat=d.id,force=p.force,cover=p.cover,air=w.air,band=band(size),
        side=side,profile=profile,group=p.group,strike=p.strike,value=value,tick=p.tick,aaX=p.aaX,aaY=p.aaY,
        untilTick=p.tick+EXPERIENCE,retry=p.tick+(value < -1 and 7200 or 3600),aa=p.aa,gain=p.hit}
    share(map,b,d,n)
    list[slot]=n
    if result<0 and not w.air then w.repulsed=p.tick end
    life.count(b,result<0 and 'repulses' or result>0 and 'gains' or 'costly')
end

-- Combat requires the real attacker and victim, not a disappearance or a
-- group centroid. Only a valuable kill or the actual objective is a gain.
function intel.combat(map,sq,unit,target,force,tick,hit,credit)
    local w=sq.watch
    if not w or not sq.onTheWay then return end
    local late=hit and w.repulsed and not sq.retreated and not w.mixed and w.site and w.site.entity==target
    if (w.learned and not late and ((w.role~='main' and w.role~='diversion') or w.contact or hit))
        or not target or not target.valid or target.surface~=map.surface
        or not map.universe.activePlayerForceSet[force] or target.force.name~=force
        or not roles.member(sq,unit,w.air) or not near(unit.position,target.position,64) then return end
    local b=intel.owner(map,sq,tick)
    if not b or not gates.attackAllowed(map,tick) then return end
    local p,r=target.position,w.site
    pace.contact(map,b,w,tick)
    -- A contact can wake the last remaining scan, but cannot originate a
    -- sighting on behalf of a dead fighter. Still use a surviving observer.
    if not w.seen and not w.woken and not w.survey then w.woken,w.scanAfter=true,tick end
    local aa=w.air and not hit and guns[target.type]
    local localFight=r and force==r.force and near(r,p,64) and near(r,unit.position,80)
    if not localFight and not aa then return end
    if w.role then
        local cmd=sq.group.command
        if not w.issued or not sq.goal or sq.goal.operation~=w.operation or sq.commandAttempt~=w.attempt
            or sq.retreated or not task.area(cmd,r.x,r.y,18,defines.distraction.by_enemy) then return end
    end
    -- Breaking a belt cannot summon the reserve. A mobile defender fighting
    -- at the diversion is useful evidence; a fixed gun there proves no such response.
    if localFight and not hit and not w.mixed and not w.signal and not w.contact then
        local mobile=target.type=='character' or target.type=='car' or target.type=='spider-vehicle'
        if (w.role=='main' and not w.pressure) or ((w.role=='diversion' or w.pressure) and mobile) then
            w.signal={x=p.x,y=p.y,force=force,tick=tick,mobile=mobile}
        end
    end
    if late and intel.current(map,r,tick) then
        -- Still require the ordinary live relay. A kill elsewhere, a lost
        -- witness or a replacement at this address cannot change the result.
        w.outcome={x=p.x,y=p.y,force=force,tick=tick,cover=r.cover,group=sq.groupNumber,
            strike=w.issued,corrects=w.repulsed,destroyed=target.unit_number,kind=target.type,defence=guns[target.type]}
        w.repulsed=nil
        return
    end
    if w.learned or w.mixed or (hit and target~=r.entity and (credit or 0)<2) then return end
    local outcome=w.outcome
    if outcome and (outcome.force~=force or not near(outcome,p,64)) then return end
    if not hit then w.lost=(w.lost or 0)+1 end
    if not outcome and (aa or hit or (w.lost or 0)*3>=w.size) then
        outcome={x=p.x,y=p.y,force=force,tick=tick,cover=localFight and r.cover or -1,
            group=sq.groupNumber,strike=w.issued or w.leg}
        w.outcome=outcome
    end
    if outcome then
        outcome.lost=w.lost or 0
        if w.operation then
            -- Take a snapshot before this death can trigger withdrawal.
            -- onDeath has not yet charged the current victim to sq.losses.
            outcome.cost=max(outcome.lost,(sq.losses or 0)-(sq.otherLosses or 0)
                -(w.initialLosses or 0)+(hit and 0 or 1))
        end
        if aa and not outcome.aa then outcome.aa,outcome.aaX,outcome.aaY=true,p.x,p.y end
        if hit then
            outcome.hit=true
            if w.operation and (not outcome.destroyed or target==r.entity) then
                outcome.destroyed,outcome.kind,outcome.defence=target.unit_number,target.type,guns[target.type]
                outcome.hitTick=tick
            end
        end
    end
end

-- The cover query is local, capped and never run for a remote decision.
function intel.cover(map,r)
    return map.surface.count_entities_filtered{position={x=r.x,y=r.y},radius=22,
        type=TURRETS,force=map.universe.activePlayerForces,limit=5}
end

local function observe(map,sq,w,tick)
    local patrol=w.courier and sq.goal and sq.goal.kind=='approach'
    local first,second,third=witness(sq,w.air,nil,patrol)
    if not first then return end
    local a,b,c=first.position,second and second.position,third and third.position
    -- One capped query, not one per scout. Account for the spread of a
    -- patrol, never for a distant straggler. An actual member must still
    -- be within 42 tiles and that same member must carry the report home.
    local radius=42
    if b then
        local span=(a.x-b.x)^2+(a.y-b.y)^2
        if c then span=max(span,(a.x-c.x)^2+(a.y-c.y)^2) end
        radius=radius+min(12,math.sqrt(span))
    end
    local best,score,eye,p
    local targets=map.surface.find_entities_filtered{position=a,radius=radius,force=map.universe.activePlayerForces,
        type=LOOK,limit=16}
    for _,e in ipairs(targets) do
        local pos=e.position
        local from=near(a,pos,42) and a or (b and near(b,pos,42) and b) or (c and near(c,pos,42) and c)
        if from and permitted(map,e) then
            local value=roles.priority(e.type)
            if not best or value>score or (value==score and e.unit_number<best.unit_number) then
                best,score,p=e,value,from
                eye=from==a and first or from==b and second or third
            end
        end
    end
    if not best then return end
    local q=best.position
    local tile=not w.air and life.at(map,p.x,p.y)
    return {base=w.base,seat=w.seat,source=sq.groupNumber,air=w.air,number=best.unit_number,entity=best,
        fromTile=tile,fromRevision=tile and tile.passRevision,
        x=q.x,y=q.y,fromX=p.x,fromY=p.y,kind=best.type,force=best.force.name,cover=intel.cover(map,q),
        tile=life.at(map,q.x,q.y),turret=guns[best.type],seen=tick,expires=tick+LIFE,witness=eye}
end

-- A flight may change targets twice. Freeze an unfinished result, including
-- its original survivor and denominator. Do not mix it with the next strike,
-- reset the six-look budget or revive a packet whose witness was lost.
function intel.nextLeg(sq,w,tick)
    local m=w.outcome
    if m then
        local pending=w.debrief or {}
        if not m.sent then m.eye,m.sent=witness(sq,true,m),tick end
        if m.eye and #pending<2 then
            m.size=w.size
            pending[#pending+1]=m
            w.debrief=pending
        end
    end
    w.size=max(1,sq.startSize-(sq.losses or 0))
    w.outcome,w.learned,w.seen,w.woken,w.assigned=nil,nil,nil,nil,nil
end

local function relay(map,b,d,sq,w,tick)
    local r=w.packet
    if r then
        local e=r.witness
        if not roles.member(sq,e,w.air) or tick>=r.expires or (w.courier and tick>=w.courier.expires) then
            w.packet=nil; life.count(b,'intercepted')
        elseif tick>=w.arrival and (not w.courier or near(e.position,{x=d.site.x+16,y=d.site.y+16},80))
            and (not w.survey or (sq.flightPhase=='return' and near(e.position,sq.originPosition,80))) then
            w.packet=nil
            if intel.current(map,r,tick) and put(map,b,d,r,tick) and w.courier then
                local plan=w.courier
                if plan.couriers then
                    for _,a in ipairs(plan.couriers) do
                        if a.group==sq.groupNumber then a.receipt=r; break end
                    end
                end
                -- Keep the delivered receipt visible immediately, as in old
                -- saves. At dispatch follow() still assesses both witnesses.
                if not intel.current(map,plan.receipt,tick) or r.cover<plan.receipt.cover then plan.receipt=r end
                w.delivered=true
            end
        end
    end
    local v=w.barrier
    if v and tick>=v.seen+90 then
        w.barrier=nil
        if tick<v.retry and roles.member(sq,v.eye,false) then
            v.eye=nil
            b.obstacles=b.obstacles or {}
            b.obstacles[b.cursor or 1]=v
            b.cursor=(b.cursor or 1)%8+1
            life.count(b,'blocked')
        end
    end
    if (w.courier and not w.delivered) or (w.survey and (sq.flightPhase~='return' or w.packet)) then return end
    local m=w.signal or (w.debrief and w.debrief[1]) or w.outcome
    if not m then return end
    if not m.sent then m.eye,m.sent=witness(sq,w.air,m),tick end
    local dead=not roles.member(sq,m.eye,w.air) or tick-m.tick>900
    if not dead and tick-m.sent<90 then return end
    if m==w.signal then
        if not dead and not w.mixed and not sq.retreated and w.issued and m.tick>=w.issued
            and sq.goal and sq.goal.operation==w.operation and sq.commandAttempt==w.attempt
            and task.groundOrder(sq,sq.goal) then
            w.contact=tick
            if w.pressure and m.mobile and tick<w.pressure.deadline and intel.current(map,w.site,tick) then
                -- Send only a short-lived fact. The remote front still needs
                -- its own target, approach, assault and final local check.
                w.pressure.response=tick+w.pressure.delay
                w.pressure.fresh=m.tick+1200
            elseif w.role=='diversion' and m.mobile then
                -- At most two operations. Delivery survives the messenger,
                -- not a later assignment, replaced target or changed board.
                for _,op in ipairs(b.operations) do
                    local a=op.second
                    if op.id==w.operation and op.board==w.board and a and a.group==sq.groupNumber
                        and a.report==w.site and a.sent==w.issued and op.responseBy and tick<op.responseBy
                        and intel.current(map,w.site,tick) then op.response=tick; break end
                end
            end
        end
        w.signal=nil
    elseif dead or tick-m.tick>=180 then
        local replaced=w.operation and sq.goal and sq.goal.operation==w.operation
            and sq.group.state~=defines.group_state.finished and not task.groundOrder(sq,sq.goal)
        if not dead and not replaced and not w.mixed then learn(map,b,d,w,m,tick) end
        if m==w.outcome then
            w.outcome,w.learned=nil,true
        else
            table.remove(w.debrief,1)
            if not w.debrief[1] then w.debrief=nil end
        end
    end
end

-- Dispatch and the rotating sampler share the same six looks. An arrival
-- on a sampling tick must never pay for the same query twice.
local function look(map,b,sq,w,tick)
    w.scans=w.scans+1
    w.lastLook=tick
    local r=observe(map,sq,w,tick)
    if not r then return end
    w.seen,w.packet,w.arrival=true,r,tick+(w.air and 90 or 150)
    w.site=w.site or r
    life.count(b,'observed')
end

-- Existing one-squad iterator. A sighting needs its original surviving witness.
function intel.step(map,sq,tick)
    local w=sq.watch
    if not w or not sq.onTheWay or tick<w.next then return end
    if tick>=w.untilTick then intel.finish(map,sq); return end
    local pending=w.packet or w.outcome or w.signal or w.barrier or w.debrief
    local scan=not w.seen and w.scans<6 and not sq.retreated and (not w.air or sq.flightPhase=='strike')
        and (not w.scanAfter or tick>=w.scanAfter)
    if not pending and not scan then return end
    w.next=tick+30
    local b,d=intel.owner(map,sq,tick)
    if not b or not gates.attackAllowed(map,tick) then intel.finish(map,sq); return end
    if pending then relay(map,b,d,sq,w,tick) end
    if not scan or w.packet then return end
    local dest=w.aim or sq.goal
    local approach=w.courier and dest and dest.kind=='approach'
    if dest and not w.woken then
        -- Spend the scout's remaining looks in the last stretch, including
        -- one on arrival. Sampling on the long march used up the allowance.
        local radius=w.survey and 32 or approach and (w.scans==5 and dest.reach or 80) or 128
        if (w.survey or w.scans>=2) and not near(sq.group.position,dest,radius) then
            w.scanAfter=tick+((w.survey or approach) and 30 or 120); return
        end
    end
    -- Without a waypoint, spread the remaining budget over a long march.
    w.scanAfter=tick+(approach and 90 or (not dest and not w.woken) and min(2400,240*2^w.scans) or 240)
    look(map,b,sq,w,tick)
end

function intel.finish(map,sq)
    local w=sq.watch
    local b=w and life.board(map)
    if b and b.id==w.board and w.packet then life.count(b,'intercepted') end
    sq.watch=nil
end

-- Read-only until the normal queue admits a follow-up. In particular a
-- full queue must not leave an orphaned shore assignment on the first scout.
function intel.shoreReport(map,sq,tick)
    if not sq.watch or not sq.support or sq.tactic~='probe' then return end
    local b,d=intel.owner(map,sq,tick)
    if not b or not gates.attackAllowed(map,tick) then return end
    for _,r in ipairs(b.reports) do
        if r.air and r.seat==d.id and r.expires>tick+1800 and r.cover<3
            and near(sq.group.position,r,640) and intel.current(map,r,tick)
            and not intel.foothold(map,b,d,r,tick) and not intel.blocked(map,b,d,r,tick) then
            return r
        end
    end
end

-- Bind the existing paid probe pair to its existing follow-up; no new
-- timer or free squad. A courier has to get its witness back to the seat.
function intel.probes(map,squads,plan,tick,shore)
    if not plan or not life.enabled(map) then return end
    local lookout
    for _,sq in ipairs(squads) do
        local w=sq.watch
        if w and sq.support and sq.tactic=='probe' then
            w.courier=plan
            plan.board=w.board
            plan.couriers=plan.couriers or {}
            plan.couriers[#plan.couriers+1]={group=sq.groupNumber}
            -- At most one of the paid scouts investigates an uncertain
            -- shore. Only its own returned ground sighting can send a wave.
            if not lookout then
                local b,d=intel.owner(map,sq,tick)
                local recon=sq==squads[1] and strategy.patrol(map,b,d,tick,plan)
                local r=not recon and ((sq==squads[1] and shore) or intel.shoreReport(map,sq,tick))
                if recon then
                    sq.goal=recon
                    lookout=true
                elseif r then
                    sq.goal={kind='approach',x=r.x,y=r.y,reach=24,untilTick=min(r.expires,plan.expires),
                        receipt=r,board=w.board}
                    lookout=true
                    life.count(map.campaign,'shoreProbes')
                end
            end
        end
    end
end

-- Called only at a normal dispatch boundary; don't interrupt a running order.
function intel.home(map,sq,tick)
    local w=sq.watch
    if not w or not w.courier or sq.retreated then return false end
    local b,d=intel.owner(map,sq,tick)
    if not b or tick>=w.courier.expires then return false end
    if w.delivered then
        sq.goal=nil
        sq.disbandTick=tick
        return true
    end
    -- A scout can cross the entire visible part of an outpost between
    -- samples. Look before goalMove drops its approach and starts an attack.
    local g=sq.goal
    if not w.seen and w.scans<6 and w.lastLook~=tick and sq.onTheWay and g and g.kind=='approach'
        and not g.courier and tick<g.untilTick and near(sq.group.position,g,g.reach)
        and gates.attackAllowed(map,tick) then
        w.scanAfter=tick+240
        look(map,b,sq,w,tick)
    end
    if w.packet and not sq.returningScout then
        sq.returningScout=true
        sq.goal={kind='approach',x=d.site.x+16,y=d.site.y+16,reach=24,untilTick=w.courier.expires,
            dash=true,courier=w.board}
    end
    return false
end

local function routeCurrent(map,r)
    local c=r.fromTile
    return r.air or (c and c.passRevision==r.fromRevision and life.at(map,r.fromX,r.fromY)==c)
end

function intel.authorised(map,sq,g,tick)
    local b,d=intel.owner(map,sq,tick)
    if not b or not gates.attackAllowed(map,tick) or tick>=g.untilTick then return false end
    if g.relief then
        local home=d
        if g.ally then
            home=life.resolve(map,g.ally,g.relief)
            if not life.link(map,d,home) then return false end
        end
        return g.board==b.id and g.relief==home.id and not sq.retreated and home.alarmUntil and tick<home.alarmUntil
            and home.woundX==g.x-16 and home.woundY==g.y-16
    end
    if g.recon then
        local p=b.plan
        return g.board==b.id and p and p.id==g.recon and p.seat==d.id and p.phase=='recon'
            and not sq.retreated and sq.watch.courier and g.approachSite==life.at(map,g.x,g.y)
            and g.approachSite.passRevision==g.approachRevision
    end
    if g.courier then return g.courier==b.id and sq.watch.packet~=nil end
    return g.board==b.id and g.receipt.seat==d.id and (not g.receipt.air or (sq.support and sq.tactic=='probe'))
        and intel.current(map,g.receipt,tick) and routeCurrent(map,g.receipt)
end

-- nil: waiting, false: permanently closed. A flight is never a route witness.
function intel.follow(map,plan,tick)
    if not plan.board then return true end
    local b=life.board(map)
    if not b or b.id~=plan.board or tick>=plan.expires then return false end
    local d=life.source(map,plan.chunk)
    if not d then return false end
    local best,value,pending
    -- One poor receipt must not suppress a second scout still returning.
    -- Two bounded slots, not a second order queue. The original ground
    -- observer and its tile are required even if a flight saw the same site.
    local slots=plan.couriers
    for i=1,slots and #slots or 1 do
        local a=slots and slots[i]
        local r
        if a then r=a.receipt else r=plan.receipt end
        if r then
            if d.id==r.seat and not r.air and r.cover<3 and routeCurrent(map,r) and intel.current(map,r,tick)
                and not intel.blocked(map,b,d,r,tick) and strategy.score(b,d,r,tick) then
                local bias=intel.bias(map,b,d,r,false,12,tick)
                local v=roles.priority(r.kind)-3*r.cover+bias
                if bias>=-5 and (not best or v>value or (v==value and r.seen>best.seen)) then best,value=r,v end
            end
        elseif a then
            local sq=map.universe.groupNumberToSquad[a.group]
            local w=sq and sq.watch
            if w and w.courier==plan and w.seat==d.id and not sq.retreated and not w.delivered
                and (w.packet or not w.seen) and intel.owner(map,sq,tick) then pending=true end
        else
            pending=true -- legacy plan has no roster
        end
    end
    if not best then
        if pending then return nil end
        return false
    end
    plan.receipt=best
    plan.waypoint={x=best.fromX,y=best.fromY}
    return true
end

return intel

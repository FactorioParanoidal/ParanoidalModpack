-- Only a physical member can author a sighting. The surface target index
-- and construction events can invalidate orders, not supply intelligence.
local intel = {}
local life = require('ColonyLife')
local pace = require('FrontPace')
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
local function contradict(old,r)
    if old.seat==r.seat and old.number==r.number and r.seen>old.seen
        and (r.cover~=old.cover or r.x~=old.x or r.y~=old.y or r.force~=old.force or r.tile~=old.tile) then
        old.superseded=true
        if old.revision then old.revision.closed=true end
    end
end

local function put(map,b,d,r,tick)
    local list,slot,oldest=b.reports
    for i,old in ipairs(list) do
        if old.seat==r.seat and old.number==r.number and old.air==r.air then
            if old.seen >= r.seen then return end
            contradict(old,r)
            -- A waiting probe or a marching group can still hold an older
            -- receipt. Equal updates share just one revocation flag, not
            -- a history, a new lifetime, a witness or a fresh route.
            if not old.superseded and not (old.revision and old.revision.closed) then
                old.revision=old.revision or {}
                r.revision=old.revision
            end
            slot=i; break
        elseif not old.pinned and (not oldest or old.expires<list[oldest].expires) then oldest=i end
    end
    slot=slot or (#list<16 and #list+1 or oldest)
    if not slot then life.count(b,'overflow'); return end
    for _,op in ipairs(b.operations) do
        contradict(op.main.report,r)
        if op.second then contradict(op.second.report,r) end
    end
    -- Outstanding plans (at most six) can also predate this mechanism
    -- or outlive eviction of the matching report from the local register.
    local pending=map.ai and map.ai.followUps
    if pending then
        for _,plan in ipairs(pending) do
            if plan.board==b.id and plan.receipt then contradict(plan.receipt,r) end
        end
    end
    r.delivered,r.witness=tick,nil
    share(map,b,d,r)
    list[slot]=r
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
                break
            end
        end
        return
    end
    local result=p.hit and (p.lost*3<w.size and 1 or 0) or -1
    local value,profile,side=result,w.profile or 'line',direction(d,p)
    local list,slot,oldest=b.lessons
    for i,n in ipairs(list) do
        if n.seat==d.id and comparable(n,p,w.air,w.size,tick,profile,side) then
            if n.tick>=p.tick or (n.group==p.group and n.strike==p.strike) then return end
            if value~=0 then value=min(2,max(-2,n.value+value)) end
            slot=i; break
        end
        if not oldest or n.tick<list[oldest].tick then oldest=i end
    end
    slot=slot or (#list<16 and #list+1 or oldest)
    local n={x=p.x,y=p.y,base=d.base,seat=d.id,force=p.force,cover=p.cover,air=w.air,band=band(w.size),
        side=side,profile=profile,group=p.group,strike=p.strike,value=value,tick=p.tick,
        untilTick=p.tick+EXPERIENCE,retry=p.tick+(value < -1 and 7200 or 3600),aa=p.aa}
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
    if (w.learned and not late and (not w.role or w.contact))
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
            or sq.retreated or not cmd or cmd.type~=defines.command.attack_area or cmd.radius~=18
            or cmd.distraction~=defines.distraction.by_enemy or not cmd.destination
            or cmd.destination.x~=r.x or cmd.destination.y~=r.y then return end
    end
    if localFight and w.role and not w.signal and not w.contact then
        w.signal={x=p.x,y=p.y,force=force,tick=tick}
    end
    if late and intel.current(map,r,tick) then
        -- Still require the ordinary live relay. A kill elsewhere, a lost
        -- witness or a replacement at this address cannot change the result.
        w.outcome={x=p.x,y=p.y,force=force,tick=tick,cover=r.cover,group=sq.groupNumber,
            strike=w.issued,corrects=w.repulsed}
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
        outcome.lost,outcome.aa=w.lost or 0,aa or outcome.aa
        if hit then outcome.hit=true end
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
            local value=guns[e.type] and 1 or roles.power(e.type) and 3 or 2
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
    local m=w.signal or w.outcome
    if not m then return end
    if not m.sent then m.eye,m.sent=witness(sq,w.air,m),tick end
    local dead=not roles.member(sq,m.eye,w.air) or tick-m.tick>900
    if not dead and tick-m.sent<90 then return end
    if m==w.signal then
        if not dead then w.contact=tick end
        w.signal=nil
    elseif dead or tick-m.tick>=180 then
        if not dead and not w.mixed then learn(map,b,d,w,m,tick) end
        w.outcome,w.learned=nil,true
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
    local pending=w.packet or w.outcome or w.signal or w.barrier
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
            -- At most one of the paid scouts investigates an uncertain
            -- shore. Only its own returned ground sighting can send a wave.
            if not lookout then
                local r=(sq==squads[1] and shore) or intel.shoreReport(map,sq,tick)
                if r then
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

function intel.authorised(map,sq,g,tick)
    local b,d=intel.owner(map,sq,tick)
    if not b or not gates.attackAllowed(map,tick) or tick>=g.untilTick then return false end
    if g.courier then return g.courier==b.id and sq.watch.packet~=nil end
    return g.board==b.id and g.receipt.seat==d.id and intel.current(map,g.receipt,tick)
end

-- nil: waiting, false: permanently closed. A flight is never a route witness.
function intel.follow(map,plan,tick)
    if not plan.board then return true end
    local b=life.board(map)
    if not b or b.id~=plan.board or tick>=plan.expires then return false end
    local r=plan.receipt
    if not r then return nil end
    local d=life.source(map,plan.chunk)
    if not d or d.id~=r.seat or r.air or not intel.current(map,r,tick) or r.cover>=3
        or intel.blocked(map,b,d,r,tick) or intel.bias(map,b,d,r,false,12,tick)<-5 then return false end
    plan.waypoint={x=r.fromX,y=r.fromY}
    return true
end

return intel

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
local route = require('ColonyRoute')
local min, max, abs = math.min, math.max, math.abs
local LIFE, EXPERIENCE = 14400, 21600
local NETWORK, GUNS, STRENGTH = 256, 16, 24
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
    local n = life.resolve(map,r.base,r.seat)
    if not n then return false end
    if r.to == d.id and life.link(map,d,n) then return true end
    -- The hive network: a delivered report or a lesson reaches other living
    -- seats of the district, slower with distance. It has no copies: killing
    -- the seat that holds it silences every colony relying on it.
    local told = r.delivered or r.tick
    if told then
        local distance = math.sqrt((n.site.x-d.site.x)^2+(n.site.y-d.site.y)^2)
        if distance <= NETWORK and game.tick >= told+90+2*distance then return true end
    end
    return false
end
-- FrontStrategy is loaded first and cannot require this module.
function strategy.access(map,d,r) return intel.access(map,d,r) end

-- A split into a flight starts a fresh watch. An air unit that stayed
-- with a walking group can never testify to passage by land.
function intel.assign(map,sq,chunk,tick,air)
    if not life.enabled(map) or sq.external or sq.settlers or sq.undergoundAttack then return end
    local d = life.source(map,chunk)
    if not d then return end
    local b = life.board(map,true)
    sq.watch = {board=b.id, base=d.base, seat=d.id, air=air, formed=tick, next=tick+60, scans=0,
        untilTick=tick+18000, size=sq.startSize or 1,
        -- Hunters are many. They look twice, after a contact or a long march.
        looks=sq.vengence and 2 or nil, scanAfter=sq.vengence and tick+1200 or nil}
end

function intel.owner(map,sq,tick)
    local w = sq.watch
    if not w or w.air ~= (sq.flight == true) or tick >= w.untilTick or sq.merged or sq.interrupted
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

local function witness(sq,air,site,patrol,exclude)
    local members = sq.group.members
    local first,second
    for i=1,min(#members,12) do
        local e=members[i]
        if e~=exclude and roles.member(sq,e,air) and (not site or near(e.position,site,80)) then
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
        and n.band==band(size) and roles.guard(n.cover)==roles.guard(r.cover) and n.side==side and near(n,r,64)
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
    return roles.guard(r.cover)~=roles.guard(old.cover) or r.x~=old.x or r.y~=old.y or r.force~=old.force or r.tile~=old.tile
end

local function contradict(old,r)
    -- A surviving forward observer can disprove earlier low cover, not
    -- certify a new route or an improvement. Its warning may arrive after
    -- another scout has already seen the defence change back.
    if r.denial and (r.cover<=old.cover or r.x~=old.x or r.y~=old.y or r.force~=old.force or r.tile~=old.tile) then return end
    -- put() gives the first delivery precedence on a conflicting tie.
    -- Apply the same rule to packets still in transit, even after eviction.
    if old.seat==r.seat and old.number==r.number and (r.seen>old.seen
        or (r.seen==old.seen and not old.delivered)) and differs(old,r) then
        old.superseded=true
        -- Equal observations share a revision. A late warning only closes
        -- observations older than itself, not a fresher one on that chain.
        local rev=not r.denial and old.revision or {}
        old.revision,rev.closed=rev,true
        if r.cover>old.cover and r.x==old.x and r.y==old.y and r.force==old.force and r.tile==old.tile then
            rev.reinforced=r.cover
        end
    end
end

-- A courier can outlive all 16 register entries. Index only group IDs
-- carrying a packet or using a borrowed approach, never a history of sites.
-- No packet can invalidate another before it has actually been delivered.
local function carrying(b,sq)
    b.carriers=b.carriers or {}
    b.carriers[sq.groupNumber]=true
end

function intel.receipt(map,sq,r,board)
    sq.goal.receipt,sq.goal.board=r,board
    local b=life.board(map)
    if b and b.id==board and sq.watch and sq.watch.board==board then carrying(b,sq) end
end

local function notify(map,b,r)
    if not b.carriers then return end
    for id in pairs(b.carriers) do
        local sq=map.universe.groupNumberToSquad[id]
        local w=sq and sq.watch
        local leg=sq and sq.goal and sq.goal.receipt
        if w and w.board==b.id and (w.packet or leg) then
            if w.packet then contradict(w.packet,r) end
            if leg then contradict(leg,r) end
        else b.carriers[id]=nil end
    end
end

local function revokeUses(map,b,r)
    notify(map,b,r)
    for _,op in ipairs(b.operations) do
        contradict(op.main.report,r)
        if op.main.landing then contradict(op.main.landing,r) end
        if op.second then
            contradict(op.second.report,r)
            if op.second.landing then contradict(op.second.landing,r) end
        end
    end
    -- At most six outstanding plans, including older saves without an index.
    local pending=map.ai and map.ai.followUps
    if not pending then return end
    for _,plan in ipairs(pending) do
        if plan.board==b.id then
            if plan.receipt then contradict(plan.receipt,r) end
            for _,a in ipairs(plan.couriers or {}) do
                if a.receipt then contradict(a.receipt,r)
                elseif not (b.carriers and b.carriers[a.group]) then
                    local sq=map.universe.groupNumberToSquad[a.group]
                    local w=sq and sq.watch
                    if w and w.courier==plan and w.packet then contradict(w.packet,r) end
                end
            end
        end
    end
end

local function put(map,b,d,r,tick)
    local list,slot,oldest,duplicate=b.reports
    for i,old in ipairs(list) do
        if old.seat==r.seat and old.number==r.number then
            -- Delivery order is not observation order. An old returning
            -- courier may not reopen a site contradicted by a newer flight.
            if old.seen>=r.seen then
                if differs(old,r) then return end
                if old.air==r.air then duplicate=old end
            end
            if old.air==r.air then slot=i end
        elseif old.number==r.number and old.seen>r.seen and differs(old,r) and intel.access(map,d,old) then
            return -- the district already has fresher news of this site
        end
        if not old.pinned and (not oldest or old.expires<list[oldest].expires) then oldest=i end
    end
    if duplicate then
        -- Two actual patrols can see the same site, but only one may have
        -- made an affordable passage. Keep the second route on its own
        -- follow-up without refreshing, relaying or replacing the newer fact.
        if r.patrolCost==nil or duplicate.superseded or (duplicate.revision and duplicate.revision.closed) then return end
        duplicate.revision=duplicate.revision or {}
        r.revision,r.delivered,r.witness=duplicate.revision,tick,nil
        life.count(b,'routeReports')
        return true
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
        elseif old.number==r.number and old.seen<r.seen and differs(old,r) and intel.access(map,d,old) then
            -- A neighbour's older report must not outbid the fresh one.
            local rev=old.revision or {}
            old.superseded,old.revision,rev.closed=true,rev,true
            if r.cover>old.cover and r.x==old.x and r.y==old.y and r.force==old.force and r.tile==old.tile then
                rev.reinforced=r.cover
            end
        end
    end
    revokeUses(map,b,r)
    r.delivered,r.witness=tick,nil
    share(map,b,d,r)
    list[slot]=r
    if r.rebuilt then life.count(b,'rebuilds') end
    strategy.observe(map,b,d,r,tick,b.obstacles and intel.blocked(map,b,d,r,tick))
    life.count(b,r.air and 'airReports' or 'reports')
    return true
end

-- An aerial sighting can send a probe, not certify passage for an army.
local function landing(map,d,r,land,tick)
    local c=land.fromTile
    return not land.air and not land.dangerSide and c and land.force==r.force and tick-land.seen<7200
        and intel.access(map,d,land) and intel.current(map,land,tick)
        and (c==r.tile or life.connected(map,c,r.tile))
end

-- Carry one real receipt through staging, not a permanent permission bit.
-- Unrelated eviction is harmless. Only search again on loss of this proof.
function intel.foothold(map,b,d,r,tick,known)
    if not r.air then return true end
    if not r.tile then return false end
    if known and landing(map,d,r,known,tick) then return true,known end
    for _,land in ipairs(b.reports) do
        if land~=known and landing(map,d,r,land,tick) then return true,land end
    end
    return false
end

-- Identical price boundary for a normal probe and a returning courier.
function intel.affordable(losses,size,gain)
    return losses*2<size and (losses*3<size or gain)
end

-- A bad passage is not bad intelligence about the building. A new
-- ground sighting or a different approach can still exploit that site.
function intel.blocked(map,b,d,r,tick)
    if r.dangerSide and r.dangerSide==direction(d,r) then return true end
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

function intel.obstacle(map,sq,tick,cover,eye)
    local w=sq.watch
    if not w or not w.site or w.barrier or w.air then return end
    local b,d=intel.owner(map,sq,tick)
    if not b then return end
    local p=cover and w.site or sq.group.position
    local e=eye or (not cover and witness(sq,false,p))
    if not e then return end
    local c=life.at(map,p.x,p.y)
    if not cover and not c then return end
    w.barrier={seat=d.id,x=p.x,y=p.y,number=w.site.number,side=direction(d,w.site),
        tile=c,revision=c and c.passRevision,cover=cover,seen=tick,eye=e,retry=tick+3600,
        denial=cover and true,force=w.site.force}
end

-- A cluster of real casualties on the way in is not a wall, a verdict
-- on the destination, or evidence about the far bank. Compare the two
-- proposed legs with the small danger area, not the whole launch sector.
local function crosses(a,b,p)
    local x,y=b.x-a.x,b.y-a.y
    local length=x*x+y*y
    if length==0 then return false end
    local t=((p.x-a.x)*x+(p.y-a.y)*y)/length
    if t<=0 then return false end
    t=min(1,t)
    return (p.x-a.x-t*x)^2+(p.y-a.y-t*y)^2<=28^2
end

function intel.risky(map,b,d,r,origin,via,tick)
    if not b.riskUntil or tick>=b.riskUntil then return false end
    for _,v in ipairs(b.obstacles) do
        if v.front and v.seat==d.id and v.force==r.force and tick<v.retry and near(v.front,r,144)
            and v.tile.passRevision==v.revision and life.at(map,v.x,v.y)==v.tile
            and (crosses(origin,via,v) or crosses(via,r,v)) then return true end
    end
    return false
end

-- A courier can witness the crossing before it knows which building lies
-- beyond it. Pin the survivor now, never reconstruct a route from a death count.
local function crossing(map,sq,w,unit,force,tick)
    local p,v=unit.position,w.crossing
    if v and v.eye then return end
    if not v or v.force~=force or tick-v.seen>=1800 or not near(v,p,64) or v.tile.passRevision~=v.revision
        or life.at(map,v.x,v.y)~=v.tile then
        local c=life.at(map,p.x,p.y)
        if not c then return end
        v={x=p.x,y=p.y,seat=w.seat,force=force,tile=c,revision=c.passRevision,seen=tick,n=0}
        w.crossing=v
    end
    v.n=v.n+1
    if v.n*3<w.size then return end
    v.eye=witness(sq,false,v,false,unit)
    if not v.eye then return end
    v.seen,v.retry=tick,tick+3600
    return v
end

local function approachLoss(map,sq,w,unit,r,tick,localFight,observed)
    local g=sq.goal
    if sq.retreated or w.mixed or not g or g.operation~=w.operation or g.area
        or not task.groundOrder(sq,g,route.ownsMove,observed) then return end
    if localFight then w.lost=(w.lost or 0)+1; return end
    if w.warned or near(unit.position,r,64) then return end
    local v=crossing(map,sq,w,unit,r.force,tick)
    if v then
        v.front={x=r.x,y=r.y}
        w.warning,w.warned,w.crossing=v,true,nil
    end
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

-- A later, independent patrol can recognise another installation on
-- the exact footprint of one we witnessed being destroyed. This is a
-- small clue about investment, not proof of production or a new target.
local function rememberSite(b,w,n,p)
    local r=w.site
    if w.operation and r and p.destroyed==r.number and roles.priority(r.kind)>=3 then
        n.removed={number=r.number,kind=r.kind,x=r.x,y=r.y,at=p.hitTick or p.tick}
        b.rebuildUntil=max(b.rebuildUntil or 0,n.untilTick)
    end
end

local function rebuilt(b,w,sq,q,tick)
    if not b.rebuildUntil or tick>=b.rebuildUntil or roles.priority(q.kind)<3 then return end
    for _,n in ipairs(b.lessons) do
        local old=n.removed
        if old and n.seat==w.seat and n.group~=sq.groupNumber and n.force==q.entity.force.name
            and old.at<tick and tick<n.untilTick and old.kind==q.kind and old.number~=q.number
            and old.x==q.x and old.y==q.y then return true end
    end
end

-- A cheap hit beside the objective can precede a very expensive assault.
-- The journey and the local fight can cross their thresholds separately.
local function priceBand(w,lost,cost)
    if lost*3>=w.size then return 2 end
    if (cost or lost)*3>=w.size then return 1 end
    return 0
end

-- A sector score can change without another sighting of the battery.
-- Keep at most one warning per slot with its own clock and original ally.
-- Older saves kept the warning directly on the lesson.
function intel.flak(n,tick)
    local a=n.flak or (n.air and n.aa and n)
    if a and tick<a.retry then return a end
end

local function battery(n,p,retry)
    return {x=p.aaX or p.x,y=p.aaY or p.y,force=p.force,seat=n.seat,base=n.base,to=n.to,
        group=p.group,strike=p.strike,retry=retry,gain=p.hit,tick=p.tick}
end

-- A shot learned separately from the sector result has its own messenger.
-- It is a new fact for today's neighbour, not a forward of an old warning.
local function reportGun(map,b,d,n,p)
    local a=battery(n,p,p.tick+3600)
    a.to=nil
    share(map,b,d,a)
    n.flak=a
end

local function learn(map,b,d,w,p,tick)
    -- Last witnessed destruction of the assigned building, not a sector
    -- score or a campaign win. Keep no coordinates, handles or live orders.
    local r=w.site
    if w.operation and w.issued and p.strike==w.issued and r and p.destroyed==r.number then
        b.lastTaken={operation=w.operation,kind=r.kind,air=r.air,cover=r.cover,seen=r.seen,
            basis=w.basis,issued=w.issued,hit=p.hitTick or p.tick,lost=p.cost or p.lost,size=w.size}
    end
    -- Sector lessons can coalesce or be evicted. An operation must still
    -- hear from both arms, but may count each round only once.
    if w.operation then strategy.result(b,w,p,tick) end
    local earlier=p.corrects or p.updates
    if earlier then
        -- Amend only the surviving entry. Never resurrect it, renew its
        -- lifetime, or send a second lesson to the neighbour.
        for _,n in ipairs(b.lessons) do
            if n.tick==earlier and n.group==p.group and n.strike==p.strike and n.seat==d.id
                and not n.air and n.force==p.force and n.cover==p.cover and tick<n.untilTick then
                if not n.costly and (p.corrects or p.lost*3>=w.size) then
                    life.count(b,n.gain and 'gains' or 'repulses',-1)
                    life.count(b,'costly')
                    n.value,n.gain,n.costly=0,true,true
                end
                rememberSite(b,w,n,p)
                break
            end
        end
        return
    end
    if w.operation and not w.air and p.hit and p.strike==w.issued and r and p.destroyed~=r.number then
        -- Scalars only, until this watch ends. One provisional hit can
        -- receive two price changes and the actual objective, not more votes.
        w.secondary={tick=p.tick,hitTick=p.hitTick,number=p.destroyed,kind=p.kind,
            level=priceBand(w,p.lost,p.cost)}
    end
    if w.air and p.hit then
        -- A kill under a different gun may mitigate, but never erase,
        -- the witnessed cost of this same approach. No cross-leg credit.
        for _,n in ipairs(b.lessons) do
            local a=intel.flak(n,tick)
            if a and a.group==p.group and a.strike==p.strike and a.seat==d.id and a.force==p.force then a.gain=true end
        end
    end
    local size=p.size or w.size
    local result=p.hit and (p.lost*3<size and 1 or 0) or -1
    if p.refines then
        -- One leg may deliver a hit and a firing position in either order.
        -- Never cast another vote or amend another flight's newer result.
        for _,n in ipairs(b.lessons) do
            if n.air and n.tick==p.refines and n.seat==d.id and n.force==p.force and n.group==p.group
                and n.strike==p.strike and tick<n.untilTick then
                if p.aa then reportGun(map,b,d,n,p) end
                if p.hit and (not n.gain or (not n.costly and result==0)) then
                    life.count(b,n.gain and 'gains' or 'repulses',-1)
                    life.count(b,result>0 and 'gains' or 'costly')
                    n.value,n.gain,n.costly=result==0 and 0 or min(2,p.before+1),true,result==0
                end
                break
            end
        end
        return
    end
    local value,profile,side=p.flakOnly and 0 or result,w.profile or 'line',direction(d,p)
    local list,slot,oldest,previous=b.lessons
    for i,n in ipairs(list) do
        if n.seat==d.id and comparable(n,p,w.air,size,tick,profile,side) then
            if n.tick>=p.tick or (n.group==p.group and n.strike==p.strike) then
                -- An older score cannot replace a newer one. A surviving
                -- witness can still identify a previously unknown battery.
                if p.aa and not intel.flak(n,tick) then
                    reportGun(map,b,d,n,p)
                    life.count(b,'flak')
                end
                return
            end
            if value~=0 then value=min(2,max(-2,n.value+value)) end
            slot,previous=i,n; break
        end
        if not oldest or n.tick<list[oldest].tick then oldest=i end
    end
    slot=slot or (#list<16 and #list+1 or oldest)
    local n={x=p.x,y=p.y,base=d.base,seat=d.id,force=p.force,cover=p.cover,air=w.air,band=band(size),
        side=side,profile=profile,group=p.group,strike=p.strike,value=value,tick=p.tick,
        untilTick=p.tick+EXPERIENCE,retry=p.tick+(value < -1 and 7200 or 3600),gain=p.hit,
        costly=(w.operation or w.air) and result==0 or nil}
    rememberSite(b,w,n,p)
    share(map,b,d,n)
    if w.air then
        n.flak=p.aa and battery(n,p,n.retry) or (previous and intel.flak(previous,tick))
        if p.tail then
            p.tail.refines,p.tail.before,p.tail.hit=p.tick,previous and previous.value or 0,p.hit or p.tail.hit
        elseif not p.flakOnly and p.strike==w.leg and (not p.hit or not p.aa) then
            w.airReceipt={tick=p.tick,hit=p.hit,aa=p.aa,before=previous and previous.value or 0}
        end
    end
    list[slot]=n
    if p.flakOnly then life.count(b,'flak'); return end
    if result<0 and not w.air then w.repulsed=p.tick end
    life.count(b,result<0 and 'repulses' or result>0 and 'gains' or 'costly')
end

-- Two previous legs can each leave a flak alert and an outcome in
-- transit. The current leg can add one alert. All share the same relay.
local function defer(w,m)
    if not m.eye then return end
    local pending=w.debrief or {}
    if #pending<5 then
        m.size=w.size
        if m.tail then m.tail.size=w.size end
        pending[#pending+1]=m
        w.debrief=pending
    end
end

-- Local air combat has two distinct facts: a loss under an observed gun
-- and a useful hit. Never let the second ride on the first observer's
-- clock or survive on that observer's word. One pair per leg, no chain.
local function airCombat(sq,w,unit,p,force,tick,hit,aa)
    if not hit then w.lost=(w.lost or 0)+1 end
    local lost,m=w.lost or 0,w.outcome
    if m then
        m.lost=lost
        if m.tail then m.tail.lost=lost; return end
    end
    local first=w.airReceipt or m
    if first then
        if first.refines or (hit and first.hit) or (not hit and (not aa or first.aa)) then return end
    elseif not hit and not aa and lost*3<w.size then return end
    local eye=hit and unit or witness(sq,true,p,false,unit)
    if not eye then return end
    local v={x=p.x,y=p.y,force=force,tick=tick,cover=w.site.cover,group=sq.groupNumber,
        strike=w.leg,aa=aa,hit=hit,lost=lost,sent=tick,eye=eye}
    if m then m.tail=v; return end
    if first then
        v.refines,v.before,v.hit=first.tick,first.before,first.hit or hit
        w.airReceipt=nil
    end
    w.outcome=v
end

-- Combat requires the real attacker and victim, not a disappearance or a
-- group centroid. Only a valuable kill or the actual objective is a gain.
function intel.combat(map,sq,unit,target,force,tick,hit,credit,observed)
    local w=sq.watch
    if not w or not sq.onTheWay or sq.interrupted then return end
    if w.air and (sq.flightPhase~='strike' or not task.flightOrder(sq,sq.flightOrder)) then return end
    local first=not w.mixed and not sq.retreated and w.secondary
    local late=hit and (first or w.repulsed) and not sq.retreated and not w.mixed and w.site and w.site.entity==target
    local losses=not hit and first and first.level<2
    local flight=w.airReceipt
    if (w.learned and not late and not losses and not flight and ((w.role~='main' and w.role~='diversion') or w.contact or hit))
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
    if w.courier and not w.air and not w.seen and not w.mixed and not sq.retreated then
        if not hit then crossing(map,sq,w,unit,force,tick)
        elseif (credit or 0)>=2 then w.routeGain=true end
    end
    local aa=w.air and not hit and guns[target.type]
    local localFight=r and force==r.force and near(r,p,64) and near(r,unit.position,80)
    if w.role and not w.issued and not hit and r and r.force==force then
        approachLoss(map,sq,w,unit,r,tick,localFight,observed)
        return
    end
    if not localFight then
        if aa and not w.flakReported then
            local eye=witness(sq,true,p,false,unit)
            if eye then
                w.flakReported=true
                defer(w,{x=p.x,y=p.y,aa=true,aaX=p.x,aaY=p.y,cover=-1,flakOnly=true,force=force,
                    group=sq.groupNumber,strike=w.leg,tick=tick,eye=eye,sent=tick,lost=1})
            end
        end
        return
    end
    if w.role then
        local cmd=observed or sq.group.command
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
    if losses or (late and intel.current(map,r,tick)) then
        -- An update has its own surviving witness and transmission time.
        -- The victim has not yet been included in the caller's loss count.
        local lost=(w.lost or 0)+(hit and 0 or 1)
        local cost=max(lost,(sq.losses or 0)-(sq.otherLosses or 0)-(w.initialLosses or 0)+(hit and 0 or 1))
        if losses then
            w.lost=lost
            local level=priceBand(w,lost,cost)
            if level<=first.level then return end
            first.level=level
        end
        local kind=hit and target.type or first.kind
        w.outcome={x=p.x,y=p.y,force=force,tick=tick,cover=r.cover,group=sq.groupNumber,
            strike=w.issued,corrects=w.repulsed,updates=first and first.tick,hit=true,lost=lost,cost=cost,
            destroyed=hit and target.unit_number or first.number,kind=kind,defence=guns[kind],
            hitTick=hit and tick or first.hitTick,sent=tick,eye=hit and unit or witness(sq,false,p,false,unit)}
        if hit then w.repulsed,w.secondary=nil,nil end
        return
    end
    if w.mixed or (hit and target~=r.entity and (credit or 0)<2) then return end
    if w.air then return airCombat(sq,w,unit,p,force,tick,hit,aa) end
    if w.learned then return end
    local outcome=w.outcome
    if outcome and (outcome.force~=force or not near(outcome,p,64)) then return end
    if not hit then w.lost=(w.lost or 0)+1 end
    if not outcome and (hit or (w.lost or 0)*3>=w.size) then
        outcome={x=p.x,y=p.y,force=force,tick=tick,cover=r.cover,group=sq.groupNumber,strike=w.issued}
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
        if hit then
            outcome.hit=true
            if w.operation and (not outcome.destroyed or target==r.entity) then
                -- An objective taken while a partial report is in transit
                -- cannot arrive on the earlier messenger's clock.
                if outcome.sent then outcome.eye,outcome.sent=unit,tick end
                outcome.destroyed,outcome.kind,outcome.defence=target.unit_number,target.type,guns[target.type]
                outcome.hitTick=tick
            end
        end
    end
end

-- The cover query is local, capped and never run for a remote decision.
-- Its result is a strength in ordinary gun turrets, not a number of guns:
-- toughness, reach, quality and firepower of each gun, and a wall in front.
-- The caches hold prototype data only: never saved, the same on every peer.
local hurt
local function effects(list,depth)
    local sum=0
    for _,q in pairs(list or {}) do
        local part=0
        if q.type=='damage' and q.damage then part=q.damage.amount or 0
        elseif q.type=='nested-result' then part=hurt(q.action,depth+1) end
        sum=sum+part*max(1,q.repeat_count or 1)*(q.probability or 1)
    end
    return sum
end

-- Rough damage of one shot. An area counts as two victims.
function hurt(items,depth)
    if not items or depth>4 then return 0 end
    local sum=0
    for _,item in pairs(items) do
        local part=0
        for _,way in pairs(item.action_delivery or {}) do
            part=part+effects(way.target_effects,depth)
            if way.type=='projectile' then
                local shell=prototypes.entity[way.projectile]
                if shell then part=part+hurt(shell.attack_result,depth+1)+hurt(shell.final_attack_result,depth+1) end
            elseif way.type=='beam' then
                local beam=prototypes.entity[way.beam]
                if beam then
                    part=part+hurt(beam.attack_result,depth+1)*max(1,(way.duration or 1)/max(1,beam.damage_interval or 1))
                end
            end
        end
        local many=item.type=='cluster' and max(1,item.cluster_count or 1)
            or (item.type=='area' or item.type=='line') and 2 or 1
        sum=sum+part*many*max(1,item.repeat_count or 1)*(item.probability or 1)
    end
    return sum
end

local shots={}
local function shot(key,ammo)
    local n=shots[key]
    if not n then
        n=ammo and hurt(ammo.action,0)/max(0.1,ammo.cooldown_modifier or 1) or 0
        shots[key]=n
    end
    return n
end

-- Damage per tick against a plain gun turret with plain magazines, including
-- the loaded ammo and the research of its owner. Unknown (flames) counts as 1.
local function firepower(e)
    local a=e.prototype.attack_parameters
    local common=prototypes.entity['gun-turret']
    local b,plain=common and common.attack_parameters,prototypes.item['firearm-magazine']
    if not a or not b or not plain then return 1 end
    local base=shot('item/firearm-magazine',plain.get_ammo_type('turret'))*(b.damage_modifier or 1)/max(1,b.cooldown)
    if base<=0 then return 1 end
    local n,category=0,nil
    if a.ammo_type then
        n=shot('gun/'..e.name,a.ammo_type)
        category=a.ammo_categories and a.ammo_categories[1]
    elseif e.type=='ammo-turret' then
        local slots=e.get_inventory(defines.inventory.turret_ammo)
        local stack=slots and #slots>0 and slots[1]
        if stack and stack.valid_for_read then
            local item=stack.prototype
            n=shot('item/'..item.name,item.get_ammo_type('turret'))*stack.quality.default_multiplier
            category=item.ammo_category and item.ammo_category.name
        end
    end
    if n<=0 then return 1 end
    local force=e.force
    n=n*(1+force.get_turret_attack_modifier(e.name))
    if category then
        n=n*(1+force.get_ammo_damage_modifier(category))*(1+force.get_gun_speed_modifier(category))
    end
    return n*(a.damage_modifier or 1)/max(1,a.cooldown)/base
end

local weights={}
local function prowess(e)
    local quality=e.quality.name
    local key=e.name..'/'..quality
    local w=weights[key]
    if w then return w end
    w=1
    local gun,common=prototypes.entity[e.name],prototypes.entity['gun-turret']
    if gun and common then
        local a,b=gun.attack_parameters,common.attack_parameters
        local reach=a and b and a.range and b.range and b.range>0 and a.range/b.range or 1
        local health=gun.get_max_health(quality)/max(1,common.get_max_health())
        w=math.sqrt(max(0.1,health)*max(0.1,reach))
    end
    weights[key]=w
    return w
end

local function evolution(map) return game.forces.enemy.get_evolution_factor(map.surface) end

-- The hive grows too: a gun weighs more only while it outclasses the units
-- of today. An empty or unpowered gun counts for half.
local function strength(e,evo)
    local w=min(4,max(1,prowess(e)*math.sqrt(max(0.1,firepower(e)))/(1+1.5*evo)))
    local s,states=e.status,defines.entity_status
    if s and (s==states.no_ammo or s==states.no_power) then w=w*0.5 end
    return w
end

-- Second result: the sample is full, there can be more guns than counted.
function intel.cover(map,r)
    local found=map.surface.find_entities_filtered{position={x=r.x,y=r.y},radius=22,
        type=TURRETS,force=map.universe.activePlayerForces,limit=GUNS}
    if not found[1] then return 0,false end
    local evo,total=evolution(map),0
    for i=1,#found do total=total+strength(found[i],evo) end
    -- Guns behind a real wall shoot longer.
    if map.surface.count_entities_filtered{position={x=r.x,y=r.y},radius=22,type='wall',
        force=map.universe.activePlayerForces,limit=12}>=12 then total=total*1.25 end
    return min(STRENGTH,max(1,math.floor(total+0.5))),#found>=GUNS
end

local function better(a,b)
    return a.score>b.score or (a.score==b.score and a.number<b.number)
end

-- Use the guns actually in this sample to shortlist candidates. They are
-- not a full defence census: confirm the winner's cover with the normal
-- local query. An exposed first choice still costs just one such query.
local function chooseSight(map,visible,profile)
    local n=#visible
    if n==0 then return end
    for i=1,n do
        local q=visible[i]
        for j=1,n do
            local gun=visible[j]
            if gun.turret and near(gun,q,22) then
                q.cover=q.cover+gun.weight
                if q.cover>=STRENGTH then break end
            end
        end
        q.score=roles.value(profile,q,0)
    end
    table.sort(visible,better)
    local best
    for i=1,min(n,3) do
        local q=visible[i]
        if best and not better(q,best) then break end
        q.cover=intel.cover(map,q)
        q.score=roles.value(profile,q,0)
        if not best or better(q,best) then best=q end
    end
    best.score=nil
    return best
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
    local targets=map.surface.find_entities_filtered{position=a,radius=radius,force=map.universe.activePlayerForces,
        type=LOOK,limit=16}
    if not targets[1] then return end
    local visible,evo={},evolution(map)
    for _,e in ipairs(targets) do
        local pos=e.position
        local from=near(a,pos,42) and a or (b and near(b,pos,42) and b) or (c and near(c,pos,42) and c)
        if from and permitted(map,e) then
            local q={entity=e,number=e.unit_number,kind=e.type,turret=guns[e.type],cover=0,
                x=pos.x,y=pos.y,fromX=from.x,fromY=from.y,witness=from==a and first or from==b and second or third}
            if q.turret then q.weight=strength(e,evo) end
            q.rebuilt=rebuilt(map.campaign,w,sq,q,tick)
            visible[#visible+1]=q
        end
    end
    local r=chooseSight(map,visible,w.profile or 'line')
    if not r then return end
    local tile=not w.air and life.at(map,r.fromX,r.fromY)
    r.base,r.seat,r.source,r.air=w.base,w.seat,sq.groupNumber,w.air
    r.fromTile,r.fromRevision=tile,tile and tile.passRevision
    r.force,r.tile,r.seen,r.expires=r.entity.force.name,life.at(map,r.x,r.y),tick,tick+LIFE
    return r
end

-- A flight may change targets twice. Freeze an unfinished result, including
-- its original survivor and denominator. Do not mix it with the next strike,
-- reset the six-look budget or revive a packet whose witness was lost.
function intel.nextLeg(sq,w,tick)
    local m=w.outcome
    if m then
        if not m.sent then m.eye,m.sent=witness(sq,true,m),tick end
        defer(w,m)
    end
    w.size=max(1,sq.startSize-(sq.losses or 0))
    w.outcome,w.learned,w.seen,w.woken,w.assigned=nil,nil,nil,nil,nil
    w.scanAfter,w.flakReported,w.airReceipt=nil,nil,nil
end

local function deliverObstacle(b,sq,w,key,tick)
    local v=w[key]
    if not v or tick<v.seen+90 then return end
    w[key]=nil
    if w.mixed or tick>=v.retry or not roles.member(sq,v.eye,false) then return end
    v.eye=nil
    b.obstacles=b.obstacles or {}
    b.obstacles[b.cursor or 1]=v
    b.cursor=(b.cursor or 1)%8+1
    if v.front then b.riskUntil=max(b.riskUntil or 0,v.retry) end
    if v.denial then
        -- Reject stale orders as well as future bids. No new target entry,
        -- no knowledge for another seat and no expiry extension.
        for _,r in ipairs(b.reports) do contradict(r,v) end
        revokeUses(sq.map,b,v)
    end
    life.count(b,v.front and 'crossfires' or 'blocked')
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
            if w.courier then w.returned=true end
            if intel.current(map,r,tick) and put(map,b,d,r,tick) and w.courier then
                -- Only the same returned eye can connect this costly approach
                -- to a site. Never restart its clock on the journey home.
                local v=w.crossing
                if r.dangerSide and v and v.eye==e and v.force==r.force and not near(v,r,64)
                    and v.tile.passRevision==v.revision and life.at(map,v.x,v.y)==v.tile then
                    v.front={x=r.x,y=r.y}
                    w.warning=v
                end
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
    if r and not w.packet then
        -- An unassigned observer temporarily uses its own packet as a site.
        -- A lost or rejected packet must not survive as a targeting witness.
        r.witness=nil
        if w.courier then w.crossing=nil end
        if w.site==r and not r.delivered then w.site=nil end
        if b.carriers and not (sq.goal and sq.goal.receipt) then b.carriers[sq.groupNumber]=nil end
    end
    if w.barrier then deliverObstacle(b,sq,w,'barrier',tick) end
    if w.warning then deliverObstacle(b,sq,w,'warning',tick) end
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
    elseif dead or m.flakOnly or m.refines or tick-m.tick>=180 then
        local replaced=w.operation and sq.goal and sq.goal.operation==w.operation
            and sq.group.state~=defines.group_state.finished and not task.groundOrder(sq,sq.goal)
        local tail=m.tail
        if replaced or w.mixed then tail=nil
        else
            if not dead then learn(map,b,d,w,m,tick) end
            if tail and tick-tail.sent>=90 and (tail.refines or tick-tail.tick>=180) then
                if tick-tail.tick<=900 and roles.member(sq,tail.eye,true) then learn(map,b,d,w,tail,tick) end
                tail=nil
            end
        end
        if m==w.outcome then
            w.outcome,w.learned=tail,not tail
        elseif tail then w.debrief[1]=tail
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
    if w.courier and not w.air then
        -- Freeze the outward leg. Fighting on the return cannot make an
        -- expensive approach cheap, or condemn an earlier safe passage.
        local lost=max(0,(sq.losses or 0)-(sq.otherLosses or 0))
        r.patrolCost=lost/max(1,w.size)
        if not intel.affordable(lost,w.size,w.routeGain) then
            local d=life.resolve(map,w.base,w.seat)
            if not d then return end
            r.dangerSide=direction(d,r)
        end
    end
    w.seen,w.packet,w.arrival=true,r,tick+(w.air and 90 or 150)
    carrying(b,sq)
    w.site=w.site or r
    life.count(b,'observed')
end

-- Existing one-squad iterator. A sighting needs its original surviving witness.
function intel.step(map,sq,tick)
    local w=sq.watch
    if not w then return end
    if tick>=w.untilTick then intel.finish(map,sq); return end
    if not sq.onTheWay or tick<w.next then return end
    local pending=w.packet or w.outcome or w.signal or w.barrier or w.warning or w.debrief
    local scan=not w.seen and w.scans<(w.looks or 6) and w.lastLook~=tick and not sq.retreated and not w.mixed
        and (not w.air or sq.flightPhase=='strike')
        and (not w.scanAfter or tick>=w.scanAfter)
    if not pending and not scan then return end
    if w.air then
        if sq.interrupted or not task.flightOrder(sq,sq.flightOrder,true) then return end
    elseif task.handedOff(sq,sq.group,route.ownsMove) then
        sq.interrupted=true
        return
    end
    -- With most squad slots taken, everyone looks and reports less often.
    local u=map.universe
    local busy=u.squadCount>(u.AI_MAX_SQUAD_COUNT or 20)*0.6
    w.next=tick+(busy and 60 or 30)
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
        *((busy and not approach) and 2 or 1)
    look(map,b,sq,w,tick)
end

function intel.finish(map,sq)
    local w=sq.watch
    local b=w and life.board(map)
    if b and b.id==w.board and w.packet then life.count(b,'intercepted') end
    if b and b.id==w.board and w.operation and not w.mixed and not sq.merged and not sq.interrupted
        and sq.startSize and (sq.losses or 0)>=sq.startSize then strategy.lost(b,w,game.tick) end
    if w and map.campaign and map.campaign.id==w.board and map.campaign.carriers then
        map.campaign.carriers[sq.groupNumber]=nil
    end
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
                    sq.goal={kind='approach',x=r.x,y=r.y,reach=24,untilTick=min(r.expires,plan.expires)}
                    intel.receipt(map,sq,r,w.board)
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
    if w.delivered or w.returned then
        sq.goal=nil
        sq.disbandTick=tick
        return true
    end
    -- A scout can cross the entire visible part of an outpost between
    -- samples. Look before goalMove drops its approach and starts an attack.
    local g=sq.goal
    if not w.mixed and not w.seen and w.scans<6 and w.lastLook~=tick and sq.onTheWay and g and g.kind=='approach'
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
        return g.board==b.id and p and p.id==g.recon and strategy.kin(p,d) and p.phase=='recon'
            and not sq.retreated and sq.watch.courier and g.approachSite==life.at(map,g.x,g.y)
            and g.approachSite.passRevision==g.approachRevision
    end
    if g.courier then return g.courier==b.id and sq.watch.packet~=nil end
    local r=g.receipt
    if g.board~=b.id or r.seat~=d.id or r.dangerSide or (r.air and not (sq.support and sq.tactic=='probe'))
        or not intel.current(map,r,tick) or not routeCurrent(map,r) then return false end
    -- A paid follow-up has one witnessed approach, not the operation's
    -- three staging options. A new crossing ahead calls for withdrawal,
    -- not an invented path, another payment or a charge on scent.
    if not sq.support and g.crossfires~=b.stats.crossfires then
        g.crossfires=b.stats.crossfires
        if intel.risky(map,b,d,r,sq.group.position,g,tick) then return false,r end
    end
    return true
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
                and not intel.blocked(map,b,d,r,tick) and strategy.score(b,d,r,tick)
                and (not b.riskUntil or tick>=b.riskUntil or not intel.risky(map,b,d,r,
                    {x=plan.chunk.x+16,y=plan.chunk.y+16},{x=r.fromX,y=r.fromY},tick)) then
                local bias=intel.bias(map,b,d,r,false,12,tick)
                local v=roles.priority(r.kind)-3*r.cover+bias-4*(r.patrolCost or 0)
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

-- Heavy operations borrow the next assignment of an already paid group.
-- Two operations per map, at most two ground groups each; no second roster,
-- recruitment loop, points debit, retained queue or extra command issuer.
local ops = {}
local life = require('ColonyLife')
local roles = require('FrontRoles')
local intel = require('FrontIntel')
local pace = require('FrontPace')
local strategy = require('FrontStrategy')
local team = require('FrontCoordination')
local task = require('SquadTask')
local route = require('ColonyRoute')
local gates = require('AIPredicates')
local field = require('FieldTactics')
local opportunity = require('MovementUtils').ordinaryOpportunity
local C = require('Constants')
local near, count = intel.near, life.count
local min, max, floor, sqrt = math.min, math.max, math.floor, math.sqrt

local function actor(map,op,a,tick)
    local sq = a and map.universe.groupNumberToSquad[a.group]
    local w = sq and sq.watch
    local g=sq and sq.goal
    if not w or w.operation~=op.id or w.board~=op.board or w.site~=a.report or w.role~=a.role
        or sq.retreated or sq.flight or sq.merged or (sq.disbandTick and sq.disbandTick<=tick)
        or not g or g.withdraw or g.operation~=op.id or g.board~=op.board or (g.commandAttempt and g.commandAttempt~=sq.commandAttempt)
        or (not g.final and (not g.tile or g.tile~=life.at(map,g.x,g.y) or g.tile.passRevision~=g.revision)) then return end
    local b,d = intel.owner(map,sq,tick)
    if not b or not intel.access(map,d,a.report) then return end
    if a.report.air and not a.sent then
        local viable,land=intel.foothold(map,b,d,a.report,tick,a.landing)
        if not viable then return end
        if a.landing~=land then a.landing=land end
    end
    if a.sent or (g.commandAttempt and sq.group.state~=defines.group_state.finished) then
        if not task.groundOrder(sq,g,route.ownsMove) then return end
    end
    return sq
end

local function valid(map,op,tick)
    return tick < op.ends and intel.current(map,op.main.report,tick) and actor(map,op,op.main,tick)
end

-- A raid can still support the same area, but it should not spend the
-- surface's one precision lock on the operation's own installation.
function ops.committed(map,number,tick)
    if not map.campaign then return false end
    local b=life.board(map)
    if not b then return false end
    for _,op in ipairs(b.operations) do
        if op.main.report.number==number and valid(map,op,tick) then return true end
        local a=op.second
        if a and a.role=='diversion' and a.report.number==number and valid(map,op,tick)
            and intel.current(map,a.report,tick) and actor(map,op,a,tick) then return true end
    end
    return false
end

local function release(b,op,tick)
    strategy.release(b,op,tick)
    op.main.report.pinned = nil
    if op.second then op.second.report.pinned = nil end
    if not op.main.sent then count(b,'cancelled') end
end

-- Only two slots. Called by the existing slow sweep and before new work.
function ops.clean(map,tick,admission)
    local b = life.board(map)
    if not b then return end
    for i=#b.operations,1,-1 do
        local op = b.operations[i]
        if not gates.attackAllowed(map,tick) or not valid(map,op,tick) then
            release(b,op,tick)
            table.remove(b.operations,i)
        elseif op.second and not op.second.sent and (not actor(map,op,op.second,tick)
            or not intel.current(map,op.second.report,tick)) then
            if op.second.report ~= op.main.report then op.second.report.pinned=nil end
            -- Keep a remote rendezvous. A local delay solely for an unsent
            -- wing no longer serves anyone; a guarded lead still needs quorum.
            if op.paired and op.second.role=='wing' and not op.link and op.main.go and op.main.go>tick then
                op.main.go=tick
            end
            op.second,op.paired=nil,false
            op.closed=true -- never replace a lost wing by drafting another group
        end
    end
    strategy.update(map,b,tick,intel,admission)
end

-- One paid arm at a guarded site is wasted without the second. While that
-- place is open, a random wave must not spend the points it needs. Ends
-- with the one invitation, the arrival of a leader or 600 ticks before muster.
function ops.holding(map,tick,quiet)
    local b=map.campaign and life.board(map)
    if not b then return false end
    for _,op in ipairs(b.operations) do
        if op.main.report.cover>=3 and not (team.answering(map,op) or (op.asks or 0)>=4 or op.closed or op.second or op.release or op.link)
            and tick+600<min(op.ends,op.muster) and not roles.leader(map,b,op.main.report) and valid(map,op,tick) then
            -- One operation is one case, however many attempts it stopped.
            if not quiet and not op.held then op.held=true; count(b,'held') end
            return true
        end
    end
    return false
end

function ops.prioritySource(map,chunk,pool,tick,held,patrolSlot,wingOnly)
    return team.origin(map,chunk,pool,tick,held,valid,patrolSlot,wingOnly)
end

-- A paid squad large enough is called up for this operation. That is not an
-- admission yet: flyers leave and units die before it has gathered.
function ops.invited(map,op,sq,cost,paused,tick)
    local b=life.board(map)
    if not b then return end
    op.asked,b.bidAfter=sq.groupNumber,tick+900
    sq.invitation={op=op.id,paused=paused or nil,size=sq.startSize or 1,cost=cost or 0}
end

-- The called squad has gathered. Asked twice: before its flyers leave and
-- (offered) after ops.offer. False: the squad is dismissed. One recruited in
-- the pause between waves serves its operation or goes home: the units stay,
-- the points for the living return, the invitation is open again.
function ops.gathered(map,sq,tick,offered)
    local call=sq.invitation
    if not call then return true end
    if offered and sq.campaignAssigned then sq.invitation=nil; return true end
    local b,op=life.board(map),nil
    for _,o in ipairs(b and b.operations or {}) do
        if o.asked==sq.groupNumber then op=o end
    end
    local bound=call.paused and not gates.canAttack(map,tick)
    if not offered then
        if not bound then return true end
        local bodies,_,force=roles.muster(sq,sq.group.members,true)
        if op and bodies>=6 and force>=2*op.main.report.cover then return true end
    end
    sq.invitation=nil
    if op then op.asked,b.bidAfter=nil,min(b.bidAfter or 0,tick+120) end
    if not bound then return true end -- the pause is over: an ordinary squad
    local packs,alive=map.universe.compressedUnits or {},0
    for _,unit in pairs(sq.group.members) do
        if unit.valid then
            local pack=packs[unit.unit_number]
            alive=alive+(pack and pack.count or 1)
        end
    end
    local refund=floor(call.cost*min(1,alive/max(1,call.size)))
    map.points=map.points+refund
    if refund>0 and map.universe.aiPointsPrintGainsToChat then
        game.print(map.surface.name..': Очки: +'..refund..'. [Роспуск подкрепления] Всего: '..string.format('%.2f',map.points))
    end
    sq.disbandTick=tick-1
    return false
end

-- The ground force that really gathered, not the number once called up.
local function strength(sq)
    return sq.watch and sq.watch.force or max(0,(sq.startSize or 0)-(sq.losses or 0))
end

-- An admitted operation or a fresh breakthrough: no time to change course.
function ops.underway(map,tick)
    local b=life.board(map)
    if not b then return false end
    for _,op in ipairs(b.operations) do
        if valid(map,op,tick) then return true end
    end
    local p=b.plan
    return p~=nil and p.phase=='exploit' and p.saveUntil~=nil and tick<p.saveUntil
end

-- A paid settler party may found its nest on the way to the front. One party
-- in two minutes, so the ore still gets its settlers.
function ops.frontier(map,chunk,tick)
    local b=life.board(map)
    local p=b and b.plan
    if not p or tick>=p.expires or tick<(b.outpostAfter or 0) then return end
    local distance=(chunk.x+16-p.x)^2+(chunk.y+16-p.y)^2
    if distance<256^2 or distance>960^2 then return end
    b.outpostAfter=tick+7200
    count(b,'outposts')
    return {x=p.x,y=p.y}
end

-- The reported site of a campaign that needs force now, not eyes. Only a
-- building still standing: ruins of the last assault call nobody.
function ops.front(map,tick)
    local b=life.board(map)
    local p=b and b.plan
    if not p or tick>=p.expires or (p.phase~='prepare' and p.phase~='attack' and p.phase~='exploit') then return end
    -- Champions know what the leading seat knows: a report dies with its nest.
    local d=life.resolve(map,p.base,p.seat)
    if not d then return end
    local best,top
    for _,r in ipairs(b.reports) do
        if r.force==p.force and r.number~=p.lastHit and near(r,p,144) and intel.current(map,r,tick) and intel.access(map,d,r) then
            local v=roles.priority(r.kind)+(r.number==p.number and 4 or 0)
            if not top or v>top or (v==top and r.number<best.number) then best,top=r,v end
        end
    end
    if best then return {x=best.x,y=best.y} end
end

-- A refreshed receipt can be a new table for the same installation. Compare
-- positions against both arms *before* ranking, or an occupied best target
-- hides every independent opportunity on this surface.
local function occupied(b,r)
    for _,op in ipairs(b.operations) do
        if near(r,op.main.report,160) or (op.second and op.second.role=='diversion'
            and near(r,op.second.report,160)) then return true end
    end
    return false
end

-- Reuse the rendezvous travel model. A lower bound, not a path guarantee:
-- don't spend stores if even a straight approach misses the appointment.
local function inTime(origin,g,travel,tick,expires,muster)
    local ready=tick+floor(max(0,sqrt((origin.x-g.x)^2+(origin.y-g.y)^2)-g.reach)*5)
    return (not muster or ready<muster) and ready+travel+120<expires
end

local staging
local function selectReport(map,b,d,sq,profile,tick,diversion)
    local apart=diversion and diversion.main.report
    local origin = sq.group.position
    local reserve=not apart and life.saving(b,d,tick,3)
    local precise=not field.lockAvailable(map,tick) and map.objectiveRaid
    local best, highest, commander, goal, travel
    for _,r in ipairs(b.reports) do
        if not r.pinned and (not precise or r.number~=precise.unit) and r.expires-tick >= 1800
            and not near(origin,r,80) and near(origin,r,640)
            and (not apart or (apart.force == r.force and r.cover < 3 and not near(apart,r,192)))
            and not occupied(b,r) and intel.access(map,d,r) and intel.current(map,r,tick)
            and not intel.blocked(map,b,d,r,tick) then
            local dist = sqrt((origin.x-r.x)^2+(origin.y-r.y)^2)
            local leader = roles.leader(map,b,r)
            local bias = intel.bias(map,b,d,r,false,strength(sq),tick,profile)
            local value = roles.value(profile,r,dist,leader) + bias - floor((tick-r.seen)/3600)
            -- Air can report an object but never certify a land corridor.
            if r.air then value = value-3 end
            local preference=strategy.score(b,d,r,tick)
            -- A campaign may take on a wall no single arm would choose. A
            -- token force cannot open a siege; repulses still veto it.
            -- However good the score, a guarded gun line needs the full force.
            local staffed=apart or not (r.turret and r.cover>=3) or strength(sq)>=max(12,4*r.cover)
            local siege=not apart and staffed and strategy.siege(b,r)
            local viable=staffed and (value>0 or siege) and bias> -12 and preference and (not reserve or preference>0)
            if viable and not apart then value=value+preference end
            if viable and (not highest or value > highest
                or (value == highest and r.number < best.number)) then
                local g,eta=staging(map,b,d,sq,r,profile,apart and 'diversion' or 'main',tick,diversion)
                if g then
                    best,highest,commander,goal,travel = r,value,leader,g,eta
                    g.preferred=not apart and preference>0 or nil
                end
            end
        end
    end
    return best,commander,goal,travel
end

-- Compare up to three approaches, including the opposite flank when
-- both the first landing and the centre are unavailable or too late.
-- No path query; a missing approach is not a combat outcome.
staging = function(map,b,d,sq,r,profile,role,tick,op,landing)
    local origin=sq.group.position
    local dx,dy=r.x-origin.x,r.y-origin.y
    local distance=sqrt(dx*dx+dy*dy)
    if distance < 80 then return end
    local viable,land=intel.foothold(map,b,d,r,tick,landing)
    if not viable then return end
    dx,dy=dx/distance,dy/distance
    local back=min(distance*0.52,role=='reserve' and 144 or 96)
    local side=profile=='flank' and 80 or role=='reserve' and 12 or 40
    if role~='main' then side=-side end
    local avoided,flank=nil,side
    local expires=op and min(op.ends,r.expires) or r.expires
    for i=1,3 do
        local x,y=r.x-back*dx+side*dy,r.y-back*dy-side*dx
        local c=life.at(map,x,y)
        if c and c.terrainPass and c.terrainPass ~= C.CHUNK_IMPASSABLE then
            local g={kind='campaign',x=x,y=y,reach=28,tile=c,revision=c.passRevision,bypass=avoided,landing=land}
            local eta=floor(sqrt(back*back+side*side)*5)
            if inTime(origin,g,eta,tick,expires,op and op.muster) then
                if not intel.risky(map,b,d,r,origin,g,tick) then return g,eta end
                avoided=true
            end
        end
        if i==1 then side=avoided and -flank or 0
        else side=side==0 and -flank or 0 end
    end
end

local function setStage(b,op,a,sq,goal,travel)
    a.ready,a.travel,a.landing=nil,travel,goal.landing
    goal.landing,goal.crossfires=nil,b.stats.crossfires
    goal.operation,goal.board,goal.untilTick=op.id,b.id,op.ends
    sq.goal=goal
end

local function enlist(b,op,sq,r,profile,role,goal,travel,tick)
    local a = {group=sq.groupNumber,report=r,profile=profile,role=role,
        base=sq.watch.base,seat=sq.watch.seat}
    if role=='main' then op.main=a else op.second=a end
    r.pinned=op.id
    setStage(b,op,a,sq,goal,travel)
    local w=sq.watch
    w.role,w.operation,w.site,w.assigned=role,op.id,r,tick
    w.size,w.profile=max(1,strength(sq)),profile
    w.basis=goal.bypass and 'bypass' or role~='main' and role or goal.preferred and 'plan'
        or op.leader and 'leader' or r.rebuilt and 'rebuilt' or 'rank'
    w.initialLosses=(sq.losses or 0)-(sq.otherLosses or 0)
    sq.campaignAssigned=true
    count(b,role)
    if goal.bypass then count(b,'bypasses') end
    b.lastRole,b.lastProfile=role,profile
end

-- Recruitment, gathering and staging have different clocks. Never keep a
-- lead waiting on a promise: only a real group can use the unused interval
-- before muster. A guarded front without a leader is waiting anyway.
local function joining(map,b,op,w,tick)
    if op.closed or op.second or op.release or tick>=op.muster or tick+120>=op.ends
        or (op.link and (op.link.arrival or op.link.started)) then return false end
    if tick<op.joinUntil then return true end
    if op.link then return false end
    return (op.main.report.cover>=3 and not roles.leader(map,b,op.main.report))
        or (w.formed and w.formed<op.joinUntil and not op.main.ready)
end

local function offerWing(map,b,d,sq,profile,tick)
    for _,op in ipairs(b.operations) do
        local r=op.main.report
        if joining(map,b,op,sq.watch,tick)
            and intel.access(map,d,r) and d.stock >= 1 and strength(sq)>=2*r.cover and near(sq.group.position,r,640)
            and not intel.blocked(map,b,d,r,tick)
            and intel.bias(map,b,d,r,false,strength(sq),tick,profile)>-12 then
            -- A bastion needs two attacking arms. A reserve that waits for
            -- contact cannot also be the arm required to permit that contact.
            local role,goal,travel='wing'
            if r.cover < 3 then
                if profile=='screen' or profile=='guard' or profile=='hold' then
                    if not op.link or op.link.probe~=op.id then role='reserve' end
                elseif tick<op.joinUntil and not op.link and (profile=='flank' or profile=='rush')
                    and not op.air and not roles.leader(map,b,r) and intel.foothold(map,b,d,r,tick) then
                    local other,_,g,eta=selectReport(map,b,d,sq,profile,tick,op)
                    if other then r,role,goal,travel=other,'diversion',g,eta end
                end
            end
            if not goal then goal,travel=staging(map,b,d,sq,r,profile,role,tick,op) end
            if goal and life.spend(b,d,1) then
                if tick>=op.joinUntil then count(b,'lateWings') end
                enlist(b,op,sq,r,profile,role,goal,travel,tick)
                return true
            end
        end
    end
end

-- One local guard duty per surface at a time, paid for by giving up an
-- uncommitted assault or a waiting reserve. The casualty is a location, not
-- knowledge of the attacker's whereabouts. No new roster, order or refund.
local function relief(b,d,sq,tick,ally)
    local alarm = d.alarmUntil
    if not alarm or alarm-tick < 300 or alarm==d.answered or (b.guardUntil or 0)>tick
        or not d.woundX or not near(sq.group.position,d.site,224) then return end
    local untilTick = min(alarm,tick+1200)
    local x,y = d.woundX+16,d.woundY+16
    if (sq.group.position.x-x)^2+(sq.group.position.y-y)^2 > 224^2 then return end
    b.guardUntil,d.answered = untilTick,alarm
    local w=sq.watch
    w.role,w.operation,w.site,w.signal,w.contact=nil,nil,nil,nil,nil
    sq.goal={kind='approach',relief=d.id,ally=ally,board=b.id,x=x,y=y,reach=32,untilTick=untilTick}
    sq.campaignAssigned=true
    count(b,'relief')
    return true
end

-- After split, before packing. Only untouched, ordinary paid assaults or
-- approach flanks can opt in; ColonyOrders' specific ticket always wins.
function ops.offer(map,sq,tick)
    local w=sq.watch
    if not w or not w.free or sq.flight or sq.onTheWay or sq.retreated or sq.colonySlot or sq.colonyMission
        or not sq.learn or (sq.formationCost or 0)<=0 or sq.excluded or sq.external or w.mixed
        or sq.waveId or sq.support or sq.fieldBreach or sq.pendingGoal or sq.kamikaze or sq.rabid
        or (sq.goal and sq.goal.kind~='approach') or (sq.tactic~='assault' and sq.tactic~='flank') then return end
    w.free=nil
    local b,d=intel.owner(map,sq,tick)
    if not b or not gates.attackAllowed(map,tick) then return end
    local bodies,profile,force
    if d.alarmUntil and tick<d.alarmUntil and tick>=(b.guardUntil or 0) and d.answered~=d.alarmUntil then
        bodies,profile,force=roles.muster(sq,sq.group.members,true)
        if bodies<6 or relief(b,d,sq,tick) then return end
    end
    local call=b.distress
    if call and call.seat~=d.id and tick<call.expires and tick>=call.at+90 and tick>=(b.guardUntil or 0)
        and d.recovery<=tick then
        local hurt=life.resolve(map,call.base,call.seat)
        if hurt and hurt.alarmUntil==call.expires and life.link(map,d,hurt) then
            if not bodies then bodies,profile,force=roles.muster(sq,sq.group.members,true) end
            if bodies<6 then return end
            if relief(b,hurt,sq,tick,hurt.base) then count(b,'allied'); return end
        end
    end
    if life.engaged(map) or #b.reports==0 then return end
    if d.recovery > tick or d.stock < 1 then count(b,'saving'); return end
    ops.clean(map,tick,true)
    if not bodies then bodies,profile,force=roles.muster(sq,sq.group.members,true) end
    if bodies<6 then return end
    w.force=force
    count(b,'offers')
    local call=sq.invitation
    if not call and not sq.goal and opportunity(map,sq,tick)=='local' then count(b,'keptLocal'); return end
    if not life.saving(b,d,tick,1) and offerWing(map,b,d,sq,profile,tick) then return end
    -- an arm recruited in the pause does not open an attack of its own
    if call and call.paused and not gates.canAttack(map,tick) then return end
    if #b.operations>=2 or (d.ready and d.ready>tick) then return end
    if d.stock<3 then count(b,'saving'); return end
    local r,leader,goal,travel=selectReport(map,b,d,sq,profile,tick)
    if not r then count(b,'noReport'); return end
    if not pace.allow(map,b,tick) then return end
    if not life.spend(b,d,3) then return end
    local wait=profile=='rush' and 600 or profile=='guard' and 1800 or 1200
    if leader then wait=600; count(b,leader) end
    d.ready=tick+wait*2
    b.nextId=b.nextId+1
    local op={id=b.nextId,board=b.id,started=tick,joinUntil=tick+wait,
        muster=tick+wait+3000,ends=min(tick+9000,r.expires),leader=leader}
    enlist(b,op,sq,r,profile,'main',goal,travel,tick)
    strategy.begin(b,d,op,tick)
    team.join(map,b,d,op,tick)
    b.operations[#b.operations+1]=op
    pace.start(map,b,tick)
end

local function assignment(map,sq,goal,tick)
    local b=life.board(map)
    if not b or b.id~=goal.board or not gates.attackAllowed(map,tick) then return end
    for _,op in ipairs(b.operations) do
        if op.id==goal.operation then
            local lead=valid(map,op,tick)
            if not lead then return end
            if lead==sq then return op,op.main,b end
            local a=op.second
            if a and a.group==sq.groupNumber and actor(map,op,a,tick)==sq and intel.current(map,a.report,tick) then
                return op,a,b
            end
        end
    end
end

local function groundAt(sq,point)
    local members=sq.group.members
    for i=1,min(#members,12) do
        if roles.member(sq,members[i],false) and near(members[i].position,point,60) then return members[i] end
    end
end

-- Only after both local quorums agree, once per link. A group centre or
-- a leftover flight alone must not make the opposite army commit.
local function onStation(map,arm)
    local sq=map.universe.groupNumberToSquad[arm.group]
    return sq and sq.watch and not sq.watch.mixed and sq.goal and groundAt(sq,sq.goal)
end

-- A remote front may promise only an arm actually waiting on its own
-- live command. A stale 'ready' bit, even at the right position, is not enough.
local function otherReady(map,op,tick,localOp)
    if op.release then return end
    local lead=op.main.ready and valid(map,op,tick)
    if not lead or not task.waiting(lead,lead.goal) or not near(lead.group.position,lead.goal,lead.goal.reach) then return end
    local second=op.second
    if second then
        local sq=second.ready and actor(map,op,second,tick)
        if not sq or not task.waiting(sq,sq.goal) or not near(sq.group.position,sq.goal,sq.goal.reach) then return end
    elseif tick<op.joinUntil then return end
    local staffed=onStation(map,op.main) and (not second or onStation(map,second))
        and onStation(map,localOp.main) and (not localOp.second or onStation(map,localOp.second))
    return max(op.main.travel,second and second.role=='wing' and second.travel or 0),staffed
end

local function releaseTime(map,op,a,tick)
    local main,second=op.main,op.second
    if not op.release then
        local counter=not second and team.counter(map,map.campaign,op,tick)
        local partner=second and second.ready and actor(map,op,second,tick)
        local paired=partner and (a==second or task.waiting(partner,partner.goal))
            and near(partner.group.position,partner.goal,partner.goal.reach) and intel.current(map,second.report,tick)
        local lead=main.ready and actor(map,op,main,tick)
        if not lead or (a~=main and not task.waiting(lead,lead.goal)) or not near(lead.group.position,lead.goal,lead.goal.reach)
            or (not paired and not counter and tick < (second and op.muster or op.joinUntil)) then return end
        -- Do not send an isolated diversion when the report will expire
        -- before a response could be exploited, even at the projected speed.
        if paired and second.role=='diversion' and tick+second.travel+main.travel+210>=op.ends then
            return false
        end
        -- A guarded site requires the promised second arm or a leader still
        -- present. Expired intelligence is checked separately, even in combat.
        if main.report.cover>=3 and not (paired and second.role=='wing'
            and onStation(map,main) and onStation(map,second))
            and not roles.leader(map,map.campaign,main.report) then return end
        local depart=tick
        if counter then
            counter.answered=op.id
            if op.link then op.link.broken=true end
            count(map.campaign,'counters')
        elseif op.link then
            local travel=max(main.travel,paired and second.role=='wing' and second.travel or 0)
            depart=team.depart(map,map.campaign,op,tick,travel,otherReady)
            if not depart then return depart end
        end
        op.release=tick
        op.paired=not not paired
        main.go=depart
        if paired then
            if second.role=='diversion' then
                second.go,main.go=tick,nil
                op.responseBy=min(op.ends-main.travel-120,tick+second.travel+1800)
            elseif second.role=='wing' then
                local arrival=depart+max(main.travel,second.travel)
                main.go,second.go=arrival-main.travel,arrival-second.travel
            end
        end
    end
    if a==second and not op.paired then return false end
    if a==main and op.responseBy and not main.go then
        -- Wait for the actual attack, not predicted travel time. A mobile
        -- reaction creates a short opening. With no such evidence only an
        -- independently weak site justifies proceeding, and only after the
        -- other arm really drew level. Never infer that the first site emptied.
        if tick >= op.responseBy or not second then return false end
        if op.response and tick-op.response<=900 then
            main.go=tick
            count(map.campaign,'answered')
        elseif second.sent and tick>=second.sent+600 then
            if main.report.cover>1 then return false end
            main.go=tick
            count(map.campaign,'independent')
        elseif not second.sent and not actor(map,op,second,tick) then return false end
    end
    if a.role=='reserve' then
        local lead=actor(map,op,main,tick)
        if not lead or tick>op.release+2400 then return false end
        return main.sent and lead.watch.contact and lead.watch.contact>=main.sent and tick or nil
    end
    return a.go
end

local function handedOff(map,sq,g)
    if (g.commandAttempt and sq.group.state~=defines.group_state.finished and not task.groundOrder(sq,g,route.ownsMove))
        or (not g.commandAttempt and sq.ordinaryOrder and task.handedOff(sq,sq.group,route.ownsMove)) then
        sq.goal,sq.interrupted=nil,true
        intel.finish(map,sq)
        return true
    end
end

-- If the lead leaves first, the wing must not fall through to a scent
-- attack on its next turn. Keep only the withdrawal on its own receipt.
local function withdraw(map,b,op,a,tick)
    count(b,'withheld')
    local partner=op.second
    if a~=op.main then partner=op.main end
    -- Don't recall an arm already fighting, or a diversion at a different site.
    if partner and not partner.sent and (not op.release or partner.report==a.report) then
        local other=actor(map,op,partner,tick)
        if other then other.goal.withdraw=true end
    end
    return false,a.report
end

-- A crossing can be reported while this arm is already on its way.
-- Reconsider the remaining legs once per new warning, not every rotation.
-- One change of approach before release, never another arm or a later clock.
local function reviewPath(map,b,op,a,sq,g,tick)
    if a.sent or g.area or g.crossfires==b.stats.crossfires then return end
    g.crossfires=b.stats.crossfires
    local d=life.resolve(map,sq.watch.base,sq.watch.seat)
    if not d or not intel.risky(map,b,d,a.report,sq.group.position,g,tick) then return end
    if not op.release and not g.redirected and not (op.link and (op.link.arrival or op.link.started)) then
        local nextGoal,travel=staging(map,b,d,sq,a.report,a.profile,a.role,tick,op,a.landing)
        if nextGoal then
            if g.commandAttempt and sq.group.state~=defines.group_state.finished then
                if not task.stopOwned(map,sq,g,tick,route.ownsMove) or sq.goal~=g or sq.interrupted then return true end
            end
            nextGoal.bypass,nextGoal.redirected=true,true
            setStage(b,op,a,sq,nextGoal,travel)
            sq.watch.basis='bypass'
            if not g.bypass then count(b,'bypasses') end
            return true
        end
    end
    g.refusal='crossfire'
    return withdraw(map,b,op,a,tick)
end

-- A delivered warning can invalidate the operation before the next dispatch.
-- Keep the direction to avoid on the original receipt, not on the freed slot.
local function danger(sq,g)
    local w=sq.watch
    if not w or g.area or w.board~=g.board or sq.retreated then return end
    local r=g.operation and w.operation==g.operation and w.site or (not sq.support and g.receipt)
    if r and (g.withdraw or (r.revision and r.revision.reinforced)) then return r end
end

function ops.withdrawal(map,sq,g,tick)
    local r=danger(sq,g)
    if not r or tick>=g.untilTick or not gates.attackAllowed(map,tick) then return end
    local b,d=intel.owner(map,sq,tick)
    if b and (g.withdraw or intel.access(map,d,r)) then return r end
end

-- Losing the lead can erase the whole slot before the wing is reviewed.
-- An uncommitted reserve or half of a guarded assault is not an ordinary
-- assault. An invalid target, in contrast, is no evidence of danger.
local function unsupported(map,sq,g,op,a,tick,dispatch)
    if g.area then return end
    if not op then
        local w=sq.watch
        if w and w.operation==g.operation and w.board==g.board and w.site
            and (w.role=='reserve' or w.site.cover>=3) and intel.current(map,w.site,tick)
            and gates.attackAllowed(map,tick) and intel.owner(map,sq,tick) then return w.site end
    elseif op.release and a.report.cover>=3 and not roles.leader(map,map.campaign,a.report) then
        local other=a==op.main and op.second or op.main
        local partner=op.paired and op.second and op.second.role=='wing' and actor(map,op,other,tick)
        if not partner then return a.report end
        -- A script-owned group can survive with flyers only. Check actual
        -- ground support at departure and at commitment, not on every sweep.
        if dispatch and (g.final or (a.go and tick>=a.go)) and near(sq.group.position,g,g.reach)
            and (partner.watch.mixed or not groundAt(partner,partner.goal.final and partner.group.position or partner.goal)) then
            return a.report
        end
    end
end

-- Record the actual disposition, not a request for a withdrawal. The
-- partner's subsequent recall must not obscure the first arm's reason.
function ops.refused(map,g,r,tick,retreat)
    if not g or not g.operation or g.area then return end
    local b=life.board(map)
    if not b or b.id~=g.board or (g.withdraw and b.lastRefusal and b.lastRefusal.operation==g.operation) then return end
    local cover=g.checkedCover or (r.revision and r.revision.reinforced)
    b.lastRefusal={operation=g.operation,kind=r.kind,cover=r.cover,observed=cover,at=tick,retreat=retreat,
        cause=g.refusal or (cover and 'cover') or (g.withdraw and 'partner') or 'support'}
end

-- Revoke only our own exact pending native command, never an intervening
-- order by another controller. One check in the existing squad rotation.
function ops.maintain(map,sq,tick)
    local g=sq.goal
    if not g or not (g.operation or g.courier or g.receipt or g.relief or g.recon) then return end
    if g.review and tick<g.review and sq.watch and not danger(sq,g)
        and (sq.orderEpoch or 0)==(map.orderEpoch or 0) and tick<g.untilTick then return end
    g.review=tick+60
    if handedOff(map,sq,g) then return end
    local threat=ops.withdrawal(map,sq,g,tick)
    if threat then return threat end
    if g.operation then
        local op,a,b=assignment(map,sq,g,tick)
        local risk=unsupported(map,sq,g,op,a,tick)
        if risk then return risk end
        if op then
            local _,veto=reviewPath(map,b,op,a,sq,g,tick)
            return veto
        end
    else
        local admitted,veto=intel.authorised(map,sq,g,tick)
        if admitted or veto then return veto end
    end
    sq.goal=nil
    task.stopOwned(map,sq,g,tick,route.ownsMove)
end

-- Drive one arm only on its normal dispatch boundary. Return true when the
-- action for this dispatch was consumed. Otherwise use the existing mover.
function ops.drive(map,sq,goal,tick)
    if handedOff(map,sq,goal) then return true end
    local threat=ops.withdrawal(map,sq,goal,tick)
    if threat then return false,threat end
    local op,a,b=assignment(map,sq,goal,tick)
    local risk=unsupported(map,sq,goal,op,a,tick,true)
    if risk then return false,risk end
    if not op or a.sent then sq.goal=nil; return false end
    local changed,veto=reviewPath(map,b,op,a,sq,goal,tick)
    if changed~=nil then return changed,veto end
    local group=sq.group
    -- Even an instant move cannot be followed by an area order until
    -- the next dispatch. Do not send an arm forward on an expiring promise.
    if tick+60>=min(op.ends,a.report.expires) and not near(group.position,a.report,36) then
        goal.refusal='expired'
        return false,a.report
    end
    if not goal.final then
        if a.role=='reserve' or (a==op.main and not op.release and not op.second) then
            local w=sq.watch
            local d=life.resolve(map,w.base,w.seat)
            if d and relief(b,d,sq,tick) then
                if a.role=='reserve' then op.second,op.closed=nil,true end
                return false
            end
        end
        if team.conditional(op) and (op.link.broken or tick>=op.link.deadline) then
            goal.refusal='signal'
            return withdraw(map,b,op,a,tick)
        end
        local c=life.at(map,goal.x,goal.y)
        -- The rotating dispatcher almost never visits at exactly muster.
        -- Let a waiting lead decide without the late wing, not vice versa.
        if c~=goal.tile or c.passRevision~=goal.revision
            or (tick>op.muster and not op.release and not (a==op.main and a.ready)) then
            if a.report.cover>=3 or a.role=='reserve' then
                goal.refusal=(c~=goal.tile or c.passRevision~=goal.revision) and 'terrain' or 'late'
                return withdraw(map,b,op,a,tick)
            end
            sq.goal=nil; return false
        end
        if not near(group.position,goal,goal.reach) then a.ready=nil; return false end
        if op.link and not a.ready then
            -- Use the actual staging position. The last approach can be
            -- shorter than the waypoint estimate by almost a full chunk.
            local p,r=group.position,a.report
            a.travel=floor(sqrt((p.x-r.x)^2+(p.y-r.y)^2)*5)
        end
        a.ready=true
        local go=releaseTime(map,op,a,tick)
        if go==false or (not go and tick>=op.muster and not op.release) then
            if team.conditional(op) or a.role=='reserve' or a.report.cover>=3 or (a==op.main and op.responseBy) then
                goal.refusal=a.report.cover>=3 and 'support' or 'signal'
                return withdraw(map,b,op,a,tick)
            end
            sq.goal=nil
            return false
        end
        if not go or tick<go then
            goal.holding=true
            task.issue(map,sq,group,{type=defines.command.stop,ticks_to_wait=120,
                distraction=defines.distraction.by_enemy},tick,goal)
            return true
        end
        goal.x,goal.y,goal.reach,goal.final=a.report.x,a.report.y,36,true
        goal.holding,goal.retriedStep=nil,nil
    end
    if not near(group.position,goal,goal.reach) then return false end
    local r=a.report
    -- One actual forward body must be in sight at the last approach. Do not
    -- fire at a replacement, a stale address or an unseen new fortification.
    local eye=groundAt(sq,r)
    local cover=eye and intel.cover(map,r)
    if not eye or (roles.guard(cover)>roles.guard(r.cover) and not ((a.profile=='guard' or a.profile=='breach') and cover<=3)) then
        if eye then intel.obstacle(map,sq,tick,cover,eye) end
        goal.refusal,goal.checkedCover=eye and 'cover' or 'sight',cover
        count(b,'turned')
        return withdraw(map,b,op,a,tick)
    end
    -- These are area assaults, not an extra exact-objective lock alongside
    -- ColonyOrders. The observed building must still be there at dispatch.
    goal.area=true
    local attempt=task.issue(map,sq,group,{type=defines.command.attack_area,destination={x=r.x,y=r.y},
        radius=18,distraction=defines.distraction.by_enemy},tick,goal)
    if attempt then
        a.sent,a.landing=tick,nil
        sq.watch.issued,sq.watch.attempt=tick,attempt
        if a==op.main and op.link and op.link.probe==op.id and op.link.started and not op.link.broken then
            sq.watch.pressure=op.link
        end
        strategy.issued(b,op,a,tick,sq.watch)
        count(b,'sent')
        if a.role=='reserve' then count(b,'committed') end
        task.start(map,sq,group,attempt)
    end
    return true
end

-- A diversion is pointless if another arm advertises the main target
-- before the signal. No restrictions on independent native attacks.
local function supportWindow(op,tick)
    if team.conditional(op) or (op.link and not op.link.broken and (not op.main.go or tick<op.main.go)) then return false end
    return not op.second or op.second.role~='diversion' or op.main.go~=nil
end

-- Authorise a warning once per shortlist or transit, not once per
-- candidate. This is a transient view of at most 16 lessons.
local function knownGuns(map,b,d,tick)
    local guns
    for _,n in ipairs(b.lessons) do
        local gun=intel.flak(n,tick)
        if gun and intel.access(map,d,gun) then
            guns=guns or {}
            guns[#guns+1]=gun
        end
    end
    return guns
end

-- A flight may support the same contact only from an eligible origin. It
-- still has to win normal target screening, evolution, points and flight cap.
function ops.airAdvice(map,source,tick,size)
    local b=life.board(map)
    local d=b and life.source(map,source)
    if not d then return end
    local target,quiet,other
    for _,op in ipairs(b.operations) do
        local r=op.main.report
        if intel.access(map,d,r) and valid(map,op,tick) then
            if not supportWindow(op,tick) then
                -- Suppress premature independent targeting too, not just
                -- the escort bonus. Only a seat with the report coordinates.
                if not quiet then quiet=r.tile else other=r.tile end
            elseif not target and not op.air and tick<op.muster+600 then target=op end
        end
    end
    local weight=4
    if target and size and b.lessons[1] then
        local bias=intel.bias(map,b,d,target.main.report,true,size,tick)
        weight=bias<=-12 and 0 or min(6,max(1,weight+bias))
    end
    return {board=b,op=target,map=map,weight=weight,quiet=quiet,other=other,guns=knownGuns(map,b,d,tick)}
end

-- A witnessed firing position, not knowledge of turret range or a native
-- flight path. Only the segment in front of this flight can cross it.
local function crosses(x,y,tx,ty,gx,gy)
    local dx,dy=tx-x,ty-y
    local px,py=gx-x,gy-y
    local along=px*dx+py*dy
    local length=dx*dx+dy*dy
    return along>0 and along<length and (px*dy-py*dx)^2<=48^2*length
end

function ops.airScore(advice,c,fromX,fromY)
    if not advice then return 1 end
    if c==advice.quiet or c==advice.other then return 0 end
    -- Nearby flak still screens the target. An expensive approach merely
    -- changes the ranking; it cannot cancel authority or an escort slot.
    local risk,crossing=1,1
    if advice.guns then
        local x,y=c.x+16,c.y+16
        for _,n in ipairs(advice.guns) do
            local gx,gy=n.aaX or n.x,n.aaY or n.y
            if (gx-x)^2+(gy-y)^2<=96^2 then
                if not n.gain then return 0 end
                risk=0.5
            elseif fromX and crosses(fromX,fromY,x,y,gx,gy) then
                crossing=min(crossing,n.gain and 0.75 or 0.35)
            end
        end
    end
    if advice.op and advice.op.main.report.tile==c then
        local weight=(advice.weight or 4)*risk
        return weight*crossing,weight>1 and advice.op or nil
    end
    return min(risk,crossing)
end

-- Use the same two-leg test for the eight existing shore candidates and
-- for a detour. The waypoint itself belongs to neither open segment.
function ops.airClear(guns,x,y,px,py,tx,ty)
    for _,n in ipairs(guns) do
        local a,b=n.aaX or n.x,n.aaY or n.y
        if (a-px)^2+(b-py)^2<=48^2 or crosses(x,y,px,py,a,b) or crosses(px,py,tx,ty,a,b) then return false end
    end
    return true
end

-- A single dogleg around the nearest reported battery. At most two
-- alternatives, both segments checked against the same reports. No new
-- search for targets, generation of terrain or extension of the strike.
function ops.airBypass(advice,origin,tx,ty,range)
    local guns=advice and advice.guns
    if not guns then return end
    local x,y=origin.x,origin.y
    local gx,gy,nearest
    for _,n in ipairs(guns) do
        local a,b=n.aaX or n.x,n.aaY or n.y
        if not n.gain and crosses(x,y,tx,ty,a,b) then
            local dist=(a-x)^2+(b-y)^2
            if not nearest or dist<nearest then gx,gy,nearest=a,b,dist end
        end
    end
    if not nearest or nearest<=48^2 then return end
    local dx,dy=tx-x,ty-y
    local length=sqrt(dx*dx+dy*dy)
    local limit=min(range,length*1.25,length+120)
    local bestX,bestY
    for side=-1,1,2 do
        local px,py=floor(gx-side*72*dy/length),floor(gy+side*72*dx/length)
        local cost=sqrt((px-x)^2+(py-y)^2)+sqrt((px-tx)^2+(py-ty)^2)
        if cost<limit and ops.airClear(guns,x,y,px,py,tx,ty)
            and advice.map.surface.is_chunk_generated({floor(px/32),floor(py/32)}) then
            bestX,bestY,limit=px,py,cost
        end
    end
    return bestX,bestY
end

-- A survey or a flight home does not bid for a target or an escort.
function ops.transit(map,sq,dest,tick,range)
    if not sq.watch or not map.campaign or not map.campaign.lessons[1] then return end
    local b,d=intel.owner(map,sq,tick)
    if not b then return end
    local guns=knownGuns(map,b,d,tick)
    if guns then return ops.airBypass({map=map,guns=guns},sq.group.position,dest.x,dest.y,range) end
end

function ops.airborne(map,sq,chunk,tick,escort)
    local b,d=intel.owner(map,sq,tick)
    if not b then return end
    local w=sq.watch
    if w.leg then intel.nextLeg(sq,w,tick) end
    w.aim={x=chunk.x+16,y=chunk.y+16}
    w.site,w.leg,w.lost=nil,tick,nil
    if sq.flightOrder and (sq.flightOrder.viaX or sq.flightOrder.changedShore) then count(b,'airBypasses') end
    if not escort then return end
    for _,op in ipairs(b.operations) do
        local r=op.main.report
        if op==escort and not op.air and supportWindow(op,tick) and tick<op.muster+600 and r.tile==chunk
            and intel.access(map,d,r) and valid(map,op,tick) then
            op.air=sq.groupNumber
            w.site,w.assigned=r,tick
            count(b,'escorts'); return true
        end
    end
end

-- Only a normal, independently funded flight to a C-selected shore site
-- may substitute a survey for its attack. No extra sorties or target search.
function ops.survey(map,sq,entry,tick)
    if not entry.shore or not sq.watch then return end
    local b,d=intel.owner(map,sq,tick)
    if not b or (d.surveyAfter or 0)>tick or d.recovery>tick then return end
    local p={x=entry.chunk.x+16,y=entry.chunk.y+16}
    for _,r in ipairs(b.reports) do
        if near(r,p,96) and intel.access(map,d,r) and intel.current(map,r,tick) then return end
    end
    return p,d,b
end

-- After recovery, a local champion can rejoin a live front. No independent
-- summoning or extra orders. A flying boss cannot prove a ground route.
function ops.rally(map,record,tick)
    local b=life.board(map)
    if not b or not record.home or not gates.attackAllowed(map,tick) then return end
    local d=life.source(map,life.at(map,record.home.x,record.home.y))
    if not d then return end
    for _,op in ipairs(b.operations) do
        local r=op.main.report
        if supportWindow(op,tick) and near(record.entity.position,r,320) and intel.access(map,d,r)
            and not intel.blocked(map,b,d,r,tick) and valid(map,op,tick) then
            count(b,'rallies')
            return {x=r.x,y=r.y}
        end
    end
end

-- Copy only scalar counters for the existing getAILearning interface. The
-- command is observational: don't retire slots or warm a route cache here.
function ops.snapshot(map,tick)
    local b=life.board(map)
    if not b then return end
    local data={epoch=b.id, pacing=pace.enabled(), longest=b.longest,
        lastRole=b.lastRole, lastProfile=b.lastProfile, quiet=b.contact and tick-b.contact,
        pending=0, fresh=0, experience=0}
    for key,n in pairs(b.stats) do data[key]=n end
    for key,n in pairs(b.economy) do data[key]=n end
    strategy.snapshot(map,b,tick,data)
    data.stock=(data.income or 0)-(data.spent or 0)-(data.lost or 0)
    data.nextWindow=b.nextWindow and max(0,b.nextWindow-tick) or nil
    for _,op in ipairs(b.operations) do
        if tick < op.ends then data.pending=data.pending+1 end
    end
    for _,r in ipairs(b.reports) do
        if intel.current(map,r,tick) and life.resolve(map,r.base,r.seat) then data.fresh=data.fresh+1 end
    end
    for _,n in ipairs(b.lessons) do
        if tick<n.untilTick then data.experience=data.experience+1 end
    end
    return data
end

local function label(key) return {'rampant-colony.'..key} end
local function site(kind)
    if roles.power(kind) then return label('site-power') end
    if roles.priority(kind)>=3 then return label('site-'..kind) end
    return label('site-turret')
end
local function guns(n) return type(n)=='number' and n>=24 and '24+' or n end

function ops.report(map,lines,tick)
    local s=ops.snapshot(map,tick)
    if not s then return end
    lines[#lines+1]={'rampant-colony.contacts',s.reports or 0,s.airReports or 0,s.intercepted or 0,
        s.shared or 0,s.fresh,s.experience,s.repulses or 0,s.gains or 0,s.costly or 0}
    lines[#lines+1]={'rampant-colony.stores',s.income or 0,s.spent or 0,s.lost or 0,s.aid or 0,
        s.successions or 0,s.repairs or 0,s.expansions or 0,s.settlers or 0,s.stock,s.offshoots or 0,s.heartsLost or 0}
    lines[#lines+1]={'rampant-colony.forces',s.main or 0,s.wing or 0,s.diversion or 0,s.reserve or 0,
        s.committed or 0,s.escorts or 0,s.cancelled or 0,s.turned or 0,s.sent or 0,s.surveys or 0,s.blocked or 0,
        s.offers or 0,s.keptLocal or 0}
    lines[#lines+1]={'rampant-colony.tempo',s.natural or 0,s.wouldDefer or 0,s.paced or 0,s.deferred or 0,
        s.saving or 0,s.noReport or 0,s.quiet or '—',s.longest or '—',s.arrivals and floor(s.lead/s.arrivals) or '—'}
    if s.planId then
        lines[#lines+1]={'rampant-colony.campaign',s.planId,{'rampant-colony.plan-'..s.planPhase},
            s.planRounds,s.planGains,s.planSetbacks,s.patrols or 0,s.pivots or 0}
    end
    if s.linked or s.allied or s.counters then
        lines[#lines+1]={'rampant-colony.fronts',s.linked or 0,s.timed or 0,s.pressure or 0,
            s.openings or 0,s.withheld or 0,s.allied or 0,s.counters or 0}
    end
    if s.held or s.sieges or s.elected or s.silent or s.handovers or s.outposts then
        lines[#lines+1]={'rampant-colony.effort',s.sieges or 0,s.elected or 0,s.held or 0,s.silent or 0,
            s.handovers or 0,s.outposts or 0}
    end
    local hit,stop=map.campaign.lastTaken,map.campaign.lastRefusal
    if hit then
        lines[#lines+1]={'rampant-colony.taken',hit.operation,site(hit.kind),guns(hit.cover),
            label(hit.air and 'seen-air' or 'seen-ground'),hit.seen,label('basis-'..(hit.basis or 'unknown')),
            hit.issued,hit.hit,hit.lost or '—',hit.size}
    end
    if stop then
        local why=stop.cause=='cover' and {'rampant-colony.veto-cover',guns(stop.cover),guns(stop.observed)}
            or label('veto-'..stop.cause)
        lines[#lines+1]={'rampant-colony.refused',stop.operation,site(stop.kind),stop.at,why,
            label(stop.retreat and 'ordered-retreat' or 'ending-sortie')}
    end
end

return ops

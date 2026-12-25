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
local C = require('Constants')
local near, count = intel.near, life.count
local min, max, floor, sqrt = math.min, math.max, math.floor, math.sqrt

local function actor(map,op,a,tick)
    local sq = a and map.universe.groupNumberToSquad[a.group]
    local w = sq and sq.watch
    local g=sq and sq.goal
    if not w or w.operation~=op.id or w.board~=op.board or w.site~=a.report or w.role~=a.role
        or sq.retreated or sq.flight or sq.merged or (sq.disbandTick and sq.disbandTick<=tick)
        or not g or g.operation~=op.id or g.board~=op.board or (g.commandAttempt and g.commandAttempt~=sq.commandAttempt)
        or (not g.final and (not g.tile or g.tile~=life.at(map,g.x,g.y) or g.tile.passRevision~=g.revision)) then return end
    local b,d = intel.owner(map,sq,tick)
    if not b or not intel.access(map,d,a.report) then return end
    if a.sent or (g.commandAttempt and sq.group.state~=defines.group_state.finished) then
        if not task.groundOrder(sq,g,route.ownsMove) then return end
    end
    return sq
end

local function valid(map,op,tick)
    return tick < op.ends and intel.current(map,op.main.report,tick) and actor(map,op,op.main,tick)
end

local function release(b,op,tick)
    strategy.release(b,op,tick)
    op.main.report.pinned = nil
    if op.second then op.second.report.pinned = nil end
    if not op.main.sent then count(b,'cancelled') end
end

-- Only two slots. Called by the existing slow sweep and before new work.
function ops.clean(map,tick)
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
            op.second=nil
            op.closed=true -- never replace a lost wing by drafting another group
        end
    end
    strategy.update(map,b,tick)
end

function ops.prioritySource(map,chunk,pool,tick,held)
    return team.origin(map,chunk,pool,tick,held,valid)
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

local staging
local function selectReport(map,b,d,sq,profile,tick,apart)
    local origin = sq.group.position
    local reserve=not apart and life.saving(b,d,tick,3)
    local best, highest, commander, goal, travel
    for _,r in ipairs(b.reports) do
        if not r.pinned and r.expires-tick >= 1800 and not near(origin,r,80) and near(origin,r,640)
            and (not apart or (apart.force == r.force and r.cover < 3 and not near(apart,r,192)))
            and not occupied(b,r) and intel.access(map,d,r) and intel.current(map,r,tick)
            and not intel.blocked(map,b,d,r,tick) and intel.foothold(map,b,d,r,tick) then
            local dist = sqrt((origin.x-r.x)^2+(origin.y-r.y)^2)
            local leader = roles.leader(map,b,r)
            local bias = intel.bias(map,b,d,r,false,sq.startSize,tick,profile)
            local value = roles.value(profile,r,dist,leader) + bias - floor((tick-r.seen)/3600)
            -- Air can report an object but never certify a land corridor.
            if r.air then value = value-3 end
            local preference=strategy.score(b,d,r,tick)
            local viable=value>0 and bias> -12 and preference and (not reserve or preference>0)
            if viable and not apart then value=value+preference end
            if viable and (not highest or value > highest
                or (value == highest and r.number < best.number)) then
                local g,eta=staging(map,sq,r,profile,apart and 'diversion' or 'main')
                if g then best,highest,commander,goal,travel = r,value,leader,g,eta end
            end
        end
    end
    return best,commander,goal,travel
end

-- Two local staging candidates, no pathfinder or terrain search. The native
-- mover still owns step refusal and its one retry. A missing route is not a
-- combat outcome. Aim the mobile arm wide and keep screens behind the line.
staging = function(map,sq,r,profile,role)
    local origin=sq.group.position
    local dx,dy=r.x-origin.x,r.y-origin.y
    local distance=sqrt(dx*dx+dy*dy)
    if distance < 80 then return end
    dx,dy=dx/distance,dy/distance
    local back=min(distance*0.52,role=='reserve' and 144 or 96)
    local side=profile=='flank' and 80 or role=='reserve' and 12 or 40
    if role~='main' then side=-side end
    for i=1,2 do
        local x,y=r.x-back*dx+side*dy,r.y-back*dy-side*dx
        local c=life.at(map,x,y)
        if c and c.terrainPass and c.terrainPass ~= C.CHUNK_IMPASSABLE then
            return {kind='campaign',x=x,y=y,reach=28,tile=c,revision=c.passRevision},floor(sqrt(back*back+side*side)*5)
        end
        side=0
    end
end

local function enlist(b,op,sq,r,profile,role,goal,travel,tick)
    local a = {group=sq.groupNumber,report=r,profile=profile,role=role,travel=travel,
        base=sq.watch.base,seat=sq.watch.seat}
    if role=='main' then op.main=a else op.second=a end
    r.pinned=op.id
    goal.operation,goal.board,goal.untilTick=op.id,b.id,op.ends
    local w=sq.watch
    w.role,w.operation,w.site,w.assigned=role,op.id,r,tick
    w.size,w.profile=sq.startSize,profile
    w.initialLosses=(sq.losses or 0)-(sq.otherLosses or 0)
    sq.goal,sq.campaignAssigned=goal,true
    count(b,role)
    b.lastRole,b.lastProfile=role,profile
end

local function offerWing(map,b,d,sq,profile,tick)
    for _,op in ipairs(b.operations) do
        local r=op.main.report
        if not op.closed and not op.second and not op.release and tick < op.joinUntil
            and intel.access(map,d,r) and d.stock >= 1 and near(sq.group.position,r,640)
            and not intel.blocked(map,b,d,r,tick) and intel.foothold(map,b,d,r,tick)
            and intel.bias(map,b,d,r,false,sq.startSize,tick,profile)>-12 then
            -- A bastion needs two attacking arms. A reserve that waits for
            -- contact cannot also be the arm required to permit that contact.
            local role,goal,travel='wing'
            if r.cover < 3 then
                if profile=='screen' or profile=='guard' or profile=='hold' then
                    if not op.link or op.link.probe~=op.id then role='reserve' end
                elseif not op.link and (profile=='flank' or profile=='rush') and not op.air and not roles.leader(map,b,r) then
                    local other,_,g,eta=selectReport(map,b,d,sq,profile,tick,r)
                    if other then r,role,goal,travel=other,'diversion',g,eta end
                end
            end
            if not goal then goal,travel=staging(map,sq,r,profile,role) end
            if goal and life.spend(b,d,1) then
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
    local bodies,profile
    if d.alarmUntil and tick<d.alarmUntil and tick>=(b.guardUntil or 0) and d.answered~=d.alarmUntil then
        bodies,profile=roles.muster(sq,sq.group.members)
        if bodies<6 or relief(b,d,sq,tick) then return end
    end
    local call=b.distress
    if call and call.seat~=d.id and tick<call.expires and tick>=call.at+90 and tick>=(b.guardUntil or 0)
        and d.recovery<=tick then
        local hurt=life.resolve(map,call.base,call.seat)
        if hurt and hurt.alarmUntil==call.expires and life.link(map,d,hurt) then
            if not bodies then bodies,profile=roles.muster(sq,sq.group.members) end
            if bodies<6 then return end
            if relief(b,hurt,sq,tick,hurt.base) then count(b,'allied'); return end
        end
    end
    if map.universe.colonySurface==map.surface.index or #b.reports==0 then return end
    if d.recovery > tick or d.stock < 1 then count(b,'saving'); return end
    ops.clean(map,tick)
    if not bodies then bodies,profile=roles.muster(sq,sq.group.members) end
    if bodies<6 then return end
    if not life.saving(b,d,tick,1) and offerWing(map,b,d,sq,profile,tick) then return end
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
        if roles.member(sq,members[i],false) and near(members[i].position,point,60) then return true end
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
        if main.report.cover>=3 and not (paired and second.role=='wing')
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
    if g.commandAttempt and sq.group.state~=defines.group_state.finished and not task.groundOrder(sq,g,route.ownsMove) then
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
    local other=actor(map,op,partner,tick)
    if other then other.goal.withdraw=true end
    return false,true
end

local function pendingWithdrawal(map,sq,g,tick)
    return g.withdraw and tick<g.untilTick and sq.watch and sq.watch.operation==g.operation
        and sq.watch.board==g.board and intel.owner(map,sq,tick) and gates.attackAllowed(map,tick)
end

-- Revoke only our own exact pending native command, never an intervening
-- order by another controller. One check in the existing squad rotation.
function ops.maintain(map,sq,tick)
    local g=sq.goal
    if not g or not (g.operation or g.courier or g.receipt or g.relief or g.recon) or (g.review and tick<g.review) then return end
    g.review=tick+60
    if handedOff(map,sq,g) or pendingWithdrawal(map,sq,g,tick) then return end
    if g.operation then
        if assignment(map,sq,g,tick) then return end
    elseif intel.authorised(map,sq,g,tick) then return end
    sq.goal=nil
    task.stopOwned(map,sq,g,tick,route.ownsMove)
end

-- Drive one arm only on its normal dispatch boundary. Return true when the
-- action for this dispatch was consumed. Otherwise use the existing mover.
function ops.drive(map,sq,goal,tick)
    if handedOff(map,sq,goal) then return true end
    if pendingWithdrawal(map,sq,goal,tick) then return false,true end
    local op,a,b=assignment(map,sq,goal,tick)
    if not op or a.sent then sq.goal=nil; return false end
    local group=sq.group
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
            return withdraw(map,b,op,a,tick)
        end
        local c=life.at(map,goal.x,goal.y)
        -- The rotating dispatcher almost never visits at exactly muster.
        -- Let a waiting lead decide without the late wing, not vice versa.
        if c~=goal.tile or c.passRevision~=goal.revision
            or (tick>op.muster and not op.release and not (a==op.main and a.ready)) then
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
            if team.conditional(op) then return withdraw(map,b,op,a,tick) end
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
    if a==op.main and a.report.cover>=3 and not roles.leader(map,b,a.report)
        and not (op.second and op.paired and op.second.role=='wing' and actor(map,op,op.second,tick)) then
        sq.goal=nil; return false
    end
    if not near(group.position,goal,goal.reach) then return false end
    local r=a.report
    -- One actual forward body must be in sight at the last approach. Do not
    -- fire at a replacement, a stale address or an unseen new fortification.
    local eye=groundAt(sq,r)
    local cover=eye and intel.cover(map,r)
    if not eye or (cover>r.cover and not ((a.profile=='guard' or a.profile=='breach') and cover<=3)) then
        if eye then intel.obstacle(map,sq,tick,cover) end
        sq.goal=nil; count(b,'turned'); return false
    end
    -- These are area assaults, not an extra exact-objective lock alongside
    -- ColonyOrders. The observed building must still be there at dispatch.
    goal.area=true
    local attempt=task.issue(map,sq,group,{type=defines.command.attack_area,destination={x=r.x,y=r.y},
        radius=18,distraction=defines.distraction.by_enemy},tick,goal)
    if attempt then
        a.sent=tick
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
    return {board=b,seat=d,op=target,tick=tick,map=map,weight=weight,quiet=quiet,other=other}
end

function ops.airScore(advice,c)
    if not advice then return 1 end
    if c==advice.quiet or c==advice.other then return 0 end
    -- Up to 15 candidates per selection. Don't allocate a position per
    -- candidate, or walk an empty history. A failed strike under flak
    -- overrides escort priority. A costly success is caution, not a ban.
    local lessons,risk=advice.board.lessons,1
    if lessons[1] then
        local x,y=c.x+16,c.y+16
        for _,n in ipairs(lessons) do
            if n.aa and advice.tick<n.retry then
                local dx,dy=(n.aaX or n.x)-x,(n.aaY or n.y)-y
                if dx*dx+dy*dy<=96*96 and intel.access(advice.map,advice.seat,n) then
                    if not n.gain then return 0 end
                    risk=min(risk,0.5)
                end
            end
        end
    end
    if advice.op and advice.op.main.report.tile==c then
        local weight=(advice.weight or 4)*risk
        if weight<=1 then return weight end
        return weight,advice.op
    end
    return risk
end

function ops.airborne(map,sq,chunk,tick,escort)
    local b,d=intel.owner(map,sq,tick)
    if not b then return end
    local w=sq.watch
    if w.leg then intel.nextLeg(sq,w,tick) end
    w.aim={x=chunk.x+16,y=chunk.y+16}
    w.site,w.leg,w.lost=nil,tick,nil
    if not escort then return end
    for _,op in ipairs(b.operations) do
        local r=op.main.report
        if op==escort and not op.air and supportWindow(op,tick) and tick<op.muster+600 and r.tile==chunk
            and intel.access(map,d,r) and valid(map,op,tick) then
            op.air=sq.groupNumber
            w.site,w.assigned=r,tick
            count(b,'escorts'); break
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
    if not b or not gates.attackAllowed(map,tick) then return end
    for _,op in ipairs(b.operations) do
        local r=op.main.report
        if supportWindow(op,tick) and valid(map,op,tick) and near(record.entity.position,r,320) then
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

function ops.report(map,lines,tick)
    local s=ops.snapshot(map,tick)
    if not s then return end
    lines[#lines+1]={'rampant-colony.contacts',s.reports or 0,s.airReports or 0,s.intercepted or 0,
        s.shared or 0,s.fresh,s.experience,s.repulses or 0,s.gains or 0,s.costly or 0}
    lines[#lines+1]={'rampant-colony.stores',s.income or 0,s.spent or 0,s.lost or 0,s.aid or 0,
        s.successions or 0,s.repairs or 0,s.expansions or 0,s.settlers or 0,s.stock,s.offshoots or 0,s.heartsLost or 0}
    lines[#lines+1]={'rampant-colony.forces',s.main or 0,s.wing or 0,s.diversion or 0,s.reserve or 0,
        s.committed or 0,s.escorts or 0,s.cancelled or 0,s.turned or 0,s.sent or 0,s.surveys or 0,s.blocked or 0}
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
end

return ops

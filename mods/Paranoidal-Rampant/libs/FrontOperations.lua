-- Heavy operations borrow the next assignment of an already paid group.
-- Two operations per map, at most two ground groups each; no second roster,
-- recruitment loop, points debit, retained queue or extra command issuer.
local ops = {}
local life = require('ColonyLife')
local roles = require('FrontRoles')
local intel = require('FrontIntel')
local pace = require('FrontPace')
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
    if not w or w.operation~=op.id or w.board~=op.board or sq.retreated or sq.flight or sq.merged
        or not g or g.operation~=op.id or g.board~=op.board or (g.commandAttempt and g.commandAttempt~=sq.commandAttempt)
        or (not g.final and (g.tile~=life.at(map,g.x,g.y) or g.tile.passRevision~=g.revision)) then return end
    local b,d = intel.owner(map,sq,tick)
    if b and intel.access(map,d,a.report) then return sq end
end

local function valid(map,op,tick)
    return tick < op.ends and intel.current(map,op.main.report,tick) and actor(map,op,op.main,tick)
end

local function release(b,op)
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
            release(b,op)
            table.remove(b.operations,i)
        elseif op.second and not op.second.sent and (not actor(map,op,op.second,tick)
            or not intel.current(map,op.second.report,tick)) then
            if op.second.report ~= op.main.report then op.second.report.pinned=nil end
            op.second=nil
            op.closed=true -- never replace a lost wing by drafting another group
        end
    end
end

local function selectReport(map,b,d,sq,profile,tick,apart)
    local origin = sq.group.position
    local best, highest, commander
    for _,r in ipairs(b.reports) do
        if not r.pinned and r.expires-tick >= 1800 and not near(origin,r,80) and near(origin,r,640)
            and intel.access(map,d,r) and intel.current(map,r,tick) and not intel.blocked(map,b,d,r,tick)
            and intel.foothold(map,b,d,r,tick)
            and (not apart or (apart.force == r.force and not near(apart,r,192))) then
            local dist = sqrt((origin.x-r.x)^2+(origin.y-r.y)^2)
            local leader = roles.leader(map,b,r)
            local bias = intel.bias(map,b,d,r,false,sq.startSize,tick,profile)
            local value = roles.value(profile,r,dist,leader) + bias - floor((tick-r.seen)/3600)
            -- Air can report an object but never certify a land corridor.
            if r.air then value = value-3 end
            if value > 0 and bias > -12 and (not highest or value > highest
                or (value == highest and r.number < best.number)) then
                best,highest,commander = r,value,leader
            end
        end
    end
    return best,commander
end

-- Two local staging candidates, no pathfinder or terrain search. The native
-- mover still owns step refusal and its one retry. A missing route is not a
-- combat outcome. Aim the mobile arm wide and keep screens behind the line.
local function staging(map,sq,r,profile,role)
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
    local a = {group=sq.groupNumber,report=r,profile=profile,role=role,travel=travel}
    if role=='main' then op.main=a else op.second=a end
    r.pinned=op.id
    goal.operation,goal.board,goal.untilTick=op.id,b.id,op.ends
    local w=sq.watch
    w.role,w.operation,w.site,w.assigned=role,op.id,r,tick
    w.size,w.profile=sq.startSize,profile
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
            local role='wing'
            if profile=='screen' or profile=='guard' or profile=='hold' then role='reserve'
            elseif profile=='flank' or profile=='rush' then
                local other=selectReport(map,b,d,sq,profile,tick,r)
                if other then r,role=other,'diversion' end
            end
            local goal,travel=staging(map,sq,r,profile,role)
            if goal and life.spend(b,d,1) then
                enlist(b,op,sq,r,profile,role,goal,travel,tick)
                return true
            end
        end
    end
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
    if not b or #b.reports==0 or map.universe.colonySurface==map.surface.index or not gates.attackAllowed(map,tick) then return end
    if d.recovery > tick or d.stock < 1 then count(b,'saving'); return end
    ops.clean(map,tick)
    local bodies,profile=roles.muster(sq,sq.group.members)
    if bodies<6 then return end
    if offerWing(map,b,d,sq,profile,tick) then return end
    if #b.operations>=2 or (d.ready and d.ready>tick) then return end
    if d.stock<3 then count(b,'saving'); return end
    local r,leader=selectReport(map,b,d,sq,profile,tick)
    if not r then count(b,'noReport'); return end
    for _,other in ipairs(b.operations) do
        if near(r,other.main.report,160) then return end
    end
    local goal,travel=staging(map,sq,r,profile,'main')
    if not goal or not pace.allow(map,b,tick) then return end
    if not life.spend(b,d,3) then return end
    local wait=profile=='rush' and 600 or profile=='guard' and 1800 or 1200
    if leader then wait=600; count(b,leader) end
    d.ready=tick+wait*2
    b.nextId=b.nextId+1
    local op={id=b.nextId,board=b.id,started=tick,joinUntil=tick+wait,
        muster=tick+wait+3000,ends=min(tick+9000,r.expires),leader=leader}
    enlist(b,op,sq,r,profile,'main',goal,travel,tick)
    b.operations[#b.operations+1]=op
    pace.start(map,b,tick)
end

local function assignment(map,sq,goal,tick)
    local b=life.board(map)
    if not b or b.id~=goal.board or not gates.attackAllowed(map,tick) then return end
    for _,op in ipairs(b.operations) do
        if op.id==goal.operation and valid(map,op,tick) then
            local a=op.main.group==sq.groupNumber and op.main or op.second
            if a and a.group==sq.groupNumber and actor(map,op,a,tick)==sq and intel.current(map,a.report,tick) then
                return op,a,b
            end
        end
    end
end

local function releaseTime(map,op,a,tick)
    local main,second=op.main,op.second
    if not op.release then
        local partner=second and second.ready and actor(map,op,second,tick)
        local paired=partner and near(partner.group.position,partner.goal,partner.goal.reach)
            and intel.current(map,second.report,tick)
        local lead=main.ready and actor(map,op,main,tick)
        if not lead or not near(lead.group.position,lead.goal,lead.goal.reach)
            or (not paired and tick < (second and op.muster or op.joinUntil)) then return end
        -- A guarded site requires the promised second arm or a leader still
        -- present. Expired intelligence is checked separately, even in combat.
        if main.report.cover>=3 and not (paired and second.role=='wing')
            and not roles.leader(map,map.campaign,main.report) then return end
        op.release=tick
        op.paired=not not paired
        main.go=tick
        if paired then
            if second.role=='diversion' then
                second.go=tick
                main.go=tick+max(120,second.travel-main.travel+300)
            elseif second.role=='wing' then
                local arrival=tick+max(main.travel,second.travel)
                main.go,second.go=arrival-main.travel,arrival-second.travel
            end
        end
    end
    if a==second and not op.paired then return false end
    if a.role=='reserve' then
        local lead=actor(map,op,main,tick)
        if not lead or tick>op.release+2400 then return false end
        return main.sent and lead.watch.contact and lead.watch.contact>=main.sent and tick or nil
    end
    return a.go
end

-- Revoke only our own exact pending native command, never an intervening
-- order by another controller. One check in the existing squad rotation.
function ops.maintain(map,sq,tick)
    local g=sq.goal
    if not g or not (g.operation or g.courier or g.receipt) or (g.review and tick<g.review) then return end
    g.review=tick+60
    if g.operation then
        if assignment(map,sq,g,tick) then return end
    elseif intel.authorised(map,sq,g,tick) then return end
    sq.goal=nil
    if not g.commandAttempt or sq.commandAttempt~=g.commandAttempt or not task.owns(map,sq,sq.group)
        or not sq.group.is_script_driven or sq.group.force.name~='enemy' then return end
    local cmd=sq.group.command
    if not cmd then return end
    if g.area then
        if cmd.type~=defines.command.attack_area or cmd.radius~=18 or cmd.distraction~=defines.distraction.by_enemy
            or not cmd.destination or cmd.destination.x~=g.x or cmd.destination.y~=g.y then return end
    elseif g.holding then
        if cmd.type~=defines.command.stop or cmd.ticks_to_wait~=120 or cmd.distraction~=defines.distraction.by_enemy then return end
    elseif not route.ownsMove(cmd,g) then return end
    task.issue(map,sq,sq.group,{type=defines.command.stop,ticks_to_wait=1,
        distraction=defines.distraction.none},tick,nil,true)
end

-- Drive one arm only on its normal dispatch boundary. Return true when the
-- action for this dispatch was consumed. Otherwise use the existing mover.
function ops.drive(map,sq,goal,tick)
    local op,a,b=assignment(map,sq,goal,tick)
    if not op or a.sent then sq.goal=nil; return false end
    local group=sq.group
    if not goal.final then
        local c=life.at(map,goal.x,goal.y)
        if c~=goal.tile or c.passRevision~=goal.revision or tick>op.muster and not op.release then
            sq.goal=nil; return false
        end
        if not near(group.position,goal,goal.reach) then a.ready=nil; return false end
        a.ready=true
        local go=releaseTime(map,op,a,tick)
        if go==false or (not go and tick>=op.muster and not op.release) then sq.goal=nil; return false end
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
    local members,eye=group.members
    for i=1,min(#members,12) do
        if roles.member(sq,members[i],false) and near(members[i].position,r,60) then eye=true; break end
    end
    local cover=eye and intel.cover(map,r)
    if not eye or (cover>r.cover and not ((a.profile=='guard' or a.profile=='breach') and cover<=3)) then
        if eye then intel.obstacle(map,sq,tick,cover) end
        sq.goal=nil; count(b,'turned'); return false
    end
    -- These are area assaults, not an extra exact-objective lock alongside
    -- ColonyOrders. The observed building must still be there at dispatch.
    a.sent,goal.area=tick,true
    local attempt=task.issue(map,sq,group,{type=defines.command.attack_area,destination={x=r.x,y=r.y},
        radius=18,distraction=defines.distraction.by_enemy},tick,goal)
    if attempt then
        sq.watch.issued,sq.watch.attempt=tick,attempt
        count(b,'sent')
        if a.role=='reserve' then count(b,'committed') end
        task.start(map,sq,group,attempt)
    end
    return true
end

-- A flight may support the same contact only from an eligible origin. It
-- still has to win normal target screening, evolution, points and flight cap.
function ops.airAdvice(map,source,tick)
    local b=life.board(map)
    local d=b and life.source(map,source)
    if not d then return end
    local target
    for _,op in ipairs(b.operations) do
        local r=op.main.report
        if not op.air and tick < op.muster+600 and intel.access(map,d,r) and valid(map,op,tick) then
            target=op; break
        end
    end
    return {board=b,seat=d,op=target,tick=tick,map=map}
end

function ops.airScore(advice,c)
    if not advice then return 1 end
    -- Up to 15 candidates per selection. Don't allocate a position per
    -- candidate, or walk an empty history. A live flak zone still wins
    -- over escort priority, including exactly on the 96-tile boundary.
    local lessons=advice.board.lessons
    if lessons[1] then
        local x,y=c.x+16,c.y+16
        for _,n in ipairs(lessons) do
            if n.aa and advice.tick<n.retry then
                local dx,dy=n.x-x,n.y-y
                if dx*dx+dy*dy<=96*96 and intel.access(advice.map,advice.seat,n) then return 0 end
            end
        end
    end
    if advice.op and advice.op.main.report.tile==c then return 4,advice.op end
    return 1
end

function ops.airborne(map,sq,chunk,tick,escort)
    local b,d=intel.owner(map,sq,tick)
    if not b then return end
    local w=sq.watch
    w.aim={x=chunk.x+16,y=chunk.y+16}
    w.site,w.leg,w.lost=nil,tick,nil
    if not w.packet then w.seen=nil end
    if not escort then return end
    for _,op in ipairs(b.operations) do
        local r=op.main.report
        if op==escort and not op.air and tick<op.muster+600 and r.tile==chunk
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
        if valid(map,op,tick) and near(record.entity.position,r,320) then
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
end

return ops

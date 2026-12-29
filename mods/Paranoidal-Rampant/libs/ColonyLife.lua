-- Heavy / Colony Orders. A base is the smallest political unit. Development
-- pays for optional preparation, NEVER for forming, healing or spawning units.
-- No outstanding promises: adjacent aid and purchases settle in one Lua call.
local life = {}
local live = require('ChunkQueue').isLive
local owner = require('ChunkPropertyUtils').getChunkBase
local route = require('ColonyRoute')
local C = require('Constants')
local min, max, floor = math.min, math.max, math.floor
local PERIOD, RECOVERY = 1200, 7200
local sides = {{32,0}, {0,32}, {-32,0}, {0,-32}}

function life.enabled(map)
    local u = map.universe
    return u.colonyOrders and u.colonyMind and u.NEW_ENEMIES and u.heavyAI ~= false and not u.classicAI
        and not map.indexing and not map.suspended and map.surface.valid and u.maps[map.surface.index] == map
end

-- Never retain the old mission board in a squad. Serials also distinguish
-- a remapped surface with the same index and a doctrine switched off and on.
function life.board(map, create)
    if not life.enabled(map) then return end
    local u, b = map.universe, map.campaign
    if b and b.generation == map.baseGeneration and b.epoch == u.colonyEpoch
        and b.order == map.orderEpoch and b.diplomacy == u.frontRevision then return b end
    if create then
        -- A truce or a diplomatic change cancels orders, not the physical
        -- stores. Keep their ledger in the same scope as the stock itself.
        local economy = b and b.generation == map.baseGeneration and b.epoch == u.colonyEpoch and b.economy
        u.campaignSerial = (u.campaignSerial or 0) + 1
        b = {id=u.campaignSerial, generation=map.baseGeneration, epoch=u.colonyEpoch,
            order=map.orderEpoch, diplomacy=u.frontRevision, reports={}, lessons={}, operations={},
            nextId=0, stats={}, economy=economy or {}}
        map.campaign = b
        return b
    end
end

function life.count(b, key, amount)
    b.stats[key] = (b.stats[key] or 0) + (amount or 1)
end

-- Watching two fronts costs nothing and must not freeze every campaign on
-- the surface. Only a ticket waiting for or commanding a group does.
function life.engaged(map)
    local s = map.colonyShadow
    return map.universe.colonySurface == map.surface.index and s ~= nil and s.ticket ~= nil
end

local function account(b,key,n)
    b.economy[key]=(b.economy[key] or 0)+(n or 1)
end

function life.at(map, x, y)
    local column = map[floor(x/32)*32]
    return column and column[floor(y/32)*32]
end

-- Overlap counts, scent, a reserved mutation and an unfinished legacy census
-- are NOT production. Only the single owner of a known spawner centre earns.
local function centre(map, c, base)
    if not base or not base.thisIsRampantEnemy or not live(map, c) or owner(map,c) ~= base
        or not base.chunks[c] or not base.countsByCentre or (base.pendingCentres and base.pendingCentres[c])
        or c.noGrowthSource or not (map.chunkToNests[c] or map.chunkToHives[c]) then return end
    local primary = base.chunkFactions and base.chunkFactions[c]
    return primary and next(primary) ~= nil
end
life.centre = centre

local function active(map, base)
    local d = base and base.brood
    if d and d.epoch == map.universe.colonyEpoch and d.site and d.ownership == d.site.ownerEpoch
        and centre(map,d.site,base) then return d end
end

-- A dispatch address contains no base/chunk reference. A successor can
-- inherit part of the stock, not an old order or its intelligence.
function life.resolve(map, id, seat)
    local base = map.universe.bases[id]
    local d = active(map,base)
    if d and d.id == seat then return d end
end

-- The rested seat of the district nearest to the target takes over from a
-- fallen one. Scans the bases once per lost leader, never in a rotation.
function life.heir(map, p, tick)
    local best, top
    for _, base in pairs(map.universe.bases) do
        local d = active(map,base)
        if d and d.id ~= p.seat and d.recovery <= tick then
            local x, y = d.site.x, d.site.y
            local far = (x+16-p.x)^2+(y+16-p.y)^2
            if far >= 80^2 and far <= 640^2 and (not p.homeX or (x-p.homeX)^2+(y-p.homeY)^2 <= 256^2)
                and (not top or far < top or (far == top and d.id < best.id)) then best,top = d,far end
        end
    end
    return best
end

function life.source(map, c)
    if not c then return end
    local base = owner(map,c)
    if centre(map,c,base) then return active(map,base) end
end

local function connected(map, a, b)
    if not a or not b or math.abs(a.x-b.x) + math.abs(a.y-b.y) ~= 32 then return false end
    local axis = a.x == b.x and C.CHUNK_NORTH_SOUTH or C.CHUNK_EAST_WEST
    return route.connected(map, a, b, axis)
end
life.connected = connected

-- Federation is a one-hop pact, not the connected component of a nest
-- field. Two seats need a common living faction as well as a shared lane.
function life.link(map,d,n)
    if not d or not n or n==d then return false end
    local a,b = d.site,n.site
    local left,right=owner(map,a),owner(map,b)
    if not left or not right or active(map,left)~=d or active(map,right)~=n then return false end
    local other=right.chunkFactions[b]
    for faction in pairs(left.chunkFactions[a]) do
        if other[faction] then return connected(map,a,b) end
    end
    return false
end

-- One neighbouring seat per offer, no route graph, no relay chains. A link
-- is a common passable strip on the shared cardinal boundary, not a path
-- claim about the ground between that boundary and a distant player base.
function life.neighbour(map, d, donate)
    local a = d.site
    for i=1,4 do
        local dir = sides[i]
        local c = life.at(map, a.x+dir[1], a.y+dir[2])
        local n = c and active(map,owner(map,c))
        if n and n ~= d and n.site == c and (not donate or (n.stock >= 4 and n.recovery <= donate))
            and life.link(map,d,n) then return n end
    end
end

local function discard(b, d, amount)
    amount = min(amount,d.stock)
    if amount > 0 then d.stock = d.stock-amount; account(b,'lost',amount) end
end

local function nearHeart(p,site) return (p.x-site.x-16)^2+(p.y-site.y-16)^2<=128^2 end

-- Super-hives signal only on an actual pulse. A fallen heart can no longer
-- increase income. Its neighbours retain what they already produced.
function life.heartbeat(map, entity, tick)
    if not life.enabled(map) then return end
    local c = life.at(map,entity.position.x,entity.position.y)
    local base = c and owner(map,c)
    if centre(map,c,base) then
        -- A distant pulse must not displace a local heart merely because
        -- the shared queue visited that hive last.
        local d=active(map,base)
        if d and not nearHeart(entity.position,d.site) then return end
        base.broodHeart = {entity=entity, seen=tick, epoch=map.universe.colonyEpoch}
    end
end

local function heart(map, base, site, tick)
    local h = base.broodHeart
    if not h then return false end
    local e = h.entity
    if h.epoch ~= map.universe.colonyEpoch or tick-h.seen > 1800 or not e.valid or e.surface ~= map.surface
        or e.force.name ~= 'enemy' or not centre(map,life.at(map,e.position.x,e.position.y),base) then
        base.broodHeart = nil
        return false
    end
    return nearHeart(e.position,site)
end

-- Revoke the seat even when a worm keeps the chunk assigned until a
-- spawner is rebuilt. The ordinary census and death path own this fact.
function life.vacate(base,c)
    local d = base and base.brood
    if d and d.site == c and not base.chunkFactions[c] then
        d.site,base.broodHeart=nil,nil
    end
end

-- One heartbeat per existing processBase visit, with *no catch-up*. Income
-- is for a confirmed pulse, not elapsed time at the latest observed rate.
-- Even two visits to different chunks of the same base share the same clock.
function life.visit(map, base, chunk, tick)
    if not life.enabled(map) then return end
    local d = base.brood
    if d and d.epoch ~= map.universe.colonyEpoch then d,base.brood = nil,nil end
    if d and d.due > tick and d.site and d.ownership==d.site.ownerEpoch then return end
    local site = d and d.site
    if not site or d.ownership ~= site.ownerEpoch or not centre(map,site,base) then
        if not centre(map,chunk,base) then return end
        local b = life.board(map,true)
        if not d then
            d = {stock=0, recovery=0, due=tick+PERIOD, epoch=map.universe.colonyEpoch, base=base.id}
            base.brood = d
        else
            discard(b,d,math.ceil(d.stock/2))
            d.recovery, d.due = max(d.recovery,tick+RECOVERY), tick+PERIOD
            d.ready,d.growthCursor,d.alarmUntil,d.answered,d.patrolAfter=nil,nil,nil,nil,nil
            d.woundX,d.woundY,d.surveyAfter=nil,nil,nil
            account(b,'successions')
        end
        map.universe.campaignSeat = (map.universe.campaignSeat or 0) + 1
        d.site, d.ownership, d.id, site = chunk, chunk.ownerEpoch, map.universe.campaignSeat, chunk
    end
    local b = life.board(map,true)
    local adjacent = 0
    for i=1,4 do
        local delta = sides[i]
        if centre(map,life.at(map,site.x+delta[1],site.y+delta[2]),base) then adjacent = adjacent+1 end
    end
    local core = heart(map,base,site,tick)
    d.core=core
    d.capacity = 5 + adjacent + (core and 3 or 0)
    if d.stock > d.capacity then discard(b,d,d.stock-d.capacity) end
    -- Only a newly built offshoot can inherit a grant. Scanning an old
    -- world, a reload or re-enabling orders cannot repeat the transfer.
    if base.offshootEpoch then
        local found = base.offshootEpoch==b.epoch and tick-base.createdTick <= RECOVERY and d.stock==0
        base.offshootEpoch=nil
        local parent = found and life.neighbour(map,d,tick)
        if parent then
            parent.stock,d.stock=parent.stock-1,1
            account(b,'offshoots')
        end
    end
    if d.due > tick then return end
    d.due = tick + PERIOD
    -- One mineral bonus for the seat, never mine or multiply the ore count.
    local gain = 1 + ((map.chunkToResource[site] or 0) > 0 and 1 or 0) + (core and 1 or 0)
    gain = min(gain, d.capacity-d.stock)
    d.stock = d.stock+gain
    account(b,'income',gain)
    -- The rear feeds the main front: a rested seat of the district hands one
    -- unit per pulse to the seat leading the campaign. Moved, never minted.
    local p = b.plan
    if p and p.seat ~= d.id and (p.phase == 'prepare' or p.phase == 'exploit') and d.recovery <= tick and d.stock >= 4 then
        local front = life.resolve(map,p.base,p.seat)
        if front and front.recovery <= tick and front.stock < 3
            and (front.site.x-site.x)^2+(front.site.y-site.y)^2 <= 256^2 then
            d.stock, front.stock = d.stock-1, front.stock+1
            account(b,'aid')
        end
    end
    if tick < d.recovery and d.stock < 3 then
        local other = life.neighbour(map,d,tick)
        if other then
            -- No entity, remote or event call between debit and credit.
            other.stock, d.stock = other.stock-1, d.stock+1
            account(b,'aid')
        end
    end
end

-- Called before unregistering the centre; ordinary mutation/ownership
-- transfers cannot masquerade as player kills. No revenge points here.
function life.damage(map, c, entity, tick, force)
    if not life.enabled(map) or entity.type ~= 'unit-spawner' or not live(map,c) then return end
    local base = owner(map,c)
    local d = active(map,base)
    if not d or not centre(map,c,base) then return end
    local b = life.board(map,true)
    local core = map.universe.buildingHiveTypeLookup[entity.name] == 'super-hive'
    local severe = core or d.site == c
    if severe then
        discard(b,d,core and 3 or 1)
        d.alarmUntil = tick + 2*PERIOD
        -- A distress call carries the damaged colony and responsible force,
        -- not a position for the attacker. Keep at most one call per board.
        if force then
            b.distress={seat=d.id,base=d.base,force=force,at=tick,expires=d.alarmUntil}
        end
    end
    d.recovery = max(d.recovery,tick+(core and 2*RECOVERY or severe and RECOVERY or PERIOD))
    -- A minor loss must not pull the one relief force off a stricken heart.
    if severe or tick >= (d.alarmUntil or 0) then d.woundX, d.woundY = c.x,c.y end
    if core then
        if base.broodHeart and base.broodHeart.entity==entity then base.broodHeart=nil end
        if d.core and not heart(map,base,d.site,tick) then
            d.capacity,d.core=d.capacity-3,nil
            if d.stock>d.capacity then discard(b,d,d.stock-d.capacity) end
        end
        account(b,'heartsLost')
    end
end

function life.spend(b, d, cost)
    if d.stock < cost then return false end
    d.stock = d.stock-cost
    account(b,'spent',cost)
    return true
end

-- Prefer a damaged neighbourhood or a resource-bearing frontier *within*
-- the already admitted growth work. Never start a new build/placement here.
function life.growthSite(map, base, choices, original, tick, paid)
    if not life.enabled(map) then return original end
    local d = active(map,base)
    if not d or base.forcedGrowthTick or (not paid and d.stock < (tick < d.recovery and 2 or 4)) then return original end
    local healing, best, chosen = tick < d.recovery, nil, original
    local spread = (base.alignment.arachnids or 0) + (base.alignment.acid or 0) >= 0.25
    -- Keep the ordinary random candidate, rotate through five alternatives.
    -- Repeated placement refusals outweigh even a rich but crowded deposit.
    local n, cursor = #choices, d.growthCursor or 0
    if n < 2 then return original end
    local visited = 0
    for i=0,min(n,6) do
        local c = original
        if i > 0 then
            if visited >= 5 then break end
            cursor = cursor % n + 1
            c = choices[cursor]
            if c == original then c = nil end
            if c then visited = visited + 1 end
        end
        if c and centre(map,c,base) then
            local value = ((map.chunkToResource[c] or 0) > 0 and 2 or 0) - 2*(c.growFails or 0)
            if healing and d.woundX then
                if (c.x-d.woundX)^2+(c.y-d.woundY)^2 <= 64^2 then value=value+5 end
            elseif spread and c ~= d.site then value=value+3 end
            if not best or value > best then best,chosen=value,c end
        end
    end
    d.growthCursor = cursor
    return chosen
end

-- After a confirmed advance, keep three units for the next operation for
-- a short time. This is a spending floor, not a second balance. Repairs
-- and mutual aid still come first, and ordinary growth always continues.
function life.saving(b,d,tick,cost)
    local p=b.plan
    return p and p.seat==d.id and p.saveUntil and tick<math.min(p.saveUntil,p.expires)
        and d.stock>=cost and d.stock-cost<3
end

-- Quote only the *next* interval after successful growth. Reselection
-- replaces the ordinary queue entry, so it also cancels this unpaid quote.
-- No debit, refund, pinned base or second clock outside the growth queue.
function life.develop(map, base, chunk, tick, interval, entry)
    if not life.enabled(map) or not centre(map,chunk,base) then return interval end
    local d=active(map,base)
    if not d then return interval end
    local healing=tick<d.recovery
    local cost=healing and 2 or 4
    if d.stock<cost or (not healing and life.saving(life.board(map,true),d,tick,cost)) then return interval end
    entry.early={seat=d.id,cost=cost,ordinary=tick+interval}
    return floor(interval*(healing and 0.65 or 0.85))
end

-- The price buys an earlier attempt, not a guaranteed nest. Charge once
-- only when a source is available and the attempt would actually be early.
-- A successor, an emergency or a missed turn cannot inherit a discount.
function life.admitGrowth(map,base,entry,tick)
    local q=entry.early
    entry.early=nil
    if tick>=q.ordinary or base.forcedGrowthTick then return true end
    local d=life.enabled(map) and active(map,base)
    if d and d.id==q.seat and (tick<d.recovery)==(q.cost==2) then
        local b=life.board(map,true)
        if (q.cost==2 or not life.saving(b,d,tick,q.cost)) and life.spend(b,d,q.cost) then
            account(b,q.cost==2 and 'repairs' or 'expansions')
            return true,true
        end
    end
    entry.tick=q.ordinary
    return false
end

function life.retire(map, base)
    local d = base.brood
    local b = map.campaign
    if b and d and d.epoch == b.epoch and b.generation==map.baseGeneration then discard(b,d,d.stock) end
end

-- A paid settler can go farther with provisions, never past the existing
-- migration limit. A recovering seat keeps its stock for local development.
function life.provision(map, chunk, squad, tick)
    if squad.siege or not life.enabled(map) then return end
    local d = life.source(map,chunk)
    if not d or d.recovery > tick then return end
    local base = map.universe.bases[d.base]
    local rate = base.alignment.arachnids or 0
    local extra = rate >= 0.25 and 64 or 32
    local range = min(map.universe.expansionMaxDistance,squad.maxDistance+extra)
    if range > squad.maxDistance and d.stock >= 5 then
        local b = life.board(map,true)
        life.spend(b,d,2)
        squad.maxDistance = range
        account(b,'settlers')
    end
end

return life

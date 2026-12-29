-- Behaviour, not bonus stats. Resolve the actual units in a formed group,
-- not the allegiance of the nest that happened to recruit them.
local roles = {}
local gates = require('AIPredicates')
local foreign = require('ForeignEnemies').isForeign
local life = require('ColonyLife')
local profiles = {
    neutral='line', fire='rush', inferno='rush', acid='hold', fast='flank',
    physical='guard', juggernaut='guard', troll='guard', poison='screen',
    laser='screen', electric='power', ['energy-thief']='power',
    suicide='breach', nuclear='breach', arachnids='web', wasp='screen', spawner='screen'
}
local factionOf = {}
for _, faction in pairs(require('Constants').FACTION_SET) do
    for _, unit in pairs(faction.units or {}) do
        factionOf[faction.type..'-'..unit.name] = faction.type
    end
end

-- The faction of a unit by its prototype name; nil for vanilla and foreign units.
function roles.faction(name)
    local body = name:match('^(.*)%-v%d+%-t%d+%-rampant$')
    return body and factionOf[body]
end

local function roleOf(name)
    local faction = roles.faction(name)
    return faction and profiles[faction] or 'line'
end

function roles.member(squad, unit, air)
    if not (unit and unit.valid and unit.type == 'unit' and unit.surface == squad.map.surface
            and unit.force.name == 'enemy' and not foreign(unit.name)
            and gates.isRampantFlyer(unit.name) == air) then return false end
    local u, n = squad.map.universe, unit.unit_number
    if not n or (u.champions and u.champions.units[n]) or (u.rollbackTargets and u.rollbackTargets[n])
        or (u.pendingRollbacks and u.pendingRollbacks[n]) then return false end
    local cmd = unit.commandable
    return cmd and cmd.parent_group == squad.group
end

-- Only at admission; a bounded sample, not the strength of the whole army.
-- Counts of eligible ground bodies are lower bounds, never pack estimates.
-- full: look at every member. The third result is then the ground force that
-- has really gathered, with packs and spiders, without flyers and casualties.
function roles.muster(squad, members, full)
    local count, sampled, best, profile, votes = 0, 0, 0, 'line', {}
    local packs = full and (squad.map.universe.compressedUnits or {})
    local force = full and 0 or nil
    for i=1,full and #members or math.min(24,#members) do
        local unit = members[i]
        if unit.valid and foreign(unit.name) then return 0,profile,force and 0 end
        if roles.member(squad,unit,false) then
            count = count+1
            if full then
                local pack = packs[unit.unit_number]
                force = force+(pack and pack.count or 1)
            end
            if i <= 24 then
                sampled = sampled+1
                local kind = roleOf(unit.name)
                votes[kind] = (votes[kind] or 0)+1
                if votes[kind] > best then best,profile = votes[kind],kind end
            end
        elseif full and unit.valid and unit.type == 'spider-unit' then
            force = force+1
        end
    end
    -- Even a minority of summoners benefits from a line in front of it.
    if votes.screen and votes.screen*4 >= sampled then profile='screen' end
    return count,profile,force
end

function roles.profile(faction) return profiles[faction] or 'line' end

-- The character of a flight: a vote of its actual flyers.
function roles.wing(units)
    local votes, most, role = {}, 0, 'line'
    for i=1,math.min(24,#units) do
        local unit = units[i]
        if unit.valid then
            local kind = roleOf(unit.name)
            votes[kind] = (votes[kind] or 0)+1
            if votes[kind] > most then most,role = votes[kind],kind end
        end
    end
    return role
end

function roles.power(kind)
    return kind == 'accumulator' or kind == 'solar-panel' or kind == 'generator'
end

-- A single exposed panel should not hide a repair hub from a scout.
-- Specialists can still prefer the grid when comparing delivered reports.
local priorities = {roboport=5, generator=4, ['assembling-machine']=3, ['mining-drill']=3,
    radar=3, ['solar-panel']=2, accumulator=2}
function roles.priority(kind)
    return priorities[kind] or 1
end

-- Weight class of a defence. One gun more on a big wall is not a new wall:
-- it must neither cancel an assault nor reopen a beaten one.
function roles.guard(n)
    if n < 5 then return n end
    return n < 8 and 5 or n < 12 and 6 or n < 18 and 7 or 8
end

-- An observation is not permission to override an invalid target. Scores
-- compare *eligible* options only. None can buy a stronger composition.
function roles.value(profile, r, distance, leader)
    local cover = r.cover
    local risk = (profile == 'guard' or profile == 'breach') and 1 or 3
    local value = 11 + roles.priority(r.kind) - cover*risk - math.floor(distance/160)
    if profile == 'power' and roles.power(r.kind) then value = value+8
    elseif profile == 'breach' and r.turret then value = value+6
    elseif profile == 'hold' and distance < 224 then value = value+5
    elseif profile == 'web' and (r.kind == 'mining-drill' or r.kind == 'radar') then value = value+5
    elseif profile == 'flank' and cover == 0 then value = value+4
    elseif profile == 'screen' then value = value-cover
    elseif profile == 'rush' and distance <= 320 then value = value+3 end
    return value + (leader and 3 or 0) + (r.rebuilt and 1 or 0)
end

-- A banner is a live local signal, not command authority over the champion.
-- No ownership transfers, entity scans or access to the champion's target.
function roles.beacon(map, record)
    local b = life.board(map)
    if b and not record.paused and not record.died and (record.state == 'attack' or record.commanding) then
        b[record.kind] = record.unitNumber
    end
end

local function nearLeader(map,b,r,kind,radius)
    local data = map.universe.champions
    local leader = data and b[kind] and data.units[b[kind]]
    local e = leader and leader.entity
    if e and e.valid and e.surface == map.surface and not leader.paused and not leader.died
            and (leader.state == 'attack' or leader.commanding) and e.force.name == 'enemy' then
        local p = e.position
        if (p.x-r.x)^2+(p.y-r.y)^2 <= radius^2 then return kind end
    end
end

function roles.leader(map,b,r)
    return nearLeader(map,b,r,'hourBoss',160) or nearLeader(map,b,r,'champion',96)
end

return roles

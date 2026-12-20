-- Soft admission only. The optional director has no targets, income, RNG,
-- roster or command path. The default compares its advice to natural play.
local life = require('ColonyLife')
local pace = {}
local SETTING = 'rampantFixed--campaignPacing'

function pace.enabled()
    local s = settings.global[SETTING]
    return s and s.value or false
end

-- A contacted squad is one sample regardless of the number of pellets or
-- subsequent kills. The short fixed memory also spans adjacent operations.
function pace.contact(map,b,w,tick)
    if w.met then return end
    w.met = tick
    local last = b.contact
    if last then
        local gap = tick-last
        b.longest = math.max(b.longest or 0,gap)
        b.streak = gap <= 1800 and math.min(8,b.streak+1) or 1
    else b.streak = 1 end
    b.contact = tick
    life.count(b,'engaged')
    if w.assigned then
        life.count(b,'arrivals')
        life.count(b,'lead',tick-w.assigned)
    end
end

-- One global launch interval and one per-surface interval. There is no
-- bank of missed opportunities. Denied groups keep their ordinary orders.
function pace.due(map,b,tick)
    local u = map.universe
    local global = u.lastCampaign
    local recent = b.contact and tick-b.contact < 1800 and b.streak or 0
    local evo = game.forces.enemy.get_evolution_factor(map.surface)
    local interval = (evo < 0.4 and 3600 or evo < 0.8 and 2400 or 1500) + recent*240
    if u.aiDifficulty == 'Hard' then interval = math.floor(interval*0.8) end
    return math.max(b.lastStart and b.lastStart+interval or tick,
        global and global.epoch == b.epoch and global.tick+480 or tick)
end

function pace.allow(map,b,tick)
    local due=pace.due(map,b,tick)
    if due > tick then
        if pace.enabled() then
            life.count(b,'deferred')
            b.nextWindow=due
            return false
        end
        life.count(b,'wouldDefer')
    end
    return true
end

function pace.start(map,b,tick)
    map.universe.lastCampaign = {tick=tick,epoch=b.epoch}
    b.lastStart,b.nextWindow=tick,nil
    life.count(b,pace.enabled() and 'paced' or 'natural')
end

return pace

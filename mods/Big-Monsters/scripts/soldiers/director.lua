local policy = require('scripts.policy')
local deployment = require('scripts.soldiers.deployment')
local squad = require('scripts.soldiers.squad')
local camp = require('scripts.soldiers.camp')
local radio = require('scripts.soldiers.radio')
local director = {}
local function live(e) return e and e.valid end

-- At most one expedition, including staging and evacuation. Only the
-- expedition's own diplomacy is changed. The player can always intercept it.
local function expedition()
  local name = 'bm-field-expedition'
  local team = storage.bm_field_force
  if live(team) and team.name == name then return team end
  if game.forces[name] then return end -- never take over someone else's force
  local count = 0
  for _ in pairs(game.forces) do count = count+1 end
  if count >= 64 then return end
  team = game.create_force(name)
  storage.bm_field_force = team
  return team
end

local function history(op)
  local reports = storage.bm_reports or {}
  storage.bm_reports = reports
  local surface = op.surface.index
  reports[surface] = reports[surface] or {}
  local team = op.force.index
  local last = reports[surface][team] or {}
  reports[surface][team] = last
  return last
end

local function choose(op)
  local last = history(op)
  op.sign = last.intel and last.sign or math.random(5)
  if op.silo then return 'assault' end
  if not last.sign then return 'recon' end
  if last.intel then
    op.report = last.intel
    return 'sabotage'
  end
  local kinds = {'recon','sabotage','assault'}
  if op.evo >= 0.50 then kinds[#kinds+1] = 'outpost' end
  if storage.difficulty_level >= 7 and op.evo >= 0.60 then kinds[#kinds+1] = 'outpost' end
  return kinds[math.random(#kinds)]
end

function director.request(surface,force,players,level,explicit,silo)
  if storage.bm_operation or players < 1 then return end
  local base = get_evo_here(surface)
  if not policy.soldiers_allowed(base) then return end
  local op = {surface=surface,force=force,explicit=explicit,silo=silo,evo=math.min(1,level or base),
    phase='search',due=game.tick,attempts=0,structures={},crates=0}
  op.kind = choose(op)
  storage.bm_operation = op
end

local function finish(op, result)
  storage.bm_operation = nil
  radio.clear(op)
  if op.members then squad.remove(op) end
  local salvage = result and op.lost and op.lost > 0
  camp.remove(op,salvage)
  if live(op.team) and live(op.force) and op.team.name == 'bm-field-expedition' then
    op.team.set_cease_fire(op.force,true)
  end
  if result then
    local intel = op.observed and op.scout_returned and op.signal_at_exit
    if intel then history(op).intel = {position=op.destination,direction=op.direction} end
    radio.notice(op,intel and 'intel' or result,op.site)
    if salvage then radio.notice(op,'salvage',op.site) end
  end
end

function director.cancel(surface)
  local op = storage.bm_operation
  if op and (not surface or surface == op.surface) then finish(op) end
  if surface and storage.bm_reports then storage.bm_reports[surface.index] = nil end
end

local function search(op,tick)
  if tick < op.due then return end
  op.attempts = op.attempts+1
  if not deployment.choose(op) then
    -- No useful infrastructure in the chosen sector: a light raid can
    -- still target the frontier. Never fall back to spawning by the victim.
    if op.kind == 'sabotage' then op.kind = 'assault' end
    if op.attempts >= 3 then finish(op) else op.due = tick+60*60 end
    return
  end
  op.phase, op.start = 'intercept',tick
  radio.call(op,'contact')
  local d = op.direction
  local bearing = d[1] == 1 and 'east' or d[1] == -1 and 'west' or d[2] == 1 and 'south' or 'north'
  radio.notice(op,'intercept',nil,{'bm-frequency.' .. bearing})
end

local function land(op,tick)
  local n = count_players_on_surface(op.surface,op.force)
  if n == 0 or not deployment.clear(op) then finish(op); return end
  local team = expedition()
  if not team then finish(op); return end
  op.team = team
  for _, other in pairs(game.forces) do
    if other ~= team then team.set_cease_fire(other,other ~= game.forces.enemy) end
  end
  op.nuclear = op.kind == 'assault' and op.evo > 0.96 and storage.allow_nuker and math.random(4) == 1
  squad.plan(op,n)
  if not squad.deploy(op,4) or not live(op.commander) or not live(op.radio) then finish(op); return end
  op.phase, op.landed, op.stage = 'observation',tick,0
  radio.reveal(op)
  radio.notice(op,'camp',op.site)
  radio.call(op,'scan','answer')
end

local function identify(op,tick)
  local last = history(op)
  local seconds = op.nuclear and 180 or 120
  op.identified, op.phase, op.attack_at = true,'preparation',tick+seconds*60
  radio.notice(op,last.intel and 'returning' or 'orders',op.destination,
    {'bm-frequency.' .. op.kind},seconds,#op.roster)
  if op.nuclear then radio.notice(op,'nuclear',op.destination) end
  last.sign, last.intel = op.sign,false
  radio.call(op,'orders','answer')
end

local function retreat(op,tick,alive)
  op.phase, op.exit_at = 'extraction',tick
  op.lost = #op.members-alive
  op.signal_at_exit = not op.silent and camp.online(op)
  squad.recall(op)
  radio.call(op,'evac')
  radio.notice(op,'withdraw',op.site)
end

local function mobilise(op,tick)
  -- No friendly-fire opportunity against the player before the full
  -- countdown. The optional nuclear specialist is only deployed now.
  local main = #op.roster-op.reserve
  if op.deployed < main then squad.deploy(op,main) end
  op.team.set_cease_fire(op.force,false)
  op.phase, op.started = 'action',tick
  squad.advance(op)
  radio.call(op,'orders')
  radio.notice(op,'moving',op.destination,{'bm-frequency.' .. op.kind})
end

local function action(op,tick,alive,field)
  local seconds = (tick-op.started)/60
  if op.kind == 'recon' and squad.observed(op) then
    op.observed = true
    retreat(op,tick,alive)
    return
  end
  if field == 0 or seconds >= (op.kind == 'recon' and 105 or 180) then retreat(op,tick,alive); return end
  if seconds >= 45 and op.reserve > 0 then
    op.reserve = 0
    if camp.consume(op) and squad.deploy(op,#op.roster) then
      squad.advance(op)
      radio.call(op,'answer')
      radio.notice(op,'reserve',op.site)
    end
  end
  if op.kind == 'outpost' and seconds >= 30 and seconds <= 140 then
    if (seconds-30)%45 == 0 and camp.ready(op) then
      op.fire_at = tick+10*60
      radio.notice(op,'salvo',op.destination)
      radio.call(op,'orders')
    elseif op.fire_at and tick >= op.fire_at then
      op.fire_at = nil
      camp.fire(op)
    end
  end
end

local function update(op,tick)
  if not policy.accepts_queued(op.surface,op.force,op.explicit) or policy.suppressed(op.surface)
      or not policy.soldiers_allowed(get_evo_here(op.surface)) or op.silo and not live(op.silo)
      or op.team and (not live(op.team) or op.team.name ~= 'bm-field-expedition') then
    finish(op); return
  end
  if op.phase == 'search' then search(op,tick); return end
  if op.phase == 'intercept' then
    if tick >= op.start+15*60 then land(op,tick) end
    return
  end
  radio.markers(op,tick)
  if op.phase == 'extraction' then
    if tick >= op.exit_at+6*60 and (squad.extract(op) == 0 or tick >= op.exit_at+100*60) then finish(op,'gone') end
    return
  end
  local alive, field = squad.status(op)
  if not live(op.radio) or op.relay and not live(op.relay) then
    radio.cut(op)
    if not op.signal_lost then radio.notice(op,'cut',op.site); op.signal_lost = true end
  end
  if alive == 0 then op.lost = #op.members; finish(op,'defeated'); return end
  if not live(op.target) or op.target.force ~= op.force or not live(op.commander)
      or alive*2 <= #op.members or op.kind == 'recon' and not live(op.scout) then
    retreat(op,tick,alive); return
  end
  if alive < #op.members and not op.distressed then radio.call(op,'distress'); op.distressed = true end
  local age = (tick-op.landed)/60
  if op.stage < 3 and age >= 5+op.stage*15 then
    op.stage = op.stage+1
    camp.build(op,op.stage)
  end
  if age%5 == 0 then squad.treat(op) end
  if op.stage == 3 and age%10 == 0 then camp.supply(op) end
  if op.phase == 'observation' and age >= 20 then identify(op,tick)
  elseif op.phase == 'preparation' then
    if not op.nuclear and age == 60 then squad.deploy(op,#op.roster-op.reserve) end
    if tick >= op.attack_at then mobilise(op,tick) end
  elseif op.phase == 'action' then action(op,tick,alive,field) end
end

function director.tick(event)
  local op = storage.bm_operation
  if not op then return end
  if event.tick%60 == 0 then update(op,event.tick) end
  if storage.bm_operation then radio.tick(op,event.tick) end
end

return director

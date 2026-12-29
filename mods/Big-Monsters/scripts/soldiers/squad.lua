local deployment = require('scripts.soldiers.deployment')
local squad = {}
local command, distract = defines.command, defines.distraction
local bands = {{4,8},{6,12},{10,16},{12,20},{16,26},{20,32},{24,40}}
local weapons = {'machine_gunner','laser','electric','sniper','grenade','flamethrower',
  'rocket','cannon','erocket','cluster_grenade','cannon_explosive'}

-- All stages, including reinforcements, draw from one finite roster.
function squad.plan(op, players)
  local evo = op.evo
  local band = bands[math.min(7,math.floor(evo*10)-2)]
  local count = math.random(band[1],band[2])
  local scale = (0.5+storage.difficulty_level/10)*math.sqrt(players)
  count = math.min(40,math.max(4,math.ceil(count*scale)))
  local roster = {}
  local function add(role,weapon)
    roster[#roster+1] = {role=role,weapon=weapon}
  end
  add('commander','machine_gunner')
  add('radio','pistol_gunner')
  add('engineer','electric')
  add('scout',evo >= 0.4 and 'sniper' or 'machine_gunner')
  if count >= 8 then add('medic','laser') end
  if count >= 10 and evo >= 0.5 then add('sapper','grenade') end
  if op.nuclear then add('nuker','nuke_rocket') end
  local cap = evo > 0.75 and 11 or evo > 0.60 and 8 or evo >= 0.50 and 6 or evo >= 0.40 and 4 or 3
  while #roster < count do add('escort',weapons[math.random(cap)]) end
  op.roster, op.deployed, op.members, op.groups = roster, 0, {}, {}
  op.reserve = op.kind ~= 'recon' and math.min(math.floor(count/4),math.max(0,count-7)) or 0
end

local function valid(unit) return unit and unit.valid end
local function close(a,b,r) return (a.x-b.x)^2+(a.y-b.y)^2 <= r*r end

local function create(op, slot)
  local weapon = slot.weapon
  if weapon == 'nuke_rocket' and not storage.allow_nuker then weapon = 'rocket' end
  local name = 'bm_fake_human_' .. weapon .. '_' .. math.min(10,math.ceil(op.evo*10))
  if not prototypes.entity[name] then return end
  local pos = deployment.member_position(op,name)
  if not pos then return end
  local unit = op.surface.create_entity{name=name,position=pos,force=op.team}
  if not valid(unit) then return end
  local ai = unit.ai_settings
  ai.allow_destroy_when_commands_fail, ai.allow_try_return_to_spawner, ai.join_attacks = false,false,false
  unit.commandable.set_command{type=command.stop,distraction=distract.by_enemy,ticks_to_wait=36000}
  local role = slot.role
  if role ~= 'escort' then
    op[role] = unit
    rendering.draw_text{text={'bm-frequency.' .. role},surface=op.surface,target={entity=unit,offset={0,-1.7}},
      color={1,0.82,0.44},scale=0.85,alignment='center',forces={op.force},only_in_alt_mode=true}
  end
  op.members[#op.members+1] = {entity=unit,role=role}
end

function squad.deploy(op, last)
  if not deployment.clear(op) then return false end
  local before = #op.members
  for i = op.deployed+1, last do create(op,op.roster[i]) end
  op.deployed = last
  return #op.members > before
end

function squad.status(op)
  local alive, field = 0, 0
  for _, member in ipairs(op.members) do
    if valid(member.entity) then
      alive = alive+1
      if member.sent then field = field+1 end
    end
  end
  return alive, field
end

function squad.treat(op)
  local medic = op.medic
  if not valid(medic) then return end
  local position
  for _, member in ipairs(op.members) do
    local e = member.entity
    if valid(e) and e ~= medic then
      position = position or medic.position
      if close(position,e.position,10) then
        local max = e.prototype.get_max_health(e.quality)
        local health = e.health
        if health < max then e.health = math.min(max,health+max*0.08); return end
      end
    end
  end
end

local function orders(op)
  if op.kind == 'recon' then
    return {type=command.go_to_location,destination=op.destination,radius=42,distraction=distract.by_damage}
  elseif op.kind == 'sabotage' and op.target.valid then
    return {type=command.attack,target=op.target,distraction=distract.by_damage}
  end
  return {type=command.attack_area,destination=op.destination,radius=20,distraction=distract.by_enemy}
end

function squad.advance(op)
  local group
  for _, member in ipairs(op.members) do
    local unit = member.entity
    if not member.sent and valid(unit) and member.role ~= 'radio' and member.role ~= 'engineer' then
      if not group then
        group = op.surface.create_unit_group{position=unit.position,force=op.team}
        op.groups[#op.groups+1] = group
      end
      group.add_member(unit)
      member.sent = true
    end
  end
  if group then group.set_command(orders(op)); group.start_moving() end
end

function squad.observed(op)
  return valid(op.scout) and close(op.scout.position,op.destination,56)
end

function squad.recall(op)
  for _, group in ipairs(op.groups) do if group.valid then group.destroy() end end
  for _, member in ipairs(op.members) do
    local unit = member.entity
    if valid(unit) then
      unit.commandable.set_command{type=command.go_to_location,destination=op.site,radius=9,distraction=distract.none}
    end
  end
end

function squad.extract(op)
  local remaining = 0
  for _, member in ipairs(op.members) do
    local unit = member.entity
    if valid(unit) then
      if close(unit.position,op.site,18) then
        if unit == op.scout then op.scout_returned = true end
        unit.destroy()
      else remaining = remaining+1 end
    end
  end
  return remaining
end

function squad.remove(op)
  for _, group in ipairs(op.groups) do if group.valid then group.destroy() end end
  for _, member in ipairs(op.members) do
    if valid(member.entity) then member.entity.destroy() end
  end
end

return squad

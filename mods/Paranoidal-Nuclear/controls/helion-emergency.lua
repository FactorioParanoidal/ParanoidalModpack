-- The hall shares its surface with other plots. Scope every effect to the
-- doomed host, and remove screen widgets on exit even during the last pulse.
local E={}
local wash='pnuc_evacuation_wash'
local notice='pnuc_evacuation_countdown'
function E.clear(p)
  local screen=p.gui.screen
  if screen[wash] then screen[wash].destroy() end
  if screen[notice] then screen[notice].destroy() end
end
function E.warn(p,v,r,remaining,tick)
  if v.flash and tick-v.flash<3 then return end
  v.flash=tick
  local screen=p.gui.screen
  local level=1+math.floor(4.5-4.5*math.cos(remaining*math.pi/30)+.5)
  local w=screen[wash]
  if not w then
    w=screen.add{type='sprite',name=wash,sprite='pnuc-evacuate-1'}
    w.ignored_by_interaction=true;w.resize_to_sprite=false;w.style.stretch_image_to_widget_size=true
  end
  w.sprite='pnuc-evacuate-'..level
  local label=screen[notice]
  if not label then
    label=screen.add{type='label',name=notice};label.ignored_by_interaction=true
    label.style.font='heading-1';label.style.font_color={1,.95,.8};label.style.horizontal_align='center'
  end
  local res,scale=p.display_resolution,p.display_scale
  if res.width~=v.w or res.height~=v.h or scale~=v.scale then
    v.w,v.h,v.scale=res.width,res.height,scale
    w.style.width=math.ceil(v.w/scale);w.style.height=math.ceil(v.h/scale);w.location={0,0}
    label.style.width=math.ceil(v.w/scale);label.location={0,math.floor(v.h*.135)}
  end
  label.caption={'pnuc-helion.evacuate',string.format('%.1f',remaining/60)}
  if not v.siren or tick-v.siren>=60 then
    p.play_sound{path='pnuc-helion-siren',volume_modifier=1};v.siren=tick
  end
  if not r.shake or tick-r.shake>=30 then
    r.shake=tick
    r.surface.create_entity{name='pnuc-helion-tremor',position={r.x,r.y}}
  end
end
local function inside(body,r)
  return body and body.valid and body.surface==r.surface and math.abs(body.position.x-r.x)<32 and math.abs(body.position.y-r.y)<32
end
-- Keep recoverable inventories on the real surface. Move only corpses made by
-- this event, never delete arbitrary objects to make room cleanup succeed.
local function recover(source,area,owners,dest,pos)
  if not source.valid or not dest.valid then return end
  for _,corpse in pairs(source.find_entities_filtered{area=area,type='character-corpse'}) do
    if corpse.valid and owners[corpse.character_corpse_player_index] and corpse.character_corpse_tick_of_death==game.tick then
      if not corpse.teleport(pos,dest) then log('Helion: character corpse retained for inspected plot recovery') end
    end
  end
end
function E.detonate(a,id,b)
  if b.exploded then return end
  local e=b.entity;if not e.valid then return end
  b.exploded=true
  local surface,pos=e.surface,e.position
  local r=a.rooms[id]
  if r and r.surface.valid then
    local victims,owners={},{}
    local area={{r.x-32,r.y-32},{r.x+32,r.y+32}}
    for index,v in pairs(a.visits) do
      if v.id==id and v.room_id==r.room_id then
        local player=game.get_player(index)
        if player then E.clear(player) end
        if inside(v.body,r) then
          victims[v.body.unit_number]=v.body;owners[index]=true
        elseif v.body_unit and not (v.body and v.body.valid) and player and not player.connected then
          -- Logged-off characters can be temporarily absent from the surface.
          -- Never kill a replacement body on reconnect.
          local pending=storage.pnuc_casualties or {};storage.pnuc_casualties=pending
          pending[index]={unit=v.body_unit,surface=surface,pos=pos}
        end
      end
    end
    for _,body in pairs(r.surface.find_entities_filtered{area=area,type='character'}) do
      victims[body.unit_number]=body
      if body.player then owners[body.player.index]=true end
    end
    -- die() raises the character death handlers and releases observer rights.
    -- This must precede host retirement, which would otherwise rescue visitors.
    for _,body in pairs(victims) do if inside(body,r) then body.die('neutral') end end
    recover(r.surface,area,owners,surface,pos)
  end
  if e.valid then e.destructible=true;e.die('neutral') end
  if not surface.valid then return end
  surface.create_entity{name='pnuc-helion-burst',position=pos}
  -- Short-range falloff, not a strategic warhead. The normal resistance and
  -- damage handlers of every affected building and character still apply.
  for _,o in pairs(surface.find_entities_filtered{position=pos,radius=10}) do
    if o.valid and o.destructible and o.health and o.health>0 and o.type~='character-corpse' then
      local dx,dy=o.position.x-pos.x,o.position.y-pos.y
      local k=1-math.sqrt(dx*dx+dy*dy)/10
      if k>0 then o.damage(1050*k*k,'neutral','explosion') end
    end
  end
end
function E.rejoin(player)
  local pending=storage.pnuc_casualties
  local record=pending and pending[player.index]
  if not record then return end
  pending[player.index]=nil
  local function apply(body)
    if body and body.valid and body.unit_number==record.unit then
      local s,p=body.surface,body.position
      body.die('neutral')
      recover(s,{{p.x-2,p.y-2},{p.x+2,p.y+2}},{[player.index]=true},record.surface,record.pos)
      return true
    end
  end
  if not apply(player.character) then
    for _,body in pairs(player.get_associated_characters()) do if apply(body) then break end end
  end
end
return E

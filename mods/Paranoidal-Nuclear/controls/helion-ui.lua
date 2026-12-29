-- The operator owns the three memories. All eighteen live controls belong to
-- the reactor. Keep the instruments, shutdown and memory above the scroll area.
local F=require('__Paranoidal-Nuclear__.controls.helion-model')
local R=require('__Paranoidal-Nuclear__.controls.helion-reactor')
local Z=require('__Paranoidal-Nuclear__.controls.zone')
local Magnets=require('__Paranoidal-Nuclear__.controls.helion-magnets')
local T=require('__Paranoidal-Nuclear__.controls.helion-tuning')
local D=require('__Paranoidal-Nuclear__.controls.helion-tuner-ui')
local U={}
local function L(k,...) return {'pnuc-helion.'..k,...} end
local function mw(n) return string.format('%.1f',n) end
local function percent(n) return math.floor(n*100+.5) end
local cool,white,amber,red={.41,.87,1},{.94,.97,1},{1,.76,.32},{1,.35,.23}
local memory={'A','B','C'}
local function prefs(index)
  local all=storage.pnuc_helion_prefs or {};storage.pnuc_helion_prefs=all
  if not all[index] then all[index]={slots={},slot=1} end
  return all[index]
end
local function row(f,name)
  local o=f.add{type='flow',name=name,direction='horizontal'}
  o.style.vertical_align='center';o.style.horizontal_spacing=4
  return o
end
local function label(f,name,text,tip)
  local o=f.add{type='label',name=name,caption=text or '',tooltip=tip}
  o.style.maximal_width=295;return o
end
local function wrap(o)
  o.style.single_line=false;o.style.maximal_width=284;o.style.font='default-small'
  return o
end
local function button(f,name,op,caption,w,tip,style,which)
  local o=f.add{type='button',name=name,caption=caption,tooltip=tip,style=style,
    tags={pnuc_zone=op,value=which}}
  o.style.width=w;o.style.height=29;o.style.left_padding=4;o.style.right_padding=4
  return o
end
local function readout(f,exterior)
  label(f,'stateText').style.font='default-bold'
  if exterior then
    label(f,'thermal',nil,L('heat-tip')).style.font_color=cool
    label(f,'yieldText',nil,L('yield-tip')).style.font='default-small'
  end
  label(f,'trend').style.font='default-small'
  label(f,'windings',nil,L('repair-tip')).style.font='default-small-semibold'
end
local function telemetry(b)
  local s,rec=b.fusion,b.tripLog
  if s.breach then return L('countdown',mw(s.breach/60)),red,L('hint-breach') end
  if s.rupture then
    local time=mw(s.rupture/60)
    return s.strike and L('impact',Magnets.label(s.strike),time) or L('trip-delay',time),red,L('delay-tip')
  end
  if s.trip and rec then
    local key=s.trip=='wall' and 'wall' or s.trip=='rupture' and 'stability' or 'load'
    return L('fault-log',L(key),percent(rec.value),mw(rec.age),mw(rec.heat)),red,L('fault-log-tip')
  end
  if b.wireStop then return L('inhibit'),amber,L('hint-external') end
  if b.wireError then return L('rejected'),amber,L('rejected-tip') end
  if not s.on or b.block then return end
  if b.atLimit or b.entity.temperature>=b.entity.prototype.heat_buffer_prototype.max_temperature-.01 then
    return L('waste'),amber,L('trend-tip')
  end
  if b.rise and s.age>=2 then return L('trend',string.format('%+.1f',b.rise)),white,L('trend-tip') end
end
local function update(f,b)
  local s=b.fusion;local stage=R.stage(b)
  f.stateText.caption=L('stage-'..stage)
  f.stateText.style.font_color=(s.breach or s.rupture or s.trip) and red or (s.warning or b.block) and amber or s.lit and cool or white
  local fuel=b.left;local helpFuel=L('yield-tip')
  if s.on and not b.block and fuel and fuel>0 and b.fuelMW>.01 then
    helpFuel={'',helpFuel,'\n',L('cell',mw(fuel/1e9),math.ceil(fuel/1e6/b.fuelMW))}
  end
  if f.thermal then
    f.thermal.caption=L('thermal',mw(b.heat),math.floor(b.entity.temperature))
    f.yieldText.caption=L('yield',mw(b.fuelMW),R.yield_text(b))
    f.yieldText.tooltip=helpFuel
  else
    f.stateText.tooltip={'',L('heat-tip'),'\n',helpFuel,'\n\n',L('conditions-tip'),'\n',L('stability-tip'),'\n',L('load-tip'),'\n',L('wall-tip')}
  end
  local message,color,help=telemetry(b)
  f.trend.visible=message~=nil
  if message then f.trend.caption=message;f.trend.style.font_color=color;f.trend.tooltip=help end
  local lowest=1
  for i=2,16 do if s.magnets[i]<s.magnets[lowest] then lowest=i end end
  f.windings.caption=s.loss==0 and L('all-clear') or L('damage',s.failed,Magnets.label(lowest),math.ceil(s.magnets[lowest]))
  f.windings.style.font_color=s.failed>0 and red or s.loss>0 and amber or white
  return stage
end
function U.outside(f,b)
  f.caption=L('title');f.style.width=323
  readout(f,true)
  button(f,'enter','enter',{'pnuc-bridge.enter'},277,nil,'green_button')
  wrap(label(f,'note'))
  local route=prototypes.recipe['angels-advanced-thorium-fuel-cell-reprocessing'] and prototypes.recipe['angels-deuterium-fuel-cell']
  wrap(label(f,'supply',L('supply'),route and L('fuel-tip')))
end
function U.exterior(f,v,b,nearby)
  update(f,b);f.enter.enabled=nearby and not b.fusion.breach
  f.note.caption=v.note or {'pnuc-bridge.hall-door'};f.note.visible=v.note~=nil or not nearby
end
local function slider(page,k)
  local line=row(page,'row_'..k);local tip=L('tip-'..k)
  local name=label(line,'legend',L('knob-'..k),tip);name.style.width=114;name.style.font='default-small-semibold'
  local rail=line.add{type='slider',name='rail',minimum_value=0,maximum_value=F.maximum,value_step=1,discrete_values=true,
    value=0,tooltip=tip,tags={pnuc_zone='tune',value=k}}
  rail.style.width=122
  local value=label(line,'read',nil,tip);value.style.width=35;value.style.horizontal_align='right'
end
local function controls(f,v,mode)
  local body=f.viewport.body
  if v.rev then body.clear();f.viewport.scroll_to_top() end
  v.torus=mode;v.rev=nil;v.confirm=nil;v.note=nil
  f.caption=mode and {'pnuc-torus.title',{'string-mod-setting.'..T.setting..'-'..mode}} or L('title')
  f.stores.writeMemory.tooltip=mode and {'pnuc-torus.save-tip'} or L('save-tip')
  f.stores.readMemory.tooltip=mode and {'pnuc-torus.recall-tip'} or L('recall-tip')
  f.hint.style.minimal_height=mode and 40 or 0
  if mode then
    D.build(body,mode)
    for _,k in ipairs({'amp','take','cool'}) do slider(body,k) end
  end
  for i,group in ipairs(F.pages) do
    if i~=4 or not mode then
      body.add{type='line',direction='horizontal'}
      local title=label(body,'group'..i,L('page-'..i),i==4 and L('waves-tip') or nil)
      title.style.font='default-bold';title.style.font_color=amber
      for _,k in ipairs(group) do slider(body,k) end
    end
  end
end
local function sync(p,f,v,b)
  local cfg=prefs(p.index)
  for i=1,3 do
    local slot=f.stores['slot'..i];slot.toggled=i==cfg.slot
    slot.caption=memory[i]..(cfg.slots[i] and '∙' or '')
  end
  f.stores.readMemory.enabled=cfg.slots[cfg.slot]~=nil
  local body=f.viewport.body
  if v.torus then D.sync(body.driver,v.torus,b,v) end
  for _,k in ipairs(F.keys) do
    if not v.torus or k~='freq' and k~='phase' then
      local line=body['row_'..k];local value=b.settings[k]
      if line.rail.slider_value~=value then line.rail.slider_value=value end
      line.read.caption=tostring(value)
      line.read.style.font_color=value>100 and amber or white
    end
  end
  v.rev=b.rev
end
local function tip(s,p,stage)
  if s.breach then return 'breach' end
  if s.trip then return F.can_reset(s) and 'reset' or 'cooldown' end
  if s.warning then return s.warning end
  if stage=='external' or stage=='spent' or stage=='fuel' then return stage end
  if s.failed>0 then return 'repair' end
  if not s.on then return 'start' end
  if stage=='surge' then return 'surge' end
  if p.feed==0 or p.density==0 then return 'gas' end
  if p.take==0 then return 'take' end
  if s.stage=='cold' then return 'cold' end
  if s.stage=='resonance' then return 'resonance' end
  if s.stage=='sustain' then return 'sustain' end
  if s.lit then return 'burn' end
  return 'charge'
end
function U.refresh(p,f,v,b)
  local s=b.fusion;local mode=T.mode()
  if mode~=v.torus then controls(f,v,mode) end
  if v.rev~=b.rev then
    if v.rev then v.note=L('shared');v.untilTick=game.tick+120;v.confirm=nil end
    sync(p,f,v,b)
  end
  -- Screen locations are pixels; style dimensions are scaled GUI units.
  local scale=p.display_scale
  local height=math.max(88,math.min(650,math.floor(p.display_resolution.height/scale)-396))
  if v.height~=height or v.scale~=scale then
    f.location={math.floor(6*scale),math.ceil(70*scale)}
    f.viewport.style.maximal_height=height
    v.height,v.scale=height,scale
  end
  local stage=update(f,b)
  f.switches.fire.visible=not s.on and not s.trip;f.switches.fire.enabled=not b.wireStop
  f.switches.halt.visible=s.on;f.switches.halt.enabled=not s.breach
  local reset=f.switches.resetTrip
  reset.visible=s.trip~=nil;reset.enabled=F.can_reset(s)
  if s.trip then
    local delay=F.reset_delay(s)
    reset.caption=delay>0 and L('reset-delay',delay) or L('reset')
  end
  f.viewport.enabled=not s.breach;f.stores.enabled=not s.breach
  if v.note and v.untilTick and game.tick>v.untilTick then v.note=nil;v.confirm=nil end
  if mode then D.refresh(f.viewport.body.driver,mode,b) end
  local hint=tip(s,s.actual or b.settings,stage)
  f.hint.caption=(not s.breach and not s.rupture and v.note) or (mode and D.hint(hint,b)) or L('hint-'..hint)
  f.hint.style.font_color=s.breach and red or (s.trip or s.warning or stage=='surge') and amber or white
end
function U.inside(p,f,v,b)
  f.caption=L('title');f.style.width=332
  local line=row(f,'switches')
  button(line,'fire','start',L('start'),182,L('start-tip'),'green_button')
  button(line,'halt','stop',L('stop'),182,L('stop-tip'),'red_button')
  button(line,'resetTrip','reset',L('reset'),182,L('reset-tip'))
  button(line,'fold','hide',L('fold'),96,L('fold-tip'))
  readout(f)
  wrap(label(f,'hint'))
  local bank=row(f,'stores')
  for i,k in ipairs(memory) do button(bank,'slot'..i,'slotSelect',k,36,L('select-tip'),nil,i) end
  button(bank,'writeMemory','store',L('save'),78,L('save-tip'))
  button(bank,'readMemory','recall',L('recall'),78,L('recall-tip'))
  local viewport=f.add{type='scroll-pane',name='viewport',horizontal_scroll_policy='never',vertical_scroll_policy='auto'}
  viewport.style.width=305;viewport.style.padding=0
  local body=viewport.add{type='flow',name='body',direction='vertical'}
  body.style.vertical_spacing=4
  controls(f,v,T.mode())
  U.refresh(p,f,v,b)
end
function U.action(p,f,v,b,a,i,o)
  if v.hidden or b.fusion.breach then return end
  local cfg=prefs(p.index)
  local confirmed=a=='store' and v.confirm==cfg.slot and game.tick<=v.untilTick
  v.note=nil;v.confirm=nil;v.untilTick=game.tick+180
  local settings,dials
  -- A stop must remain possible on a stale panel. Starting and writing must not.
  if a=='stop' then R.command(b,a)
  elseif v.rev~=b.rev or v.torus~=T.mode() then U.refresh(p,f,v,b);return
  elseif a=='start' or a=='reset' then R.command(b,a)
  elseif v.torus and o.tags.torus==v.torus and (a=='drive' or a=='tune') then
    if i=='fine' then
      v.fine=not v.fine;D.sync(f.viewport.body.driver,v.torus,b,v)
    else
      settings,dials=T.adjust(b,v.torus,i,a=='tune' and o.slider_value or nil,game.tick,v.fine)
    end
  elseif a=='tune' and F.index[i] then
    local n=o.slider_value
    if n%1~=0 or n<0 or n>F.maximum or n==b.settings[i] then return end
    settings=F.clean(b.settings);settings[i]=n
  elseif a=='slotSelect' and memory[i] then cfg.slot=i;sync(p,f,v,b)
  elseif a=='store' then
    if cfg.slots[cfg.slot] and not confirmed then
      v.confirm=cfg.slot;v.note=L('confirm',memory[cfg.slot])
    else
      cfg.slots[cfg.slot]={settings=F.clean(b.settings)}
      sync(p,f,v,b);v.note=L('saved',memory[cfg.slot])
    end
  elseif a=='recall' and cfg.slots[cfg.slot] then settings=cfg.slots[cfg.slot].settings
  else return end
  if settings and Z.apply(b,settings,v.rev) then
    if dials then T.store(b,v.torus,dials) end
    sync(p,f,v,b)
  end
  U.refresh(p,f,v,b)
end
return U

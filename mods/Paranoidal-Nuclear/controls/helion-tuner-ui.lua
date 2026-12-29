-- Interchangeable controls at the top of the existing scroll area. The
-- shutdown, interlocks, winding report and memories always stay above it.
local T=require('__Paranoidal-Nuclear__.controls.helion-tuning')
local D={}
local function L(key,...) return {'pnuc-torus.'..key,...} end
local function rounded(x) return math.floor(x+.5) end
local function signed(n)
  local v=rounded(n);return v==0 and '0' or string.format('%+d',v)
end
local function frequency(n)
  local v=rounded(n*10);return v==0 and '0.0' or string.format('%+.1f',v/10)
end
local accent={beat={.51,.91,1},stellarator={.41,1,.75},heart={1,.61,.55},
  lens={.65,1,.47},storm={.77,.68,1},corona={1,.74,.34}}
local neutral,good,warn={.86,.89,.93},{.5,1,.72},{1,.76,.32}
local function row(f,name)
  local o=f.add{type='flow',name=name,direction='horizontal'}
  o.style.vertical_align='center';o.style.horizontal_spacing=4
  return o
end
local function label(f,name,text,tip,width)
  local o=f.add{type='label',name=name,caption=text or '',tooltip=tip}
  o.style.font='default-small-semibold';o.style.width=width or 278
  return o
end
local function press(f,mode,key,width,tip)
  local o=f.add{type='button',name='key_'..key,caption=type(key)=='number' and '' or L(key),
    tooltip=L(tip or 'tip-'..key),tags={pnuc_zone='drive',torus=mode,value=key}}
  o.style.width=width;o.style.height=28;o.style.left_padding=2;o.style.right_padding=2
  return o
end
local function slider(f,mode,key)
  local range=T.range(mode,key);local tip=L('tip-'..key)
  local line=row(f,'dial_'..key)
  label(line,'legend',L(key),tip,114)
  local rail=line.add{type='slider',name='rail',minimum_value=range[1],maximum_value=range[2],
    value_step=1,discrete_values=true,value=range[1],tooltip=tip,tags={pnuc_zone='tune',torus=mode,value=key}}
  rail.style.width=122
  label(line,'read',nil,tip,35).style.horizontal_align='right'
end
local function bar(f,mode)
  local o=f.add{type='progressbar',name='trace',value=0}
  o.style.width=278;o.style.color=accent[mode]
end
local sliders={beat={'cw','ccw'},stellarator={'turns','passes','seam'},heart={'width'},corona={'returning'}}
function D.build(body,mode)
  local f=body.add{type='flow',name='driver',direction='vertical'}
  f.style.vertical_spacing=4
  local tip=L('about-'..mode)
  local title=label(f,'instrument',L('head-'..mode),tip)
  title.style.font_color=accent[mode];title.style.font='default-bold'
  local goal=label(f,'goal',L('goal-'..mode),tip)
  goal.style.single_line=false;goal.style.font='default-small'
  for _,key in ipairs(sliders[mode] or {}) do slider(f,mode,key) end
  if mode=='heart' then
    bar(f,mode)
    local line=row(f,'actions')
    press(line,mode,'early',45);press(line,mode,'strike',180);press(line,mode,'late',45)
  elseif mode=='lens' then
    local line=row(f,'actions')
    for _,k in ipairs({'north','east','south','west'}) do press(line,mode,k,44) end
    press(line,mode,'fine',86)
  elseif mode=='storm' then
    for i=1,2 do
      local line=row(f,'leads'..i)
      for j=1,3 do press(line,mode,3*(i-1)+j,90,'tip-lead') end
    end
  elseif mode=='corona' then
    bar(f,mode)
    local line=row(f,'actions')
    for _,k in ipairs({'fill','seal','vent'}) do press(line,mode,k,90) end
  end
  label(f,'feedback',nil,tip)
  label(f,'request',nil,L('tip-request'))
  label(f,'readings',nil,{'pnuc-helion.waves-tip'}).style.font_color=neutral
  body.add{type='line',direction='horizontal'}
  label(body,'delivery',L('delivery'),L('tip-delivery')).style.font_color=warn
end
function D.sync(f,mode,b,v)
  local d=T.dials(b,mode)
  for _,key in ipairs(sliders[mode] or {}) do
    local line=f['dial_'..key]
    if line.rail.slider_value~=d[key] then line.rail.slider_value=d[key] end
    line.read.caption=tostring(d[key])
  end
  if mode=='lens' then
    f.actions.key_fine.toggled=v.fine or false
    f.actions.key_fine.caption=L(v.fine and 'fine' or 'coarse')
  elseif mode=='storm' then
    for i=1,6 do
      local o=f[i<=3 and 'leads1' or 'leads2']['key_'..i]
      local other,linked=T.outlet(d,i)
      o.caption=L('lead',i,other);o.toggled=linked
    end
  elseif mode=='corona' then
    f.actions.key_fill.toggled=d.flow==1;f.actions.key_vent.toggled=d.flow==-1
  end
end
local function status(f,mode,b,d,sample,phase)
  local p=b.settings
  if mode=='beat' then
    if not sample then return L('waiting') end
    return L('mix',signed(d.cw-d.ccw),rounded(b.fusion.match*100))
  elseif mode=='stellarator' then
    local closed=T.winding(d)
    if closed<d.passes then return L('apart',closed,d.passes),warn end
    return L('loop',d.turns,d.passes),good
  elseif mode=='heart' then
    local t=T.clock(game.tick)
    f.trace.value=t;f.actions.key_strike.enabled=sample~=nil
    if not sample then return L('waiting') end
    return L('window',rounded(100*t)%100,rounded(phase)%100,p.phase%100),math.abs((t-phase/100+.5)%1-.5)<.026 and good or nil
  elseif mode=='lens' then
    return L('poles',p.freq,125-p.freq,p.phase%100,100-p.phase%100)
  elseif mode=='storm' then
    f.leads1.enabled=sample~=nil;f.leads2.enabled=sample~=nil
    if not sample then return L('waiting') end
    if d.links==6 then return L('circuit'),good end
    if d.miss or d.links==0 then return L(d.miss and 'miss' or 'chain',T.route(d)[d.links+1],d.links),d.miss and warn or nil end
    return L('follow',T.route(d)[d.links],d.links)
  elseif mode=='corona' then
    local level=T.pressure(d,game.tick);f.trace.value=level/125
    if not sample then return L('pressure',rounded(level)) end
    local hz=T.wind(level,d.returning)
    return L('edge',rounded(level),signed(hz-sample)),math.abs(hz-sample)<3 and good or nil
  end
end
function D.refresh(f,mode,b)
  local s,p=b.fusion,b.settings
  local sample,phase=T.sample(b)
  local d=T.dials(b,mode)
  local text,hue=status(f,mode,b,d,sample,phase)
  f.feedback.caption=text;f.feedback.style.font_color=hue or accent[mode]
  local freq=mode=='heart' and T.pulse(d.width) or d.freq
  local angle=d.phase or p.phase
  local approx=freq and (freq~=p.freq or angle%100~=p.phase%100)
  f.request.caption=approx and L('fit',p.freq,p.phase,freq,angle) or L('output',p.freq,p.phase)
  f.request.style.font_color=approx and warn or neutral
  f.readings.caption=sample and L('errors',frequency(s.beat*100),signed(s.phaseError*360),rounded(s.lock*100)) or L('no-wave')
  f.readings.style.font_color=sample and s.match>.85 and good or neutral
end
-- Preserve the common alarm and interlock hints. In a healthy hot vessel show
-- the next operation, not a second copy of the current stage name.
function D.hint(k,b)
  if k~='burn' and k~='sustain' and k~='resonance' then return end
  local s,p=b.fusion,b.settings
  local travel=s.travel
  if travel and (travel.freq or travel.phase) then
    local freq,phase=T.sample(b)
    if freq then
      return L('hint-moving',frequency(p.freq-freq),signed(((p.phase-phase+50)%100-50)*3.6))
    end
  end
  if k=='resonance' then return L('hint-resonance') end
  if s.match<.78 then return L('hint-align') end
  if p.amp<=38 or p.amp*s.match<=38 then return L('hint-raise') end
  return L('hint-settle')
end
return D

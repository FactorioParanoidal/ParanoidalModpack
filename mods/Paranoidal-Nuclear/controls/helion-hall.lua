-- The stationary machine is generated from radial sections: steel laminations,
-- insulation, split copper windings, field shoes and an external service walk.
local G=require('__Paranoidal-Nuclear__.controls.helion-geometry')
local P=require('__Paranoidal-Nuclear__.controls.helion-plasma')
local R=require('__Paranoidal-Nuclear__.controls.helion-reactor')
local T=require('__Paranoidal-Nuclear__.controls.helion-tuning')
local artists={}
for _,id in ipairs({'beat','stellarator','heart','lens','storm','corona'}) do
  artists[id]=require('__Paranoidal-Nuclear__.controls.torus.'..id)
end
local Hall={half=12,axis=G.offset,bed='pnuc-helion-bed'}
local sin,cos,abs,min,max=math.sin,math.cos,math.abs,math.min,math.max
local tau,color,arc=G.tau,G.color,G.arc
local function plate(r,c,v,a) return G.poly(r,color(c,a),v) end
local function ring(r,lo,hi,c,z,a,z2)
  return plate(r,c,arc(lo,hi,0,tau,144,z,z2),a)
end
local function repeatArc(r,n,lo,hi,w,c,offset,z,steps)
  local parts={};local d=tau/n
  for i=0,n-1 do
    local t=(i+(offset or 0))*d
    parts[#parts+1]=arc(lo,hi,t-w*d/2,t+w*d/2,steps or 2,z)
  end
  G.batch(r,color(c),parts)
end
local function deck(r)
  -- Recessed floor, sloping safety rails and bundled bus bars. Four mirrored
  -- equipment bays still leave the gate axis open at the top and bottom.
  for _,edge in ipairs({{0,0x344354},{.07,0x101822},{.27,0x242e3a},{.34,0x080f19},{.52,0x050a13}}) do
    local i,c=edge[1],edge[2];local x,y,z=16.78-i,11.65-i,7.53-i*.36
    plate(r,c,{{-x,-z},{-x,z},{-11.82,-y},{-11.82,y},{11.82,-y},{11.82,y},{x,-z},{x,z}})
  end
  local plates,slots,rails,bolts={},{},{},{}
  for _,dx in ipairs({-1,1}) do for _,dy in ipairs({-1,1}) do
    for k=0,3 do
      local x=(11.16+.42*k)*dx;local y=dy*7.76
      plates[#plates+1]={{x-.19,y+dy*1.35},{x+.19,y+dy*1.35},{x-.19,y-dy*1.53},{x+.19,y-dy*1.53}}
      rails[#rails+1]={{x-.08,y+dy*1.34},{x+.08,y+dy*1.34},{x-.08,y-dy*1.33},{x+.08,y-dy*1.33}}
      bolts[#bolts+1]=G.rect(x-.08,y+dy*1.08,.16,.12)
    end
    for k=1,20 do
      local x=dx*(11.94+.193*k);local y=dy*(10.88-.16*k)
      slots[#slots+1]={{x,y},{x-.16*dx,y},{x-.29*dx,y-.31*dy},{x-.45*dx,y-.31*dy}}
    end
  end end
  G.batch(r,color(0x1c2b3b),plates);G.batch(r,color(0x090f17),slots)
  G.batch(r,color(0x465269),rails);G.batch(r,color(0xa7885d),bolts)
end
local function floor(r)
  deck(r)
  for _,side in ipairs({-1,1}) do
    local x=side*14.64
    for k=0,3 do
      plate(r,k%2==0 and 0x182535 or 0x0c1724,G.rect(x-.26+.13*k,-5,.105,10))
    end
    local bars={}
    for i=-17,17 do bars[#bars+1]=G.rect(x-.59,.29*i,1.18,.081) end
    G.batch(r,color(0x263344),bars)
    for _,y in ipairs({-1,1}) do
      plate(r,0x526776,G.rect(x-.55,y*5.31,1.1,.063))
      plate(r,0x83aabd,G.rect(x-.29,y*5.47,.58,.057))
    end
  end
  ring(r,0,14.55,0x080f1d,-.34)
  ring(r,14.38,14.52,0x323d4d,-.33)
  repeatArc(r,64,14.31,14.49,.18,0x99805d,.5,-.33,1)
  ring(r,13.61,14.27,0x111f2a,-.27)
  repeatArc(r,144,13.69,14.28,.6,0x293848,0,-.27,1)
  ring(r,13.56,13.61,0x788b9d,-.35)
  ring(r,0,13.92,0x02060d,-.13)
  -- Recessed vacuum channel with insulator rings and index graduations.
  for _,v in ipairs({{4.9,12.41,0x0b1528},{5,12.16,0x192644},{5.21,11.9,0x0a1021},
    {5.55,11.46,0x040717},{7.9,9.42,0x0b0e22},{8.5,8.85,0x1d2541},{8.61,8.73,0x567093}}) do ring(r,v[1],v[2],v[3]) end
  repeatArc(r,144,5.08,5.82,.38,0x37536b,0,0,1)
  repeatArc(r,144,11.41,11.82,.31,0x4c6982,0,0,1)
  repeatArc(r,48,5.86,11.4,.032,0x182135,0,0,1)
end
local function observation(r)
  ring(r,0,4.42,0x101827)
  ring(r,3.83,4.27,0x202c38)
  repeatArc(r,72,3.87,4.24,.7,0x0b1420)
  ring(r,3.61,3.68,0x7d6953)
  ring(r,0,3.54,0x07121d)
  repeatArc(r,12,1,3.41,.94,0x142232,.5,0,6)
  ring(r,2.78,2.81,0x4c6275)
  -- A continuous peripheral track, with no spoke into the vacuum chamber.
  repeatArc(r,96,14.06,14.17,.54,0x8097a0,0,-.27,2)
  repeatArc(r,16,13.97,14.34,.067,0xf1ba59,0,-.27,1)
  -- Raised centre cap: axial magnetic lens, aperture markings and pilot light.
  for _,v in ipairs({{1.77,0x050a11,-.16},{1.68,0x485666,0},{1.54,0x192433,0},{1.42,0x9b694c,.05},
      {1.33,0x141d2a,.08},{1.11,0x495567,.09},{1.04,0x0b0e1e,.1},{.8,0x0a283a,.12},{.61,0x0a101c,.12}}) do
    plate(r,v[2],arc(0,v[1],0,tau,48,v[3]))
  end
  repeatArc(r,16,1.23,1.51,.45,0xd09564,.5,.1)
  repeatArc(r,8,.74,1.01,.75,0x518596,0,.13)
  plate(r,0xbfe9fd,arc(0,.15,0,tau,12,.15))
end
local function casing(r)
  ring(r,12.24,13.48,0x29313e,-.4)
  ring(r,13.38,13.46,0x7e8890,-.35)
  ring(r,13.14,13.32,0x080c14,-.27)
  ring(r,12.13,13.47,0x354352,.11)
  ring(r,13.4,13.48,0x94a9ae,.11)
  ring(r,12.13,12.21,0x0a141e,.13)
  ring(r,11.8,12.14,0x835337,.08);ring(r,11.81,11.9,0xeda66b,.13)
  ring(r,4.4,5.13,0x60452e,.09);ring(r,4.46,4.59,0xffbb79,.13)
  repeatArc(r,48,4.61,5.01,.84,0x141e2a,0,.14)
  repeatArc(r,48,4.70,4.91,.73,0x536677,0,.14)
  repeatArc(r,48,12.24,13.35,.95,0x101b26,.5,.14)
  repeatArc(r,48,12.36,13.27,.85,0x495868,.5,.15)
  repeatArc(r,48,12.38,13.20,.80,0x243241,.5,.17)
  repeatArc(r,48,12.65,13.11,.63,0x0c1620,.5,.18)
  repeatArc(r,240,12.7,13.05,.26,0x354659,.5,.2,1)
  repeatArc(r,48,12.46,12.55,.61,0x89a1ae,.5,.19)
  -- Paired C-shaped windings, with a narrow illuminated seam at each bank.
  for _,edge in ipairs({{11.35,13.83,.24},{4.14,5.97,.16}}) do
    local lo,hi,z=edge[1],edge[2],edge[3]
    local function bands(x,y,w,c,d,h)
      repeatArc(r,16,lo+x,hi-y,w,c,d or 0,z+(h or 0),4)
    end
    bands(-.13,-.09,.49,0x030711,0,-.43)
    bands(-.09,-.05,.46,0x192330,0,-.23)
    bands(0,0,.44,0x75909e,0,-.03)
    bands(.05,.06,.42,0x2b3c4b)
    bands(.15,.16,.34,0x0a111c)
    for _,sign in ipairs({-1,1}) do
      bands(.11,.12,.124,0x683824,sign*.109,.02)
      bands(.19,.18,.10,0xcb7941,sign*.109,.05)
      bands(.24,.23,.041,0xffc073,sign*.109-.017,.08)
      bands(.16,.18,.018,0xa0aeb3,sign*.192,.06)
    end
    bands(.27,.29,.07,0x26445a,0,.08)
    for j=1,3 do
      local mid=lo+(hi-lo)*(.13+.19*j)
      repeatArc(r,16,mid,mid+.06,.344,0x4d3025,0,z+.11,3)
    end
  end
  -- Shadow lips on the inner edges make the coils read as thick segments.
  repeatArc(r,16,11.17,11.42,.51,0x161b23,0,.24,4)
  repeatArc(r,16,11.13,11.22,.42,0x9ea8b0,0,.27,4)
  repeatArc(r,16,5.94,6.12,.47,0x101927,0,.2,4)
  repeatArc(r,16,6.05,6.13,.37,0x7f9cad,0,.23,4)
end
-- Recessed three-channel panel. All geometry is in the same local coordinates
-- as the machine, including the numeric readouts (no per-player GUI offsets).
local channels={
  {label='stability',normal=0x54f2ce,limit=.24},
  {label='load',normal=0x52caff,limit=.90},
  {label='wall',normal=0xffac68,limit=.72},
  {label='plasma-heat',normal=0xff9966,limit=1,span=1.5},
  {label='gas',normal=0x65ceff,limit=1,span=1.25},
  {label='fusion',normal=0xd49aff,limit=1,span=1.25}
}
local function instruments(r)
  r.instruments={}
  local function caption(x,y,value,scale)
    local o=rendering.draw_text{surface=r.surface,target={r.origin[1]+x,r.y+y},text=value,
      color={.82,.91,1},alignment='center',vertical_alignment='middle',
      font='default-semibold',scale=scale,render_mode='game'}
    r.draws[#r.draws+1]=o
    return o
  end
  local function panel(x,y,w,h,c) plate(r,c,G.rect(x,y,w,h)) end
  local function bezel(cx,y,h)
    panel(cx-3.38,y,6.76,h,0x40556a)
    panel(cx-3.33,y+.05,6.66,h-.10,0x111f2e)
  end
  bezel(-8.1,-11.03,2.69);bezel(8.1,-11.03,2.69)
  for i,spec in ipairs(channels) do
    local x=(i<=3 and -8.1 or 8.1)+((i-1)%3-1)*2.19
    panel(x-1.045,-10.91,2.09,2.44,0x070f19)
    panel(x-.93,-10.87,1.86,.035,0x52667b)
    local g={}
    r.instruments[i]=g
    caption(x,-10.54,{'pnuc-helion.'..spec.label},.84)
    g.reading=caption(x,-8.86,'',1.03)
    local slots={}
    for j=0,9 do G.append(slots,G.rect(x-.74,-9.30-.096*j,1.48,.065)) end
    plate(r,0x1e3244,slots)
    -- Gold marks denote warnings; silver marks denote nominal plasma values.
    g.span=spec.span or 1
    for _,side in ipairs({-1,1}) do
      panel(x+side*.86-.07,-9.28-.96*spec.limit/g.span,.14,.065,spec.span and 0xb7d9ec or 0xffc15f)
    end
    g.glow=plate(r,spec.normal,G.rect(x-.83,-10.26,1.66,1.1),0)
    g.bars=plate(r,spec.normal,slots,0)
    g.x=x
  end
  -- A two-by-two numeric block, with units in the fixed legends so changing
  -- the number of digits cannot shift the alignment or touch the lower rim.
  bezel(-8.1,8.96,2.20)
  local energy={};r.instruments.energy=energy
  for i,key in ipairs({'heat-mw','vessel-c','fuel-mw','yield-factor'}) do
    local x=-9.74+(i-1)%2*3.28;local y=9.06+math.floor((i-1)/2)*1.02
    local hue=({0x6fe7ff,0xffb871,0x62ebc9,0xc8adff})[i]
    panel(x-1.6,y,3.2,.96,0x070f19)
    panel(x-1.56,y+.09,.045,.78,hue)
    caption(x,y+.24,{'pnuc-helion.'..key},.76)
    energy[i]=caption(x,y+.68,'',1.02);energy[i].color=color(hue)
  end
  -- The two centre-zero rails mirror the outer and inner tuning marks.
  -- Wave capture uses the full width; an opposing wave fills it from the right.
  bezel(8.1,8.96,2.20)
  local waves={};r.instruments.waves=waves
  for i,key in ipairs({'Δf','Δφ',{'pnuc-helion.wave-lock'}}) do
    local x=8.1+(i-2)*2.19
    panel(x-1.045,9.06,2.09,2,0x070f19)
    panel(x-.93,9.11,1.86,.035,0x52667b)
    caption(x,9.46,key,.88)
    local slots={}
    for k=0,9 do G.append(slots,G.rect(x-.84+.17*k,9.92,.14,.28)) end
    plate(r,0x203449,slots)
    if i<3 then
      panel(x-.018,9.80,.036,.52,0xc0e4fa)
      for _,side in ipairs({-1,1}) do
        local edge=x+side*.92
        plate(r,0x647e94,{{edge,9.95},{edge,10.17},{edge-side*.068,10.06}})
      end
    end
    waves[i]={x=x,reading=caption(x,10.66,'',.98),
      glow=plate(r,0x86cfff,G.rect(x-.89,9.84,1.78,.44),0),bars=plate(r,0x86cfff,slots,0)}
  end
end
local function wave_rail(g,value,formatted,hue,level,bipolar)
  if g.value==value then return end
  g.value=value;g.reading.text=formatted;g.reading.color=color(hue)
  g.glow.color=color(hue,value==false and 0 or .14)
  g.bars.visible=level~=0
  if level==0 then return end
  local bars={};local count=abs(level)*(bipolar and 5 or 10)
  local dir=level<0 and -1 or 1
  local start=bipolar and g.x or g.x-dir*.85
  for j=0,math.ceil(count)-1 do
    local w=.14*min(1,count-j)
    G.append(bars,G.rect(start+dir*(j*.17+.015)-(dir<0 and w or 0),9.92,w,.28))
  end
  g.bars.vertices=bars;g.bars.color=color(hue)
end
local function waves(bank,s,live)
  if not live then
    for _,g in ipairs(bank) do wave_rail(g,false,'—',0x648097,0) end
    return
  end
  -- Give small errors more space near zero; the readouts remain unscaled.
  local freq=math.floor(s.beat*1000+.5);local phase=math.floor(s.phaseError*360+.5)
  local lock=math.floor(s.lock*100+.5)
  local function deflect(n,limit) return (n<0 and -1 or 1)*math.sqrt(min(1,abs(n)/limit)) end
  wave_rail(bank[1],freq,freq==0 and '0.0' or string.format('%+.1f',freq/10),
    abs(freq)<=10 and 0x73ffbf or 0x65dfff,deflect(freq,250),true)
  wave_rail(bank[2],phase,phase==0 and '0°' or string.format('%+d°',phase),
    abs(phase)<=5 and 0x73ffbf or 0xffc167,deflect(phase,180),true)
  wave_rail(bank[3],lock,lock..'%',lock<0 and 0xff7862 or lock>=38 and 0x73ffbf or 0xb99aff,
    max(-1,min(1,lock/100)),false)
end
local function indicate(g,value,warn,danger,normal)
  local n=math.floor(value*100+.5)
  local hue=danger and 0xff4937 or warn and 0xffce42 or normal
  if n==g.value and hue==g.hue then return end
  g.value,g.hue=n,hue
  g.reading.text=n..'%';g.reading.color=color(hue)
  local fill=G.unit(value/g.span)*10
  g.glow.color=color(hue,danger and .28 or warn and .18 or .09*fill/10)
  g.bars.visible=fill>0
  if fill>0 then
    local bars={}
    for j=0,math.ceil(fill)-1 do
      local h=.065*min(1,fill-j)
      G.append(bars,G.rect(g.x-.74,-9.235-.096*j-h,1.48,h))
    end
    g.bars.vertices=bars;g.bars.color=color(hue)
  end
end
local function indicator(r)
  r.banks={};r.faces={};r.rims={};r.burns={};r.rails={{},{}}
  for i=1,16 do
    local t=(i-1)*tau/16;local v={}
    for _,pair in ipairs({{11.76,13.39,.011,.41},{4.43,5.68,.016,.32},{11.02,11.12,.068,.25},
                          {6.11,6.19,.067,.21},{12.2,12.31,.102,.26}}) do
      local w,z=pair[3],pair[4];G.append(v,arc(pair[1],pair[2],t-w,t+w,5,z))
    end
    r.banks[i]=plate(r,0x3c7184,v)
    local face={}
    G.append(face,arc(11.13,13.2,t-.085,t+.085,6,.29))
    G.append(face,arc(4.59,6.11,t-.081,t+.081,6,.24))
    r.faces[i]=plate(r,0x477dd1,face,0)
    -- Reflected light also reads on daylight surfaces where point lights have
    -- little contrast. Glints run along both lips of each C-shaped winding.
    local rim={}
    G.append(rim,arc(11.13,11.23,t-.084,t+.084,5,.27))
    G.append(rim,arc(6.036,6.14,t-.079,t+.079,5,.23))
    for _,sign in ipairs({-1,1}) do
      local a=t+sign*.079
      G.append(rim,arc(11.24,12.19,a-.004,a+.004,1,.28))
      G.append(rim,arc(5.43,6.04,a-.007,a+.007,1,.22))
    end
    r.rims[i]=plate(r,0x9fffff,rim,0)
    r.burns[i]=plate(r,0x101318,arc(11.02,13.98,t-.103,t+.103,7,.22),0)
    for bank=1,2 do
      local x=bank==1 and -14.64 or 14.64
      local y=4.64-(i-1)*.605
      r.rails[bank][i]=plate(r,0x1b2b3b,G.rect(x-.44,y-.11,.88,.18))
    end
  end
  r.eye=plate(r,0x489cbd,arc(.29,.57,0,tau,48,.15))
  -- The central lens doubles as a phase comparator. Zero is at twelve
  -- o'clock. Frequency has stops, phase wraps continuously through ±180°.
  local up=-tau*.25
  plate(r,0xeaffff,arc(1.58,1.98,up-.038,up+.038,2,.15))
  r.tuner={plate(r,0x6dfaff,arc(1.12,1.54,up-.087,up+.087,4,.15)),
           plate(r,0xffbd49,arc(.66,1.01,up-.12,up+.12,4,.15))}
end
local function tune(r,s,show)
  local freq,phase=r.tuner[1],r.tuner[2]
  freq.visible=show;phase.visible=show
  if not show then return end
  local a=-tau*.25+max(-2.95,min(2.95,s.beat*12))
  local b=-tau*.25+s.phaseError*tau
  freq.vertices=arc(1.12,1.54,a-.087,a+.087,4,.15)
  phase.vertices=arc(.66,1.01,b-.12,b+.12,4,.15)
  freq.color=G.mix(0x6dfaff,0xffffff,1-abs(s.beat)*36)
  phase.color=G.mix(0xffbd49,0xffffff,1-abs(s.phaseError)*21)
end
function Hall.tile(x,y,legacy)
  local dx,ay=x+.5-G.offset,abs(y+.5)
  if abs(legacy and x+.5 or dx)<1.8 and ay>10 and ay<14 then return 'refined-concrete' end
  if abs(dx)>17 or ay>=12 or abs(dx)+ay>25 then return 'out-of-map' end
  if abs(dx)+ay>=23.5 or abs(dx)>16 or ay>11 then return 'refined-hazard-concrete-left' end
  local radius=math.sqrt(dx^2+(ay/G.tilt)^2)
  if radius<13.75 then return legacy and 'pnuc-gallery-well' or Hall.bed end
  return 'refined-concrete'
end
function Hall.shoe(i)
  local pos=G.shoe(i)
  return pos[1]+G.offset,pos[2]
end
function Hall.build(r)
  r.origin={r.x+G.offset,r.y}
  floor(r);observation(r);casing(r);indicator(r);P.build(r);instruments(r)
end
function Hall.frame(r,b,tick,force)
  local s=b.fusion
  -- A new discharge updates both the instruments and the flash on the same
  -- physics step as the HP write, even between normal display refreshes.
  local hit=(s.pulseTicks or s.breach) and s.arc==1 and r.optics.lastArc~=s.serial
  if hit then r.optics.lastArc=s.serial end
  if force or hit or tick%15==0 then
    local g=r.instruments
    indicate(g[1],s.margin,s.margin<.24,s.margin<.09 or s.hazard=='rupture',channels[1].normal)
    indicate(g[2],s.bus,s.bus>.9,s.bus>=1,channels[2].normal)
    indicate(g[3],s.wall,s.wall>.72,s.wall>.92,channels[3].normal)
    indicate(g[4],s.temp,false,false,channels[4].normal)
    indicate(g[5],s.mass,false,false,channels[5].normal)
    indicate(g[6],s.alpha,false,false,channels[6].normal)
    waves(g.waves,s,s.on and not b.block)
    if r.meter then
      g.energy[1].text=string.format('%.1f',b.heat)
      g.energy[2].text=tostring(math.floor(b.entity.temperature))
      g.energy[3].text=string.format('%.1f',b.fuelMW)
      g.energy[4].text=b.fuelMW>.01 and '×'..R.yield_text(b) or '—'
      local stage={'pnuc-helion.stage-'..R.stage(b)}
      r.meter.text=s.rupture and {'pnuc-helion.trip-clock',stage,string.format('%.1f',s.rupture/60)} or stage
      r.meter.color=(s.rupture or s.breach) and {1,.42,.23} or {.5,.9,1}
    end
  end
  local hot=s.ion>.004 or s.on and not b.block or s.arc>0
  if not force and not hit and tick%(hot and 3 or 12)~=0 then return end
  local active=hot and min(1,s.field*1.4) or .08
  local colorHot=s.trip and 0xff3420 or s.warning and 0xff9b35 or s.surge>.48 and 0xff74a6 or s.lock>.38 and 0xfff0ac or 0x5ff6ff
  local volume=s.surge>.48 and 0xff522d or 0x2698ff
  local reflection=s.trip and 0xff6547 or s.surge>.48 and 0xff9967 or s.lock>.38 and 0xffeba7 or 0x85eaff
  local artist=artists[T.mode()]
  if artist and not s.trip and s.surge<=.48 then
    volume,reflection=artist.volume,artist.rim
    if not s.warning and s.lock<=.38 then colorHot=artist.lamp end
  end
  for i,o in ipairs(r.banks) do
    local a=tau*(i-1)/16
    -- Double the travelling light, not the stationary illumination or speed.
    local peak=2*max(0,cos(a-(hot and s.angle or tick*.011)))^6
    local q=active*(.47+.38*s.ion)+peak*.24
    if s.on and not b.block and s.age<2.5 then q=.12+G.unit(s.age*1.3-(i-1)/7)*.8 end
    if s.trip or s.rupture or s.breach then q=.58+.16*sin(.075*tick);colorHot=0xff391e end
    local health=s.magnets[i]/10000
    r.burns[i].color=color(0x090c11,(1-health)*.93)
    o.color=G.mix(0x17334c,colorHot,q)
    local echo=2*G.unit(cos(3*(a-s.angle)+.42*sin(s.cycle)))^4
    r.faces[i].color=G.mix(0x9b58ff,volume,(s.temp-.4)*1.6,(.055+.21*peak+.09*echo+.18*s.surge)*s.ion)
    r.rims[i].color=color(reflection,(.21+.53*echo+.27*peak)*s.ion)
  end
  -- The left column shows field buildup; the right one is actual liner heat.
  if force or tick%6==0 then
    tune(r,s,s.on and not b.block and s.age>=1)
    for bank=1,2 do
      local value=(bank==1 and s.field or s.wall)*16
      for i,o in ipairs(r.rails[bank]) do
        local high=bank==1 and 0x5ceaff or i>12 and 0xff4332 or i>9 and 0xffc362 or 0x52cdbf
        o.color=G.mix(0x1b2b3b,high,value-i+1)
      end
    end
  end
  r.eye.color=G.mix(0x357693,colorHot,.13+active*.82)
  P.frame(r,s,s.actual or b.settings,tick,artist,b)
end
return Hall

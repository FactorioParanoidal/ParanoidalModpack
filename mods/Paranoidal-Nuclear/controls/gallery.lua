-- Shared physical pool. Only the reactor owns the layout and the burner.
local D=require('__Paranoidal-Nuclear__.controls.desk')
local M=require('__Paranoidal-Nuclear__.controls.zone-model')
local Z=require('__Paranoidal-Nuclear__.controls.zone')
local Hall=require('__Paranoidal-Nuclear__.controls.helion-hall')
local Magnets=require('__Paranoidal-Nuclear__.controls.helion-magnets')
local G={helion_axis=Hall.axis}
function G.half(t) return t==4 and Hall.half or 10+2*t end
local function point(r,x,y) return {r.x+x,r.y+y} end
local function own(r,o) r.draws[#r.draws+1]=o;return o end
local function sprite(r,name,pos,scale,layer,glow)
  return own(r,rendering.draw_sprite{surface=r.surface,sprite='pnuc-gallery-'..name,target=pos,
    render_layer=layer or 'lower-object',x_scale=scale,y_scale=scale,light_mode=glow and 'glow' or nil})
end
local function text(r,pos,caption,scale,color)
  return own(r,rendering.draw_text{surface=r.surface,target=pos,text=caption,color=color or {.83,.92,1},alignment='center',
    vertical_alignment='middle',font='default-semibold',scale=scale or .85,render_mode='game'})
end
local function line(r,a,b,w,c)
  return own(r,rendering.draw_line{surface=r.surface,from=a,to=b,width=w,color=c})
end
local function part(r,name,x,y,key)
  local e=assert(r.surface.create_entity{name='pnuc-gallery-'..name,position=point(r,x,y),force=r.host.force,snap_to_grid=false})
  r.parts[#r.parts+1]=e
  e.destructible=name=='magnet';e.minable_flag=false;e.operable=name=='magnet'
  local hit={entity=e,key=key,pos=point(r,x,y)}
  r.targets[e.unit_number]=hit;r.by_key[key]=hit
end
function G.target(r,e)
  if not (r and not r.building and not r.failed and not r.retired and e and e.valid and e.surface==r.surface and e.unit_number) then return end
  local hit=r.targets[e.unit_number]
  if hit and hit.entity==e then return hit end
end
local function pool(x,y,rx,ry) return ((x+.5)/rx)^2+((y+.25)/ry)^2<1.015 end
local function tile(r,x,y)
  if r.tier==4 then return Hall.tile(x,y) end
  local h=r.half;local rx,ry=h-4.15,h-5.2
  local ax,ay=math.abs(x+.5),math.abs(y+.5)
  if not (ax<=h and ay<=h and ax+ay<2*h-2.65 or ax<1.72 and ay<h+1.93) then return 'out-of-map' end
  if pool(x,y,rx,ry) then return 'pnuc-gallery-well' end
  if (ax>=h-1 or ay>=h-1 or ax+ay>=2*h-3.65) and ax>=1.72 or pool(x-1,y,rx,ry) or pool(x+1,y,rx,ry)
    or pool(x,y-1,rx,ry) or pool(x,y+1,rx,ry) then return 'refined-hazard-concrete-left' end
  return 'refined-concrete'
end
local function tiles(r)
  local list={}
  for y=-32,31 do for x=-32,31 do
    local i=#list+1
    -- Once a tile has been cleared we no longer own a replacement at that position.
    local name
    if r.cleanup_tiles then name=r.cleanup_tiles[i] or 'out-of-map' else name=tile(r,x,y) end
    list[i]={name=name,position=point(r,x,y)}
  end end
  return list
end
local steel={.27,.34,.39};local dark={.06,.08,.10};local gold={1,.66,.16}
-- PRS assembly datums: drum -> jaw pivot -> lifting eye -> rod foot.
-- Only the two telescopic guides stretch. The rigid rod never changes size.
local pivot,eye,foot,stroke=164/128,23/128,249/128,.46
local reach=pivot+eye+foot+stroke
local function gantry(r,x,y,drop,loaded)
  if r.cy~=y then r.bridge.target={r.x,y} end
  if r.cx~=x or r.cy~=y then r.hoist.target={x,y} end
  if r.drop~=drop then r.leaders.y_scale=1+drop/(120/128) end
  if r.cx~=x or r.cy~=y or r.drop~=drop then
    r.leaders.target={x,y+100/128+drop*.5}
    r.grip.target={x,y+pivot+drop}
  end
  if loaded then r.payload.target={x,y+pivot+drop+eye} end
  if r.loaded~=loaded then r.payload.visible=loaded end
  r.cx,r.cy,r.drop,r.loaded=x,y,drop,loaded
end
local function park(r) gantry(r,r.x-r.span+.6,r.y-r.park,0,false) end
local function rack_frame(r,x,y)
  for _,dx in ipairs({-.73,.73}) do line(r,point(r,x+dx,y-1.1),point(r,x+dx,y+.95),6,steel) end
  for _,dy in ipairs({-1,.88}) do line(r,point(r,x-.8,y+dy),point(r,x+.8,y+dy),7,dark) end
end
-- Centre lane is the transfer point. Side lanes display the reserve, not
-- travel targets: a full-width hoist would overrun the outboard stop there.
local lane={0,-.45,.45}
local function stock_position(pos,slot)
  return {pos[1]+lane[slot],pos[2]-.06}
end
local function rack_foot(pos)
  local p=stock_position(pos,1)
  p[2]=p[2]+.78*137.5/128 -- bottom edge of the centred stock sprite
  return p
end
local function fit_crane(r)
  local pos=point(r,0,0)
  if r.beams then
    -- Older halls stored the rail strokes alongside the rack frames. These
    -- are the only lines in the pool ledger; selection marks live separately.
    local keep={}
    for _,o in ipairs(r.draws) do
      if o.valid then
        if o.type=='line' or o==r.grip then o.destroy() else keep[#keep+1]=o end
      end
    end
    r.draws=keep;r.beams=nil;r.hook=nil
    for role,rack in pairs(r.racks) do
      local p=r.by_key[role].pos
      rack_frame(r,p[1]-r.x,p[2]-r.y)
      for j,o in ipairs(rack.rods) do
        o.sprite='pnuc-gallery-stock-'..role;o.target=stock_position(p,j)
        o.x_scale=.67;o.y_scale=.78
      end
    end
    -- Keep the actual cargo sprite and the original start tick mid-transfer.
    r.payload.x_scale=1;r.payload.y_scale=1
  else
    r.payload=sprite(r,'rod-fuel',pos,1,'higher-object-above')
  end
  for _,side in ipairs({-1,1}) do
    sprite(r,'guide-mk'..r.tier,point(r,side*r.span,-.375),1,'floor-mechanics')
  end
  r.bridge=sprite(r,'bridge-mk'..r.tier,pos,1,'higher-object-under')
  r.leaders=sprite(r,'leaders',pos,1,'train-stop-top')
  r.hoist=sprite(r,'hoist',pos,1,'above-inserters')
  r.grip=sprite(r,'grip',pos,1,'above-inserters')
  r.cx=nil;r.cy=nil
  park(r)
end
-- A vacant Helion plot keeps its repair targets and cleanup ledger. No static
-- meshes, mutable render handles, sounds or particle timers are kept alive.
function G.sleep(r)
  if r.tier~=4 then return end
  for _,o in ipairs(r.draws) do if o.valid then o.destroy() end end
  r.draws={};r.optics=nil;r.effects=nil;r.banks=nil;r.faces=nil;r.rails=nil;r.eye=nil;r.meter=nil
  r.rims=nil;r.tuner=nil;r.burns=nil;r.instruments=nil
  r.last=nil;r.visual_error=nil
end
local function illuminate(r,b,tick)
  Magnets.refresh_labels(b.fusion)
  Hall.build(r)
  for _,side in ipairs({-1,1}) do
    local gate=point(r,Hall.axis,side*(r.half-.25))
    sprite(r,side<0 and 'gate-n' or 'gate-s',gate,1.28,'floor-mechanics')
    text(r,gate,{'pnuc-gallery.exit'},.72)
  end
  for i=1,16 do
    local x,y=Hall.shoe(i)
    text(r,point(r,x,y),Magnets.label(i),.82,{.96,.97,1})
  end
  text(r,point(r,Hall.axis-14.64,-5.95),'B',.87,{.49,.86,1})
  text(r,point(r,Hall.axis+14.64,-5.95),'T',.87,{1,.74,.53})
  r.meter=text(r,point(r,Hall.axis,10.38),'',.88,{.5,.9,1})
  Hall.frame(r,b,tick,true)
end
function G.fusion_frame(r,b,tick,force)
  if r.viewers==0 or r.visual_error or r.retired then return end
  if r.optics and r.burns and r.instruments and r.instruments.waves and r.eye.valid then return Hall.frame(r,b,tick,force) end
  if r.optics then G.sleep(r) end
  local ok,err=pcall(illuminate,r,b,tick)
  if not ok then
    -- Keep the physical exit and controls usable after a failed first frame.
    G.sleep(r);r.visual_error=true;log('Helion hall '..r.id..' failed to initialise: '..tostring(err))
  end
end
local function windings(r,b)
  local targets={}
  for i=1,16 do
    local x,y=Hall.shoe(i)
    part(r,'magnet',x,y,i)
    targets[i]=r.by_key[i].entity
  end
  Magnets.bind(b.fusion,targets);r.walkway=2
end
-- Old plots had a walkable centre and a straight aisle. Move only occupants
-- standing on retired tiles; leave other rooms and outside players alone.
function G.refit(r,b)
  if r.walkway==2 or r.failed or r.building or r.retired or not r.surface.valid then return end
  local patch={}
  for y=-14,13 do for x=-12,16 do
    local name,previous=Hall.tile(x,y),Hall.tile(x,y,true)
    if name~=previous then
      local old=r.surface.get_tile(r.x+x,r.y+y).name
      if old==previous or not r.walkway and name==Hall.bed and old=='refined-concrete' then
        patch[#patch+1]={name=name,position=point(r,x,y)}
      end
    end
  end end
  local area={{r.x-18,r.y-14},{r.x+20,r.y+14}}
  local moved={}
  for _,body in pairs(r.surface.find_entities_filtered{area=area,type='character'}) do
    local pos=body.position;local x,y=pos.x-r.x,pos.y-r.y
    local retired=math.abs(y)>11.5 and x>=-2.5 and x<1.5
    if retired or Hall.tile(math.floor(x),math.floor(y))==Hall.bed then
      local dest=r.surface.find_non_colliding_position(body.name,point(r,Hall.axis,y<0 and -10.5 or 10.5),1,.25,false)
      if not dest or not body.teleport(dest) then
        -- No tiles changed. Undo earlier relocations in reverse order so a
        -- later obstructed landing cannot strand the rest of the visitors.
        for i=#moved,1,-1 do
          local old=moved[i]
          if old.body.valid and not old.body.teleport(old.position) then log('Helion: could not restore a visitor after a blocked refit') end
        end
        return
      end
      moved[#moved+1]={body=body,position=pos}
    end
  end
  G.sleep(r);r.surface.set_tiles(patch,false,false,false)
  if not r.walkway then windings(r,b);return end
  for _,e in ipairs(r.parts) do if e.valid then e.operable=true end end
  r.walkway=2
end
function G.build(r,b)
  local t=b.tier;local h=G.half(t)
  r.gallery=2;r.tier=t;r.half=h;r.host=b.entity
  r.parts={};r.targets={};r.by_key={};r.racks={};r.heads={};r.glows={};r.lenses={};r.numbers={};r.shown={}
  r.surface.set_tiles(tiles(r),false,false,false)
  if b.fusion then windings(r,b);return end
  text(r,point(r,0,-h+2.6),b.entity.localised_name,1.12)
  for _,side in ipairs({-1,1}) do
    sprite(r,side<0 and 'gate-n' or 'gate-s',point(r,0,side*(h-.25)),1.28,'floor-mechanics')
    text(r,point(r,0,side*(h-.25)),{'pnuc-gallery.exit'},.72)
  end
  r.span=h-3.35;r.park=h-4.55
  local count=t==1 and 3 or 4
  for i=1,count do
    local role=M.roles[i];local side=i%2==1 and -1 or 1
    local x,y=side*(h-1.72),i<=2 and -2.9 or 2.9
    part(r,'rack',x,y,role)
    rack_frame(r,x,y)
    local rack={label=text(r,point(r,x,y+1.36),'',.82,gold),rods={}}
    for j=1,3 do
      local o=sprite(r,'stock-'..role,stock_position(r.by_key[role].pos,j),.67,'object')
      o.y_scale=.78;rack.rods[j]=o
    end
    sprite(r,'socket-'..role,point(r,x,y-1.75),.7)
    r.racks[role]=rack
  end
  local pitch=({2.95,2.44,2.34})[t]
  for i,p in ipairs(D.geometry(t)) do
    local x,y=(p.x+p.y*.5)*pitch,.6+p.y*pitch*.84
    part(r,'shaft',x,y,i)
    r.glows[i]=sprite(r,'volume',point(r,x,y),1.8,'floor-mechanics',true)
    r.heads[i]=sprite(r,'socket-'..b.layout[i],point(r,x,y),1.25)
    r.lenses[i]=sprite(r,'wet-light',point(r,x,y),2.48,'lower-object-overlay',true)
    r.numbers[i]=text(r,point(r,x,y+.77),(t==1 and '' or string.char(64+b.config.cells[i].group))..i,.62)
  end
  r.meter=text(r,point(r,0,h-2.6),'',.94,{.43,.93,1})
  G.refresh(r,b)
end
-- Animation illustrates the committed change. The crane never owns fuel or locks a visit.
local travel,hold=72,30
local function ease(t) return t*t*(3-2*t) end
function G.motion(r,tick)
  -- A saved occupied hall can resume between refresh ticks.
  if not r.bridge then fit_crane(r) end
  local m=r.move;local elapsed=tick-m.start
  if elapsed>=3*travel+2*hold then r.move=nil;park(r);return end
  local leg=1+math.floor(elapsed/(travel+hold))
  local phase=elapsed%(travel+hold)
  local a,b=m[leg],m[leg+1]
  -- The two intermediate points are sockets/racks, the ends are drum positions.
  local y0=a[2]-(leg==1 and 0 or reach)
  local y1=b[2]-(leg==3 and 0 or reach)
  local w=ease(math.min(1,phase/travel))
  local drop=0
  if phase>travel then drop=stroke*ease(1-math.abs(2*(phase-travel)/hold-1))
  elseif leg==1 and m.drop then drop=m.drop*(1-ease(math.min(1,phase/(hold/2)))) end
  local loaded=elapsed>=travel+hold/2 and elapsed<2*travel+hold*1.5
  gantry(r,a[1]+(b[1]-a[1])*w,y0+(y1-y0)*w,drop,loaded)
end
function G.refresh(r,b)
  if b.fusion then return G.fusion_frame(r,b,game.tick,true) end
  if not r.bridge then
    fit_crane(r)
    if r.move then G.motion(r,game.tick) end
  end
  local c=b.config;local load=b.heat/math.max(1,b.nominal*(1+b.entity.neighbour_bonus))
  if b.ignition then
    local age=game.tick-b.ignition
    load=math.min(1,math.max(0,(age-Z.first_light+1)/(Z.full_light-Z.first_light+1)))
  elseif b.afterglow and game.tick<b.afterglow and c.duty>0 then load=math.max(load,1) end
  if r.revision~=b.rev then
    local first,role,source,destination
    for i,v in ipairs(b.layout) do
      local old=r.shown[i]
      if old and old~=v then
        -- A preset can change many sockets. Animate one actual transfer,
        -- not an arbitrary pair of first and last changed positions.
        if not first then first=i;role=old~='empty' and old or v end
        if old==role and not source then source=i end
        if v==role and not destination then destination=i end
      end
      r.shown[i]=v;r.heads[i].sprite='pnuc-gallery-socket-'..v
      local a=c.cells[i]
      r.heads[i].y_scale=1.25*(v=='rod' and (1-c.depth[a.group]*.005) or 1)
      r.numbers[i].color=a.stress>.8 and {1,.26,.12} or {.84,.94,1}
    end
    if first and r.viewers~=0 then
      local from,to=r.by_key[source or role],r.by_key[destination or role]
      if from and to then
        local pick=source and from.pos or rack_foot(from.pos)
        local put=destination and to.pos or rack_foot(to.pos)
        r.move={{r.cx,r.cy},pick,put,{r.x-r.span+.6,r.y-r.park},start=game.tick,drop=r.drop}
        r.payload.sprite='pnuc-gallery-rod-'..role
      end
    end
    for role,rack in pairs(r.racks) do
      local n=b.stock[role];rack.label.text='×'..n
      for i,o in ipairs(rack.rods) do o.visible=n>=i end
    end
    r.revision=b.rev
  end
  -- Existing halls keep their render objects across reloads.
  if not r.centered_glow then
    for i,glow in ipairs(r.glows) do
      glow.target=r.by_key[i].pos
      local lens=r.lenses[i];lens.target=r.by_key[i].pos;lens.x_scale=2.48;lens.y_scale=2.48
    end
    r.centered_glow=true;r.level=nil
  end
  if load~=r.level or r.lit_rev~=b.rev then
    for i,a in ipairs(c.cells) do
      local intensity=math.min(1,load*(a.contribution or 0)*(.38+.65*a.stress))
      local glow,lens=r.glows[i],r.lenses[i]
      glow.visible=intensity>0;lens.visible=glow.visible
      if glow.visible then
        glow.color={intensity,intensity,intensity,intensity};lens.color=glow.color
        glow.x_scale=2*(.52+intensity*.65);glow.y_scale=glow.x_scale
      end
    end
    r.level=load;r.lit_rev=b.rev
  end
  r.meter.text={'pnuc-zone.reading',string.format('%.1f',b.heat),math.floor(b.entity.temperature),math.floor(b.entity.neighbour_bonus*100+.5)}
end
function G.clear_selection(index)
  local marks=storage.pnuc_marks and storage.pnuc_marks[index]
  if marks then
    for _,o in ipairs(marks) do if o.valid then o.destroy() end end
    storage.pnuc_marks[index]=nil
  end
end
function G.mark(r,index,key,hover)
  G.clear_selection(index)
  if not (r and not r.building and not r.failed and not r.retired and r.surface.valid) then return end
  local marks={};storage.pnuc_marks=storage.pnuc_marks or {};storage.pnuc_marks[index]=marks
  local function ring(k,color,radius,width)
    local hit=r.by_key[k]
    if not (hit and hit.entity and hit.entity.valid) then return end
    marks[#marks+1]=rendering.draw_circle{surface=r.surface,players={index},target=hit.pos,color=color,radius=radius,width=width}
    return true
  end
  -- 'empty' is a GUI command, never a rack or socket.
  if key and key~='empty' then ring(key,gold,1,5) end
  if hover and ring(hover,{.44,1,.91},.87,3) then
    local cell=D.geometry(r.tier)[hover]
    if cell then for _,j in ipairs(cell.near) do ring(j,{.24,.7,.95},.76,1.7) end end
  end
end
function G.entities(r)
  local entities={};for _,e in ipairs(r.parts) do if e.valid then entities[#entities+1]=e end end
  return entities
end
function G.manifest(r)
  if not(r.surface and r.surface.valid) then return {ok=false,code='room-unavailable'} end
  return {ok=true,entities=G.entities(r),tiles=tiles(r)}
end
function G.erase(r,entities)
  local owned,reset=tiles(r),{}
  for _,t in ipairs(owned) do
    if t.name~='out-of-map' then
      if r.surface.get_tile(t.position).name~=t.name then return false end
      reset[#reset+1]={name='out-of-map',position=t.position}
    end
  end
  for _,e in ipairs(entities) do if e.valid and not e.destroy() then return false end end
  for _,o in ipairs(r.draws) do if o.valid then o.destroy() end end
  if #reset==0 then return true end
  local ok,err=pcall(r.surface.set_tiles,reset,false,false,false)
  -- set_tiles has no success result. Remember only the original expectations
  -- for non-void remnants, never adopt a foreign tile as our next manifest.
  local remaining={}
  for i,t in ipairs(owned) do
    if t.name~='out-of-map' and r.surface.get_tile(t.position).name~='out-of-map' then remaining[i]=t.name end
  end
  r.cleanup_tiles=remaining
  if not ok then error(err,0) end
  return not next(remaining)
end
return G

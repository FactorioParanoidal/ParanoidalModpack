-- Scratch for one draw call, shared by all rooms. All space is in tiles. The
-- native renderer copies a triangle strip on assignment; no particle objects,
-- generators, mutable paths or functions are put in storage.
local G=require('__Paranoidal-Nuclear__.controls.helion-geometry')
local Magnets=require('__Paranoidal-Nuclear__.controls.helion-magnets')
local T=require('__Paranoidal-Nuclear__.controls.helion-tuning')
local Bloom=require('__Paranoidal-Nuclear__.controls.torus.bloom')
local tau,unit,tilt=G.tau,G.unit,G.tilt
local sin,cos,abs,min,max,sqrt,floor=math.sin,math.cos,math.abs,math.min,math.max,math.sqrt,math.floor
local N=192
local M={N=N,tau=tau,tilt=tilt,unit=unit,mix=G.mix}
local function smooth(x) x=unit(x);return x*x*(3-2*x) end
M.smooth=smooth
local paths={}
function M.path(id)
  local v=paths[id]
  if not v then v={};for i=0,N do v[i]={} end;paths[id]=v end
  return v
end

-- The original pool is ordered back-to-front. Leave its magnetic lattice,
-- emergency glare and damage arcs in their original slots. Each submit spends
-- one of the intervening 68 polygons, regardless of the number of trails in it.
local vertices,arena={},{}
local count,layer,objects,light,room
M.clear=Bloom.finish
local function vertex(i,x,y)
  local v=arena[i]
  if not v then v={};arena[i]=v end
  v[1]=x;v[2]=y;vertices[i]=v
end
local function pair(x1,y1,x2,y2,first)
  if first and count>0 then
    local prev=arena[count]
    vertex(count+1,prev[1],prev[2]);vertex(count+2,x1,y1);count=count+2
  end
  vertex(count+1,x1,y1);vertex(count+2,x2,y2);count=count+2
end
M.pair=pair
local function pen(x,y,nx,ny,w,first)
  local dx,dy=nx*w,ny*w
  pair(x-dx,y-dy,x+dx,y+dy,first)
end
M.pen=pen
local function paint(hue,opacity)
  opacity=unit(opacity*light)
  if count>=4 and opacity>.002 then
    for i=#vertices,count+1,-1 do vertices[i]=nil end
    layer=layer+1
    local o=objects[layer]
    o.vertices=vertices;o.color=G.color(hue,opacity)
    if not o.visible then o.visible=true end
  end
  count=0
end
M.paint=paint
-- Follow a path in screen space, or shift it both radially and vertically in
-- the projected vessel. The relative thickness already includes the neck of a
-- damaged sector, ignition taper, gas loading and near/far perspective.
function M.offset(q,h,radial,z,width)
  q.x=h.x+h.ca*radial;q.y=h.y+h.sa*tilt*radial-z
  q.nx=h.nx;q.ny=h.ny;q.w=h.w*width
end
function M.shift(q,h,d,width)
  q.x=h.x+h.nx*d;q.y=h.y+h.ny*d
  q.nx=h.nx;q.ny=h.ny;q.w=h.w*width
end
local function ribbon(path,width,hue,opacity,step)
  if opacity*light<=.002 then return end
  for i=0,N,step or 1 do
    local h=path[i];pen(h.x,h.y,h.nx,h.ny,h.w*width)
  end
  paint(hue,opacity)
end
M.ribbon=ribbon
-- Translucent falloff sampled more coarsely than the emitting surface.
function M.aura(path,width,deep,mid,bright,alpha)
  Bloom.field(room,path,M,light)
  ribbon(path,width,deep,.018*alpha,2)
  ribbon(path,width*.87,deep,.032*alpha,2)
  ribbon(path,width*.75,deep,.049*alpha,2)
  ribbon(path,width*.64,mid,.071*alpha,2)
  ribbon(path,width*.55,mid,.091*alpha,2)
  ribbon(path,width*.47,mid,.12*alpha,2)
  ribbon(path,width*.39,bright,.123*alpha,2)
  ribbon(path,width*.31,bright,.158*alpha,2)
  ribbon(path,width*.23,bright,.19*alpha,2)
end
function M.tube(path,w,edge,core,alpha)
  ribbon(path,w*2.35,edge,.19*alpha,2)
  ribbon(path,w*1.6,edge,.34*alpha)
  ribbon(path,w,edge,.75*alpha)
  ribbon(path,w*.69,core,.68*alpha)
  ribbon(path,w*.37,0xfffcf4,.87*alpha)
end
-- Interpolation never draws a line between the loose ends of an igniting ring.
function M.at(path,u)
  local s=(M.open and unit(u) or u%1)*N;local k=min(N-1,floor(s));local f=s-k
  local a,b=path[k],path[k+1]
  return a.x+(b.x-a.x)*f,a.y+(b.y-a.y)*f,a.nx+(b.nx-a.nx)*f,a.ny+(b.ny-a.ny)*f,a.w+(b.w-a.w)*f
end
-- A moving, tapered reflection following an arbitrary fibre. Run in either
-- direction. Nine traces per batch here leave room for curved particle tips.
function M.trails(path,phase,width,hue,alpha,direction)
  for i=1,9 do
    local start=(i*.618034+phase*(.8+.085*(i%5)))%1
    local length=.035+.018*(i%4)
    if M.open then start=start*(1-length) end
    for j=0,10 do
      local u=j*.1;local along=start+(direction==-1 and 1-u or u)*length
      local x,y,nx,ny,w=M.at(path,along)
      pen(x,y,nx,ny,width*w*(.26+u)*sin(u*math.pi),j==0)
    end
  end
  paint(hue,alpha)
end
-- A lens flare is a small projected disc with a bright core and a four- or
-- six-ray diffraction star. Split effects from their background haloes so
-- different emitters can share a single draw call per depth.
function M.disc(x,y,rx,ry,n,inner)
  inner=inner or 0
  for i=0,n do
    local a=i*tau/n;local dx,dy=rx*cos(a),ry*sin(a)
    pair(x+inner*dx,y+inner*dy,x+dx,y+dy,i==0)
  end
end
function M.star(x,y,r,angle,arms,stretch)
  for i=0,arms-1 do
    local a=angle+i*tau/arms;local ca,sa=cos(a),sin(a)
    local reach=r*(i%2==0 and 1 or .59)
    pen(x,y,sa,-ca,r*.022,true)
    pen(x+ca*reach,y+sa*reach*stretch,sa,-ca,0)
  end
end
-- All dots use the first 'n' entries of the supplied array. A radius of
-- zero is intentional during a partial fill. Up to 16 emitters per layer.
function M.flares(dots,n,edge,core,alpha,arms)
  local intensity=alpha*(M.open and M.span/tau or 1)
  for j=1,2 do
    local scale=j==1 and .31 or .139
    for i=1,n do
      local v=dots[i];local r=v.r*scale
      M.disc(v.x,v.y,r,r*.79,12)
    end
    paint(j==1 and edge or core,intensity*(j==1 and .19 or .89))
  end
  for i=1,n do
    local v=dots[i]
    Bloom.flare(room,v,edge,core,intensity*light)
    M.star(v.x,v.y,v.r*1.43,v.angle or 0,arms or 4,.72)
  end
  paint(core,intensity*.84)
end
-- Filled by an artist for the lifetime of a single frame.
local emitters={}
function M.dot(i,x,y,r,angle)
  local v=emitters[i] or {};emitters[i]=v
  v.x=x;v.y=y;v.r=r;v.angle=angle
end
M.dots=emitters

-- Shared camera/physical displacement. The six artists own the actual curves,
-- not merely a palette over the three standard braids. Index 0 is magnet 01.
local function guide(s,p,t,flow,cycle,scar,span,warm)
  local path=M.path(0)
  local radius=G.radius+(p.radius-50)*.017
  local shift=.67*s.drift;local lift=(p.lift-50)*.016
  local rough=.027+.31*unit(.35-s.margin)+.14*s.strain+.048*s.surge
  local thickness=(.13+.87*warm)*(.72+.42*s.mass+.15*p.radius*.01)*(.84+.05*M.match+.11*M.lock)
  local escape=s.breach and (1-s.breach/Magnets.evacuation) or 0
  local swell=.061*(p.delta-36)*.01
  for i=0,N do
    local u=i/N;local a=u*span-.25*tau;local ca,sa=cos(a),sin(a)
    local scale=1/sqrt((tilt*ca)^2+sa^2)
    local h=path[i];h.a=a;h.ca=ca;h.sa=sa;h.nx=tilt*ca*scale;h.ny=sa*scale
    local rho=radius+rough*(sin(3*a+flow)+.6*cos(7*a-2*t))+swell*sin(2*a+cycle)
    local w=thickness*(.96+.16*sa+.045*cos(3*a-flow)+.035*sin(cycle))
    if s.loss>0 then
      local sector=(a/tau*16)%16;local j=floor(sector)
      local weak=s.weak[j+1]+(s.weak[(j+1)%16+1]-s.weak[j+1])*smooth(sector-j)
      rho=rho+weak*s.ion*(.52+.16*sin(flow*4-7*a))
    end
    if scar>0 then
      local q=unit(cos(a-s.contact))
      rho=rho+(.57+escape*2.7)*q^14*scar
      w=w*(1-.96*q^17*smooth(scar*1.7))
    end
    if span<tau then w=w*(.12+.88*smooth(min(u,1-u)*30)) end
    h.x=ca*rho+shift;h.y=tilt*sa*rho-lift+rough*(.6*sin(6*a+flow)+.3*sin(13*a-3*t))
    h.w=w
  end
  return path
end
function M.render(artist,b,r,s,p,tick,span,warm,brightness,flow,cycle,scar,lock)
  count,layer,objects,light=0,3,r.effects,brightness
  local t=tick/60
  M.open=span<tau;M.span=span;M.volume=artist.volume
  M.flow=flow;M.t=t;M.cycle=cycle;M.lock=lock
  M.match=smooth(max(0,s.match));M.warm=warm;M.tick=tick
  M.heat=unit((s.temp-.24)/.94);M.surge=s.surge
  local hub=guide(s,p,t,flow,cycle,scar,span,warm)
  room=r
  artist.draw(hub,s,p,T.dials(b,artist.id),b)
  Bloom.finish(r);room=nil
  -- Shorter scenes must not leave the previous scene's particles on screen.
  for i=layer+1,#objects-#r.optics.glare-#r.optics.fault do
    if objects[i].visible then objects[i].visible=false end
  end
  objects=nil
  if s.strike and not M.open then return hub[(Magnets.number(s.strike)-1)*N/16] end
end
return M

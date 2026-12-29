-- Optical engine. No animation sheets, random numbers or view-specific simulation.
-- One mesh pool per occupied hall; reused paths keep Lua allocation off the vertex loop.
local G=require('__Paranoidal-Nuclear__.controls.helion-geometry')
local Mesh=require('__Paranoidal-Nuclear__.controls.torus.mesh')
local P={}
local sin,cos,abs,min,max,sqrt=math.sin,math.cos,math.abs,math.min,math.max,math.sqrt
local tau,unit,mix=G.tau,G.unit,G.mix
local function smooth(x) x=unit(x);return x*x*(3-2*x) end
local period=require('__Paranoidal-Nuclear__.controls.helion-model').period
local Magnets=require('__Paranoidal-Nuclear__.controls.helion-magnets')
local N=144
local function group(r,n)
  local t={}
  for i=1,n do
    local o=G.poly(r,{0,0,0,0},{{0,0},{.01,0},{0,.01}})
    o.visible=false;t[i]=o;r.effects[#r.effects+1]=o
  end
  return t
end
function P.build(r)
  r.effects={}
  local m={lightOrigin=r.origin};r.optics=m
  m.light={}
  for j=1,8 do
    local pos=G.xy((j-.5)*tau/8,G.radius)
    local o=rendering.draw_light{surface=r.surface,target={r.origin[1]+pos[1],r.origin[2]+pos[2]},
      sprite='utility/light_medium',minimum_darkness=0,scale=1.35,intensity=.03,color={.3,.4,1}}
    m.light[j]=o;r.draws[#r.draws+1]=o
  end
  m.lattice=group(r,3)
  m.halo=group(r,11);m.back=group(r,4);m.cloud=group(r,8);m.flux=group(r,3)
  m.strand={};for i=1,3 do m.strand[i]=group(r,6) end
  m.ridge=group(r,3);m.silk=group(r,8);m.flow=group(r,5);m.flare=group(r,4);m.sparks=group(r,4)
  m.glare=group(r,8);m.fault=group(r,16)
  m.impactLight=rendering.draw_light{surface=r.surface,target=r.origin,
    sprite='utility/light_medium',minimum_darkness=0,scale=1.5,intensity=0,color={.77,.92,1}}
  r.draws[#r.draws+1]=m.impactLight
end
-- Rendering copies vertices at assignment. Never put this mutable, room-local
-- scratch in storage, or read from it before filling all vertices after load.
local buffers={}
local function buffer(n)
  local v=buffers[n]
  if not v then v={};for i=1,n do v[i]={0,0} end;buffers[n]=v end
  return v
end
local function put(v,i,x,y) local q=v[i];q[1]=x;q[2]=y end
local function transparent(o,c)
  if c[4]>.002 then return false end
  if o.visible then o.visible=false end
  return true
end
local function paint(o,v,c)
  o.vertices=v;o.color=c
  if not o.visible then o.visible=true end
end
local function draw(o,v,c)
  if not transparent(o,c) then paint(o,v,c) end
end
local function hide(arr) for _,o in ipairs(arr) do if o.visible then o.visible=false end end end
local function ribbon(o,path,w,c,step)
  -- A discarded strip has no vertices to submit. Its next use refills the buffer.
  if transparent(o,c) then return end
  -- The diffuse envelope needs half the samples of the narrow braids.
  step=step or 1
  local v=buffer(2*N/step+2);local k=1
  for i=0,N,step do
    local a=path[i];local t=w*a.w;local x,y=a.x,a.y;local dx,dy=t*a.nx,t*a.ny
    put(v,k,x-dx,y-dy);put(v,k+1,x+dx,y+dy);k=k+2
  end
  paint(o,v,c)
end
local function path()
  local p={};for i=0,N do p[i]={} end;return p
end
local hub,coil,crest
local function orbit(s,p,t,span,warm,focus,phase,cycle,scar)
  if not hub then
    hub=path();coil={path(),path(),path()};crest={path(),path(),path()}
  end
  local ecc=.73+p.elong*.0063
  local radius=G.radius+(p.radius-50)*.017
  local shift=.67*s.drift;local lift=(p.lift-50)*.016
  local delta=(p.delta-36)*.012
  local pitch=p.pitch*.01;local ion=s.ion
  local rough=.04+.19*unit(.34-s.margin)+.07*(1-focus)+.17*s.strain+.035*s.surge
  local breath=1+.082*sin(cycle)*p.amp*.01+.022*sin(phase*3)
  local thickness=(.052+1.02*warm)*(.78+.36*s.mass+.23*(p.radius*.01))*breath
  local split=.20+.43*ion-.27*focus+.10*s.surge
  local alpha=s.alpha;local torsion=2.2*sin(phase*.5)*pitch
  local a0=-tau*.25
  local escaping=s.breach and (1-s.breach/Magnets.evacuation) or 0
  local pinch=scar>0 and smooth(scar*1.7)
  for i=0,N do
    local u=i/N;local a=a0+u*span;local ca,sa=cos(a),sin(a)
    local factor=1/sqrt((G.tilt*ca)^2+sa^2)
    local nx,ny=G.tilt*ca*factor,sa*factor
    local plume=unit(cos(a-s.contact))^14*scar
    -- An unpowered sector is fixed in the casing, not in the rotating flow.
    local sector=(a/tau*16)%16;local j=math.floor(sector)
    local weak=s.weak[j+1]+(s.weak[(j+1)%16+1]-s.weak[j+1])*smooth(sector-j)
    local kink=weak*ion*(.52+.16*sin(phase*4-7*a))
    local rho=radius+rough*(.69*sin(3*a+phase)+.52*cos(2*a-2*phase)+.21*sin(9*a-2*t))
      +.16*delta*sin(2*a+cycle)+(.57+escaping*2.7)*plume+.4*s.strain*sin(a-phase)+kink
    local x=ca*rho+shift;local y=G.tilt*sa*rho-lift+rough*(.61*sin(6*a+phase)+.22*sin(13*a-t*3))
    local w=thickness*(.95+.155*sa+.098*cos(3*a-2*phase)+rough*(.35*sin(11*a+t*3)+.2*cos(17*a-3*t))+.28*plume)
    if span<tau then w=w*(.24+.76*smooth(min(u,1-u)*30)) end
    if scar>0 then
      -- Stretch the original .018 chord profile threefold along the orbit.
      -- Fold first so even a hit at 01 pinches both ends of the same loop.
      local distance=abs((a-s.contact+tau*.5)%tau-tau*.5)
      local neck=1-smooth((1-cos(distance/3))/.018)
      w=w*(1-.96*neck*pinch)
    end
    local h=hub[i];h.x=x;h.y=y;h.nx=nx;h.ny=ny;h.w=w;h.ca=ca;h.sa=sa
    -- Closed helical braids. Integer winding count; vary the shear continuously
    -- so both position and slope still agree at the join after a slider change.
    local base=3*a+phase+.51*sin(5*a-phase)+.16*sin(11*a+t*1.7)+torsion*sin(a)+pitch*sin(2*a-phase)
    local spacing=split*w
    local glintOffset=.31+.12*sin(6*a-phase)
    for j=1,3 do
      local f=coil[j][i];local q=base+tau*j/3
      local vertical=sin(q)
      local radial=cos(q+delta*vertical)
      local d=spacing*radial;local z=spacing*ecc*vertical
      local near=.78*sa*radial+G.tilt*vertical
      f.x=x+d*ca;f.y=y+d*sa*G.tilt-z*.83
      f.w=w*(.28+.09*alpha+.029*sin(8*a-t*4+j)+.11*focus)*(.95+.29*near)
      f.nx=nx;f.ny=ny
      -- Surface glints reappear on the near side of each helical revolution.
      local glint=crest[j][i];local side=glintOffset*f.w
      glint.x=f.x+side*nx;glint.y=f.y+side*ny
      glint.nx=nx;glint.ny=ny;glint.w=.13*f.w*unit(.16+near*1.35)
    end
  end
end
local function tail(v,i,x,y,nx,ny,w)
  local dx,dy=nx*w,ny*w
  put(v,i,x-dx,y-dy);put(v,i+1,x+dx,y+dy)
end
local function join(v,i)
  if i==1 then return end
  local a,b=v[i-3],v[i];put(v,i-2,a[1],a[2]);put(v,i-1,b[1],b[2])
end
-- Only the sample index determines these two profiles. Initialise lazily so
-- a world with no occupied hall does not calculate any animation samples.
local rise12,threadTaper
local threadSteps=15
local function rises()
  if not rise12 then
    rise12={}
    for k=0,12 do rise12[k]=sin(math.pi*(k/12)) end
  end
  return rise12
end

-- Flux paths bridge the two faces of every magnet. Most visible during the
-- coil ramp; they remain behind the luminous envelope rather than cutting it.
local function magnetic(m,s,p,phase)
  if s.field<.007 then hide(m.lattice);return end
  local field=unit(1.48*s.field);local depth=.27+field*(.7+p.elong*.003)
  local profile=rises()
  for l=1,3 do
    local v=buffer(16*28-2);local side=l-2
    local pitch=(p.pitch-42)*.0027+.062*side
    for n=0,15 do
      local a=tau*n/16;local left=1+n*28
      local pulse=unit(cos(phase-a))^6
      local width=(.012+.021*pulse)*field*unit(s.magnets[n+1]/3400)
      local bend=pitch+.023*sin(phase*2-a)
      for k=0,12 do
        local rise=profile[k]
        local t=a+rise*bend
        local radius=6.11+5.02*(k/12)
        local ca,sa=cos(t),sin(t)
        local x=radius*ca;local y=G.tilt*radius*sa-.22-side*depth*rise
        tail(v,left+2*k,x,y,-sa,ca,width*(1-.59*rise))
      end
      join(v,left)
    end
    draw(m.lattice[l],v,mix(0x9e5fff,0x68f7ff,l*.29,field*(.72-.45*s.ion)))
  end
end
-- A strip contains multiple tapered field filaments, separated by degenerate
-- triangles. No entities or render objects are spawned as particles move.
local function threads(m,p,t,span,light,hot,phase,cycle)
  local dshape=(p.delta-50)*.012;local height=.65+p.elong*.0045
  local travelPhase=.072*t+.089*phase;local winding=.53+p.pitch*.012
  local count,steps=14,threadSteps
  if not threadTaper then
    threadTaper={}
    for j=0,steps do threadTaper[j]=sqrt(max(0,sin((j/steps)*math.pi))) end
  end
  for layer=1,12 do
    local outside=layer<=4
    local v=buffer(count*(2*steps+4)-2)
    for n=1,count do
      local id=layer*count+n;local left=1+(n-1)*(2*steps+4)
      local extent=(outside and .18 or .093)+.046*sin(id*3.35)
      local begin=(id*.61803398875+travelPhase*(.33+.045*(id%7)))%1
      if span<tau then begin=begin*(1-extent) end
      local spread=outside and 1.17+.54*(id%4)/3 or .25+.78*(id%9)/8
      local width=(outside and .016 or .012+(id%5)*.006)*(.65+.37*hot)
      local turns,offset=3+id%3,phase*(.76+.05*(id%4))
      for j=0,steps do
        local u=j/steps;local along=begin+u*extent
        local travel=(span==tau and along%1 or min(.999999,along))*N
        local k=math.floor(travel);local f=travel-k
        local lo,hi=hub[k],hub[k+1]
        local x=lo.x+(hi.x-lo.x)*f;local y=lo.y+(hi.y-lo.y)*f
        local ca=lo.ca+(hi.ca-lo.ca)*f;local sa=lo.sa+(hi.sa-lo.sa)*f
        local angle=along*span
        local q=angle*turns+winding*sin(angle*3-cycle)*.42+id*1.97+offset+.37*sin(6*angle+phase)
        local size=(lo.w+(hi.w-lo.w)*f)*spread
        local sq=sin(q)
        local d=size*cos(q+dshape*sq);local z=size*height*sq
        local w=width*threadTaper[j]*unit(size*15)
        tail(v,left+2*j,x+d*ca,y+d*sa*G.tilt-z,lo.nx,lo.ny,w)
      end
      join(v,left)
    end
    local obj=outside and m.back[layer] or m.silk[layer-4]
    local c=outside and mix(0x9565fb,0x68fffa,hot,.58*light) or
      mix(layer%3==0 and 0xff98e8 or 0x58a5ff,0xfffffb,.29+.57*(layer%4)/3,(.43+.13*(layer%4))*light)
    draw(obj,v,c)
  end
end
local function streaks(m,flow,t,span,light,focus)
  local full=span==tau
  local profile=rises()
  for layer=1,5 do
    local v=buffer(8*28-2)
    local width=.027+.026*focus+.006*layer
    for n=1,8 do
      local id=layer*8+n;local left=1+(n-1)*28
      local start=(id*.381966+t*(.197+.023*(id%4))+.055*flow)%1
      if not full then start=start*.92 end
      local len=.028+.006*(id%8)
      local ar=coil[(id%3)+1]
      for j=0,12 do
        local u=j/12;local q=((start+u*len)%1)*N;local k=math.floor(q);local f=q-k
        local h,g=ar[k],ar[k+1]
        local w=width*profile[j]*(u+.4)
        tail(v,left+2*j,h.x+(g.x-h.x)*f,h.y+(g.y-h.y)*f,h.nx,h.ny,w)
      end
      join(v,left)
    end
    draw(m.flow[layer],v,mix(0xddfaff,0xffefb5,focus*layer/5,.85*light))
  end
end
local flareAlpha={.12,.18,.38,.9}
local function knots(m,phase,t,light,focus,span)
  for l=1,4 do
    local v=buffer(3*44-2)
    for j=1,3 do
      local at=(phase/tau+j/3)%1*N
      local k=math.floor(at);local f=at-k
      local lo,hi=hub[k],hub[k+1]
      local x,y=lo.x+(hi.x-lo.x)*f,lo.y+(hi.y-lo.y)*f
      local power=.32+.85*unit(cos(t*1.6+j))^6+.35*focus
      if span<tau then
        local tip=hub[j==1 and N or 0];x,y=tip.x,tip.y;power=j==1 and 1.3 or .16
      end
      local half=(.116+(4-l)*.22)*power
      local left=1+(j-1)*44
      for i=0,20 do
        local a=i*tau/20;put(v,left+2*i,x,y)
        local ca=cos(a)
        local spike=l==4 and 1+8*ca^12 or 1.32
        put(v,left+2*i+1,x+half*ca*spike,y+half*sin(a)*(l==4 and .38 or .88))
      end
      join(v,left)
    end
    draw(m.flare[l],v,mix(0x70c9ff,0xfff7ce,l*.24,light*flareAlpha[l]))
  end
  for layer=1,4 do
    local v=buffer(16*6-2)
    for j=1,16 do
      local id=j+layer*16;local left=1+(j-1)*6
      local u=(id*.794+t*(.42+.034*(id%9)))%1
      local along=((id*.382+t*.076+u*.068)%1)*N;local k=math.floor(along)
      local h,g,f=hub[k],hub[k+1],along-k
      local d=(id%2==0 and 1 or -1)*(h.w+(g.w-h.w)*f+.25+u*1.17)
      local x=h.x+(g.x-h.x)*f+(h.nx+(g.nx-h.nx)*f)*d
      local y=h.y+(g.y-h.y)*f+(h.ny+(g.ny-h.ny)*f)*d
      local w=(.023+.015*(id%3))*sin(math.pi*u)
      put(v,left,x-w*2*h.ny,y+w*2*h.nx);put(v,left+1,x+w*h.nx,y+w*h.ny)
      put(v,left+2,x-w*h.nx,y-w*h.ny);put(v,left+3,x+w*2*h.ny,y-w*2*h.nx)
      join(v,left)
    end
    draw(m.sparks[layer],v,mix(0x63acff,0xffdf9a,layer%2,.88*light))
  end
end
-- A local flash, not a screen overlay. The same strip pool works in daylight
-- and at night. Only the struck winding gets a point light.
local function flare(o,x,y,radius,ring,c)
  if transparent(o,c) then return end
  local v=buffer(66)
  for i=0,32 do
    local a=i*tau/32;local dx,dy=cos(a)*radius,sin(a)*radius*.8
    put(v,2*i+1,x+ring*dx,y+ring*dy);put(v,2*i+2,x+dx,y+dy)
  end
  paint(o,v,c)
end
local forks={0,5,8,2,12}
local function fault(m,s,p,t,scar,loop,root)
  local f=m.fault
  if not s.strike or scar<=0 then
    if m.impact then hide(f);hide(m.glare);m.impactLight.intensity=0;m.impact=nil end
    return
  end
  local hit=s.contact;local y=G.shoe(s.strike)
  if loop then root=hub[(Magnets.number(s.strike)-1)*N/16] end
  local x=G.xy(hit,G.radius+(p.radius-50)*.017,(p.lift-50)*.016)
  x[1]=x[1]+.67*s.drift
  if root then x[1],x[2]=root.x,root.y end
  local dx,dy=y[1]-x[1],y[2]-x[2];local length=max(.1,sqrt(dx*dx+dy*dy))
  local nx,ny=-dy/length,dx/length
  local escape=s.breach and (1-s.breach/Magnets.evacuation) or 0
  local elapsed=1-scar
  local flash=s.breach and .76+.24*sin(t*12) or scar^6
  local arc=unit(1.5*scar-.5)^.56
  if m.impact~=s.strike then
    m.impact=s.strike;m.impactLight.target={m.lightOrigin[1]+y[1],m.lightOrigin[2]+y[2]}
  end
  m.impactLight.intensity=.22*scar+.78*flash
  -- Layer low-opacity shells to soften the flash against the winding.
  for i,o in ipairs(m.glare) do
    local a=i/8
    flare(o,y[1],y[2],(3.77-2.67*a)*(.8+.2*flash),0,
      mix(0x4836ff,0x68ebff,a,(.012+.16*a*a)*(.45*arc+.55*flash)))
  end
  for i=1,3 do
    flare(f[i],y[1],y[2],(1.16-.24*i)*(.92+.26*flash),0,
      mix(0xffb862,0xfffcde,i/3,(.12+.099*i)*arc))
  end
  -- The escaping jet only grows past the casing during irreversible failure.
  for j=1,3 do
    local v=buffer(66)
    for k=0,32 do
      local u=k/32;local d=u*(length+escape*8.6)
      local flicker=.12*sin(33*u-t*31)+.17*sin(16*u+t*15)
      local bend=u*(flicker+.58*sin(t*12-3*u))
      local w=(4-j)*(.23+escape*.55)*(.87+flicker)*(1-u^.84)
      tail(v,1+2*k,x[1]+d*dx/length+nx*bend,x[2]+d*dy/length+ny*bend,nx,ny,w)
    end
    draw(f[3+j],v,mix(0xff3519,0xfffadb,(j-1)*.5,(.32+.14*j)*scar))
  end
  -- Two incandescent traces race along the copper lips of the struck shoe.
  for i=1,2 do
    local v=buffer(34);local sign=i==1 and 1 or -1
    local reach=.11+.18*elapsed+.035*sin(17*t+sign)
    for k=0,16 do
      local u=k/16;local a=hit+sign*u*reach
      local d=12.58+.11*sin(17*u+24*t+sign)
      local w=(1-u)^1.6*(.52+.12*sin(t*31+u*9))
      local ca,sa=cos(a),sin(a)
      tail(v,1+2*k,d*ca,d*sa*G.tilt-.24,ca,sa*G.tilt,w)
    end
    draw(f[6+i],v,G.color(0xff9a32,.96*scar))
  end
  -- Separate trails and white-hot tips. A fan expands once per model hit.
  for layer=1,2 do
    local v=buffer(72*6-2)
    for i=1,72 do
      local left=1+(i-1)*6;local q=hit+((i*.618034+hit)%1-.5)*4.27
      local vx,vy=cos(q),sin(q)*G.tilt
      local age=s.breach and (i*.618+t*(1.9+(i%5)*.24))%1 or unit(elapsed*1.13+.045-(i%6)*.029)
      local d=age*(3.24+(i%8)*.62+escape*3.1)
      local len=(.25+.26*(i%4))*(1-age)*(layer==1 and 1 or .56)
      local w=(layer==1 and .083 or .035)*(1-age)
      local x0,y0=y[1]+d*vx,y[2]+d*vy+age*age*.79
      tail(v,left,x0-len*vx,y0-len*vy,-vy,vx,w*.1)
      tail(v,left+2,x0,y0,-vy,vx,w);join(v,left)
    end
    draw(f[8+layer],v,G.color(layer==1 and 0xff7428 or 0xfffed4,smooth(scar*2)))
  end
  -- Split from different knots on one leader, never detach the tips from the
  -- winding. Compute each path once, then trace its corona and white core.
  local seed=math.floor(t*17)+s.strike*13
  local spine=buffer(125)
  for branch=0,4 do
    local fork=forks[branch+1];local sign=branch%2==0 and 1 or -1
    for i=0,24 do
      local q=seed+branch*47+i*3.23
      local d
      if branch>0 then
        local f=max(0,(i-fork)/(24-fork))
        d=spine[i+1][1]+sin(f*math.pi)*(sign*(.39+.20*branch)+.35*sin(q*q)+.2*sin(17*f+branch))
      else
        local u=i/24
        d=(.24*sin(19*u+seed)+.13*sin(42*u+seed*3)+.12*sin(q*q))*sin(math.pi*u)
      end
      put(spine,branch*25+i+1,d,.82+.22*sin(q*19))
    end
  end
  for j=1,3 do
    local v=buffer(5*52-2)
    for branch=0,4 do
      local left=1+branch*52
      local w=(j==1 and .39 or j==2 and .17 or .086)/(1+branch*.8)
      for i=0,24 do
        local u=i/24;local knot=spine[branch*25+i+1];local d=knot[1]
        tail(v,left+2*i,x[1]+dx*u+nx*d,x[2]+dy*u+ny*d,nx,ny,w*knot[2])
      end
      join(v,left)
    end
    draw(f[10+j],v,G.color(j==1 and 0x7160ff or j==2 and 0x64dfff or 0xffffff,
      j==1 and .38*arc or j==2 and .69*arc or unit(1.6*arc)))
  end
  -- Local pressure wave and a short diffraction cross at the point of impact.
  flare(f[14],y[1],y[2],.88+elapsed*3.7,.974,G.color(0xa6eeff,.73*scar^2))
  local v=buffer(8*6-2)
  for i=0,7 do
    local a=i*tau/8;local vx,vy=cos(a),sin(a);local k=1+6*i
    local reach=(i%2==0 and 3.1 or 1.65)*flash
    tail(v,k,y[1],y[2],-vy,vx,.16*flash)
    tail(v,k+2,y[1]+vx*reach,y[2]+vy*reach*.72,-vy,vx,0);join(v,k)
  end
  draw(f[15],v,G.color(0xeaffff,flash))
  flare(f[16],y[1],y[2],.13+.28*flash,0,G.color(0xffffff,unit(1.58*arc)))
end
local function tint(c,hex,f)
  if f<=0 then return c end
  local to=G.color(hex,c[4]);for j=1,3 do c[j]=c[j]+(to[j]-c[j])*f end
  return c
end
function P.frame(r,s,p,tick,artist,b)
  local m=r.optics;local t=tick/60
  local sub=(tick%period)/60
  local scar=s.breach and 1 or max(0,s.scar-sub*60/Magnets.pulse)
  local flow=s.flow+sub*(.24+3.1*s.spin)
  local cycle=s.cycle+tau*(sub*(.32+.0255*p.freq)+p.phase*.01)
  local age=s.age+(s.on and sub or 0)
  -- Energised magnets without gas must not produce an ignition filament.
  local seed=s.on and .76*smooth(s.mass*18)*smooth(s.field*5) or 0
  local winding=seed>0 and age>=.9 and age<3.12 and s.ion<.36
  local span=winding and max(.015,smooth((age-.9)/2.22))*tau or tau
  local warm=smooth(s.ion);local light=unit((winding and seed or 0)+s.ion*1.52)
  if age>=3.12 and age<4 then light=max(light,seed*(4-age)/.88) end
  local hot=unit((s.temp-.24)/.94);local focus=smooth((s.lock-.19)/.56)
  -- Breathe only the diffuse volume and its luminous shell, not the orbit,
  -- three narrow braids, thread widths or their specular ridges.
  local lock=focus*smooth((s.alpha-.5)/.26)
  local envelope=1+.5*lock
  local surge=smooth(s.surge)
  local shade=tint(mix(0xfa39e9,artist and artist.lamp or 0x41b4ff,hot),0xffb875,surge)
  for j,o in ipairs(m.light) do
    o.color=shade;o.intensity=.03+light*(.42+.24*focus+.12*cos(tau*j/8-flow))
  end
  if m.previous and (not artist or light<.006) then Mesh.clear(r) end
  if light<.006 then
    if not m.dark then hide(r.effects);m.dark=true end
    magnetic(m,s,p,flow);fault(m,s,p,t,scar,false);return
  end
  m.dark=false
  magnetic(m,s,p,flow)
  if artist then
    local root=Mesh.render(artist,b,r,s,p,tick,span,warm,light,flow,cycle,scar,lock)
    fault(m,s,p,t,scar,false,root);return
  end
  orbit(s,p,t,span,warm,focus,flow,cycle,scar)
  for i,o in ipairs(m.halo) do
    local u=i/11
    -- Keep the far bloom off the windings even at full capture.
    ribbon(o,hub,(3.12-2*u+.52*s.surge)*(1+.04*sin(i+t*2))*(1+.5*lock*u),
      tint(mix(0x9b21bd,0x313dff,hot,(.019+.104*u)*light*(1+.18*lock)),0xff5067,surge),2)
  end
  for i,o in ipairs(m.cloud) do
    local u=i/8
    local c=mix(0xae1cfc,0x0ccaff,hot*(.46+.49*u),(.086+.113*u)*light*(1+.25*lock))
    ribbon(o,hub,(1.35-u*.81)*envelope,tint(c,0xfff4c9,lock*(.045+.21*u)),2)
  end
  for i,o in ipairs(m.flux) do
    ribbon(o,hub,(1.13-.27*i)*envelope,mix(0x57aeff,0xfffbdf,focus,(.058+.064*i)*focus*light),2)
  end
  for j,layer in ipairs(m.strand) do
    for i,o in ipairs(layer) do
      local u=i/6;local a=(.13+.66*u*u)*light
      local rim=j==3 and 0xff47cf or j==2 and 0x3346ff or 0x01bafd
      local core=j==3 and 0xffdeb7 or 0xbafaff
      local c
      if u<.55 then
        c=mix(0xe92fcd,rim,hot,a*(1+.8*lock))
        if j==3 then tint(c,0xffa126,focus) end
        tint(c,j==1 and 0xff5d3c or j==2 and 0xffb033 or 0x6acaff,surge)
      else c=mix(core,0xffffff,unit(u*hot+.15*focus),a) end
      ribbon(o,coil[j],1.61-1.42*u,c)
    end
  end
  for i,o in ipairs(m.ridge) do ribbon(o,crest[i],1,G.color(0xffffff,.87*light)) end
  threads(m,p,t,span,light,hot,flow,cycle)
  streaks(m,flow,t,span,light,focus);knots(m,flow,t,light,focus,span);fault(m,s,p,t,scar,span==tau)
end
return P

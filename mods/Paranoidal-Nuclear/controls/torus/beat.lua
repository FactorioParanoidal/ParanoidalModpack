-- Counter-propagating light. Individual crests run in opposite directions;
-- the eight interference nodes stand still only after the two errors vanish.
local M=require('__Paranoidal-Nuclear__.controls.torus.mesh')
local B={id='beat',lamp=0x44caff,volume=0xb832ff,rim=0x83fcff}
local sin,cos,abs,min=math.sin,math.cos,math.abs,math.min
local N,tau=M.N,M.tau
local function ripples(path,dir,phase,bend)
  local edge=dir>0 and 0x008aff or 0xff187e
  local hot=dir>0 and 0x96ffff or 0xffd5a5
  local vein=M.path(6)
  M.ribbon(path,2.75,edge,.09,2)
  M.ribbon(path,2.21,edge,.18,2)
  M.ribbon(path,1.68,edge,.31)
  M.ribbon(path,1.18,edge,.68)
  M.ribbon(path,.77,edge,.84)
  M.ribbon(path,.51,hot,.86)
  M.ribbon(path,.23,0xffffff,.96)
  -- Wavelets fan out behind each crest, with different group/phase velocities.
  for j=-3,3 do
    if j~=0 then
      for i=0,N do
        local h=path[i];local a=h.a
        local q=6*a-dir*phase+j*.42
        local d=(.57*j+.48*sin(q)+.18*sin(11*a+phase*dir))*h.w
        M.shift(vein[i],h,d,.024+.103*M.unit(cos(q))^2)
      end
      M.ribbon(vein,1,abs(j)>1 and hot or 0xffffff,.69)
    end
  end
  for layer=1,2 do
    for k=1,10 do
      local u0=((k*.618+.017*phase*dir+layer*.046)%1)*(M.open and .84 or 1)
      for j=0,16 do
        local u=j/16
        local x,y,nx,ny,w=M.at(path,u0+u*(.12+.04*sin(k*2)))
        local d=(2.27+.45*layer+.54*sin(6*u+k-phase))*min(w,.39)*dir*bend
        M.pen(x+nx*d,y+ny*d,nx,ny,(.021+.025*sin(phase+k)^2)*sin(math.pi*u),j==0)
      end
    end
    M.paint(layer==1 and hot or edge,.66)
  end
  -- Long, luminous wave packets overtake a finer surface ripple. One family
  -- runs clockwise; the other moves against it even when the nodes freeze.
  for layer=1,3 do
    for k=0,7 do
      local start=(k*.125+phase*.025*dir)%1
      if M.open then start=.10+.80*start end
      for j=0,18 do
        local u=j/18
        local x,y,nx,ny,w=M.at(path,start+dir*(u-.5)*.112)
        local z=sin(math.pi*u)*(.4+u)
        local lift=w*(.41*sin(u*6+k*2.7+phase)+.2*cos(u*16+phase))
        local radius=w*z*(layer==1 and 1.87 or layer==2 and .77 or .28)
        M.pen(x+nx*lift,y+ny*lift,nx,ny,radius,j==0)
      end
    end
    M.paint(layer==1 and edge or layer==2 and hot or 0xfffcf4,layer==1 and .39 or .85)
  end
  M.trails(path,phase*.043*dir,.34,0xffffff,.92,dir)
end
-- At capture, opposing fronts eject two tiny showers from each crossing.
local function interference(phase,lock)
  if lock<.01 or M.open then return end
  for dir=-1,1,2 do
    for k=0,63 do
      local h=M.dots[k%8+1]
      local life=(k*.618034+phase*(.19+.017*(k%5)))%1
      local a=k*2.4+dir*life+.3*phase
      local dx,dy=cos(a),sin(a)*.74
      local r=h.r*(.17+life*(.63+.21*(k%5)))
      local x,y=h.x+r*dx,h.y+r*dy
      local w=(1-life)*h.r*.038
      M.pen(x-7*w*dx,y-7*w*dy,-dy,dx,0,true)
      M.pen(x,y,-dy,dx,w)
    end
    M.paint(dir>0 and 0x79ffff or 0xffdac9,.88*lock)
  end
end
function B.draw(hub,s,p,d)
  local left,right,lobe=M.path(1),M.path(2),M.path(3)
  local t,flow,match,lock=M.t,M.flow,M.match,M.lock
  local error=min(1,abs(s.beat)*6);local slip=1-match
  local drift=.84*math.sin(1.6*t)*error+.37*slip*sin(flow)+s.phaseError*tau
  local phase=2.3*flow+.58*t
  local spread=.91+.34*lock+.14*sin(phase*.75)
  for i=0,N do
    local h=hub[i];local a=h.a;local q=4*a+drift
    local node=sin(q);local crest=cos(q)
    local wave=sin(8*a-phase);local echo=sin(8*a+phase+drift)
    local run=(.17*wave+.15*echo)*slip+.07*sin(12*a+2*t)
    local broad=(.92+.19*cos(2*phase+q*2))
    local distance=h.w*(spread*node*broad+.28*slip*crest)
    local depth=.25*h.w*node*cos(q+flow*.71)
    local w=.21+.055*crest^4+.092*lock+.048*sin(phase*1.6+2*a)
    M.shift(left[i],h,distance+h.w*run,w*(1+.31*wave))
    M.shift(right[i],h,-distance+h.w*run,w*(1+.31*echo))
    left[i].y=left[i].y-depth;right[i].y=right[i].y+depth
    left[i].a=a;right[i].a=a
    M.shift(lobe[i],h,h.w*run,.51+.72*abs(node)+.21*lock)
  end
  M.aura(lobe,2.72,0x4227ff,0x5827ff,0x258cfb,.92)
  -- A translucent diaphragm and rippling transverse fringes span the two rails.
  for i=0,N do
    local a,b=left[i],right[i]
    M.pair(a.x,a.y,b.x,b.y)
  end
  M.paint(0x2431ad,.31)
  for k=0,1 do
    for i=k,N-1,4 do
      local a,b=left[i],right[i];local w=(.008+.015*abs(sin(a.a*4-phase)))*hub[i].w
      M.pen(a.x,a.y,a.ny,-a.nx,w,true)
      M.pen((a.x+b.x)*.5,(a.y+b.y)*.5,a.ny,-a.nx,w*.31)
      M.pen(b.x,b.y,a.ny,-a.nx,w)
    end
    M.paint(k==0 and 0x7affff or 0xffb5c6,.35+.23*lock)
  end
  ripples(left,1,phase+d.cw*.062,1)
  ripples(right,-1,phase+d.ccw*.062,1)
  -- Sum and difference frequencies occupy the central, pearlescent filament.
  for i=1,5 do
    local fibre=M.path(4)
    for k=0,N do
      local h=hub[k];local a=h.a
      local beat=sin(4*a+drift)*(.27+.085*i)*cos(phase+i*.87)
      M.shift(fibre[k],h,h.w*beat,.014+.013*(i%3)+.009*lock)
    end
    M.ribbon(fibre,1,i%2==0 and 0xffc7fe or 0x86fff9,.57+.31*match)
  end
  for i=1,8 do
    local u=M.open and (i-1)/8 or ((i-1)/8-drift/(4*tau))%1
    local x,y=M.at(lobe,u)
    local _,_,_,_,w=M.at(hub,u)
    local reach=(.11+.23*match+.48*lock)*(.87+.25*cos(phase*1.33+i*math.pi))*w
    M.dot(i,x,y,reach,.18*sin(phase*.43+i))
  end
  interference(phase,lock)
  M.flares(M.dots,8,0x86baff,0xfffce8,.54+.46*lock,6)
end
return B

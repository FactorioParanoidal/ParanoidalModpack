-- Four astigmatic lenses. Each interval between the cardinal foci is a
-- family of refracted rays; the pupil on the central cap is the error vector.
local M=require('__Paranoidal-Nuclear__.controls.torus.mesh')
local L={id='lens',lamp=0xa3ff6b,volume=0x00d090,rim=0xd4ff79}
local sin,cos,abs,min,max=math.sin,math.cos,math.abs,math.min,math.max
local N,tau=M.N,M.tau
local function saturated(x) return max(-1,min(1,x)) end
local function pupil(x,y,focus)
  local px,py=x*2.7,-y*1.72-.11
  for i=0,3 do
    local a=i*tau*.25;local ca,sa=cos(a),sin(a)
    M.pen(.37*ca,.37*sa-.11,sa,-ca,.027,true)
    M.pen(.92*ca,.92*sa-.11,sa,-ca,.008)
  end
  M.disc(0,-.11,.34,.34,32,.89);M.paint(0xe4ffdb,.89)
  -- Red and blue images of the aperture coalesce when the spot centres.
  for side=-1,1,2 do
    local r=.24+.39*(1-focus)
    M.disc(px+side*x*.31,py-side*y*.27,r,r,32,.934)
    M.paint(side==1 and 0xffbf4b or 0x6eedff,.92)
  end
  for i=1,3 do
    local r=.11+.085*i+.21*(1-focus)
    M.disc(px,py,r,r,28)
    M.paint(i==1 and 0xffffff or i==2 and 0x86ff9e or 0x63ffe5,i==1 and 1 or i==2 and .32 or .19)
  end
  M.dot(1,px,py,.27+.23*focus)
  M.flares(M.dots,1,0x86ffdc,0xfcffb2,.89)
end
-- Sloped panes catch the light at different times on either side of the glass.
local function facets(lower,upper,sign)
  for layer=1,3 do
    for n=0,47 do
      local j=n*4;local i=j+2
      local a,c=lower[j],lower[j+4];local b,d=upper[i],upper[j+4]
      local q=(cos(i*tau/N*4-M.flow*sign+layer*.8)+1)*.5
      local weight=.08+.84*q*q
      if layer==1 then
        M.pair(a.x,a.y,b.x,b.y,true)
        M.pair(c.x,c.y,d.x,d.y)
      else
        local dx,dy=b.x-a.x,b.y-a.y
        local w=layer==2 and .031 or .084
        M.pen(a.x,a.y,b.ny,-b.nx,w*weight,true)
        M.pen(a.x+dx*weight,a.y+dy*weight,b.ny,-b.nx,.001)
      end
    end
    M.paint(layer==1 and 0x00394c or layer==2 and 0xf3ff97 or 0x12ffbd,layer==1 and .31 or .48)
  end
end
-- A narrow reflection crosses all four panes. Thin spectral partners split
-- furthest in the middle; their returning arcs meet again at the next cusp.
local function refract(core,sign)
  local film=M.path(5)
  for layer=-1,1 do
    for i=0,N do
      local h=core[i];local a=h.a
      local q=4*a+sign*1.04*M.flow
      local flash=M.unit(cos(q*2+sign*1.15))^4
      local bend=.55*sin(q)+.14*sin(2*q+M.t)+layer*.087
      M.shift(film[i],h,bend*h.width,(.012+.096*flash)*h.fan)
    end
    M.ribbon(film,1,layer==-1 and 0x38afff or layer==1 and 0xffd449 or 0xf5fffe,.61+.29*M.lock)
  end
  for j=0,43 do
    local u=(j*.618034+sign*.063*M.flow)%1
    local h=core[math.floor(u*N)]
    local x,y,nx,ny,w=M.at(core,u)
    local d=h.width*.8*sin(M.flow+j*3.727)
    local size=w*(.014+.036*M.unit(cos(M.t*2+j))^3)
    x=x+nx*d;y=y+ny*d
    M.pen(x-ny*size*3,y+nx*size*3,nx,ny,0,true)
    M.pen(x,y,nx,ny,size)
    M.pen(x+ny*size*3,y-nx*size*3,nx,ny,0)
  end
  M.paint(sign==1 and 0xfaffcc or 0x95ffe9,.54+.38*M.lock)
end
function L.draw(hub,s,p)
  local dx,dy=saturated(4.5*s.beat),saturated(3.2*s.phaseError)
  local core,outer,inner,view=M.path(1),M.path(2),M.path(3),M.path(4)
  local t,lock,focus=M.t,M.lock,M.match
  local rot=.08*sin(t*1.3)*(1-focus)+dx*.16-dy*.14
  for i=0,N do
    local h=hub[i];local a=h.a
    local ray=a-rot*sin(2*a);local lobe=cos(4*ray);local fan=abs(sin(2*ray))
    local pressure=dx*h.ca-dy*h.sa
    local cut=.84*lobe+.11*cos(8*ray)-.04*cos(12*ray)
    local shift=h.w*(cut+.93*pressure+.078*sin(4*a+M.flow*1.22))
    local width=h.w*(.067+fan*(1.11+.39*lock))*(1+.27*pressure)
    M.offset(core[i],h,shift,.18*pressure*h.w,.94+.08*lobe)
    local point=core[i];point.a=a;point.fan=fan;point.width=width;point.pressure=pressure
    M.shift(outer[i],point,width,.146+.064*lobe)
    M.shift(inner[i],point,-width,.146+.064*lobe)
  end
  M.aura(core,2.68,0x004eb5,0x007e89,0x19db86,.67)
  facets(inner,outer,1)
  -- Caustics: the same light is squeezed into a narrow band near each pole.
  for j=-7,7 do
    local u=j/7
    for i=0,N do
      local h=core[i];local a=h.a
      local wave=sin(a*4+M.flow*.92+u*1.8)
      local bend=u+(.3+.10*lock)*(1-u*u)*wave+.15*cos(a*8-t*2+u*2.7)
      M.shift(view[i],h,bend*h.width,.013+.076*abs(u)^5+.022*wave^2)
    end
    local hue=j< -4 and 0x2dc3ff or j>4 and 0xd7ff2c or j%3==0 and 0xf1ffdd or 0x16ffc8
    M.ribbon(view,1,hue,.33+.38*abs(u))
  end
  M.tube(outer,.83,0x9afa24,0xfffc78,1)
  M.tube(inner,.83,0x0fffbf,0x87fff9,1)
  for side=-1,1,2 do
    local path=side<0 and inner or outer
    refract(core,side)
    for j=1,3 do
      for i=0,N do
        local h=core[i];local a=h.a
        local q=sin(4*a+side*t+.7*j)
        local d=(.37+.23*j+q*.17)*(.18+.82*h.fan)
        M.shift(view[i],path[i],d*h.w*side,.10+.026*q)
      end
      M.ribbon(view,1,side<0 and 0x5bc7ff or 0xe9ff8c,.94-j*.19)
    end
    M.trails(path,side*.17*M.t,.63,0xffffff,.97,side)
  end
  for i=1,4 do
    local h=core[(i-1)*N/4];local v=.57+.085*cos(2*t+i*math.pi)+.32*lock+.31*h.pressure
    M.dot(i,h.x,h.y,h.w*v,h.a)
    -- Biconvex apertures around the focal points, split into colour fringes.
    for side=-1,1,2 do
      for k=0,20 do
        local u=k/20;local d=sin(u*math.pi);local along=(u-.5)*2.19*h.w
        local w=side*.51*d*h.w
        M.pen(h.x+h.nx*w+h.ny*along,h.y+h.ny*w-h.nx*along,h.nx,h.ny,.039*d,k==0)
      end
    end
  end
  M.paint(0xf4ffcf,.91)
  M.flares(M.dots,4,0x65ffbf,0xfffee4,.99,8)
  if s.on and not s.waiting and not M.open and s.age>=1 then pupil(dx,dy,focus) end
end
return L

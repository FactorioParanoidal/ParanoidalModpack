-- A photosphere, dark lanes, an incandescent rim and returning eruptions.
-- The probe valve alters the prominences before the operator seals a sample.
local M=require('__Paranoidal-Nuclear__.controls.torus.mesh')
local T=require('__Paranoidal-Nuclear__.controls.helion-tuning')
local C={id='corona',lamp=0xff8529,volume=0xff480d,rim=0xffd359}
local sin,cos,abs,min,max=math.sin,math.cos,math.abs,math.min,math.max
local N=M.N
local function surface(hub,body,pressure,edge)
  local t=M.t;local q=.13*M.flow
  for i=0,N do
    local h=hub[i];local a=h.a-q
    local cell=sin(7*a+.41*t)+.64*sin(13*a+.77*t)+.46*cos(23*a+1.37*t)
    local grain=sin(37*a+2.6*t)+.69*cos(56*a-3*t)+.5*sin(71*a+4*t)
    local rough=.066+.031*edge
    local bloom=.66+.13*M.heat+.16*M.lock+.13*pressure
    local w=bloom+rough*(cell+.17*grain)+.091*sin(5*a-t)
    M.shift(body[i],h,h.w*(.119*cell+.012*grain),max(.22,w))
    body[i].a=a;body[i].noise=grain*.13+cell*.17
  end
end
-- Each ejection runs out along one footpoint and returns along another.
-- Calculate its spine once; the filaments twist about it in the hot gas.
local arches={}
local hues={0xcd0e35,0xff3316,0xff6a0d,0xff881a,0xffc248,0xff8664,0xfff1a3}
local widths={.46,.256,.119,.047,.03,.021,.014}
local function prominences(body,side,pressure,over)
  local t=M.t;local flow=M.flow
  for n=1,9 do
    local id=n+(side+1)*5
    local start=(id*.381966+.015*flow+side*.006*t)%1
    if M.open then start=.13+start*.74 end
    local life=(.5+.5*sin(id*16.3+t*(.42+.083*(n%5))))^1.45
    local spread=.012+.036*life+.008*sin(n*72.1)
    local curl=.38*sin(1.7*t+id)+.33*cos(id*3.7+.71*t)
    local rise=(.74+1.35*life+.43*over+.24*M.lock)*(.67+.56*pressure)
    for k=0,22 do
      local a=k*math.pi/22;local y=max(0,sin(a));local c=cos(a)
      local shift=spread*(-c*(1+.52*y)+.37*y)
      local x0,y0,nx,ny,g=M.at(body,start+shift)
      local flick=.13*sin(3*a+t*3+id)+.053*cos(7*a-2*t+id)
      local lift=side*(.42*g+min(2.73,g*(.45+rise+flick))*y^.87)
      local d=g*y*curl
      local i=(n-1)*23+k;local h=arches[i] or {};arches[i]=h
      h.x=x0+nx*lift-ny*d;h.y=y0+ny*lift+nx*d
      h.nx=nx*y-ny*side*c;h.ny=ny*y+nx*side*c
      h.w=g*(.71+.28*life+.19*cos(a*3+id))*(1.12-.43*y)
      h.braid=(.08+.11*life)*g*y;h.twist=4*a+t*(1.51+id*.058)+id
    end
  end
  for layer=1,7 do
    for i=0,206 do
      local h=arches[i]
      local shift=layer<4 and 0 or h.braid*sin(h.twist+layer*1.72)
      M.pen(h.x+h.nx*shift,h.y+h.ny*shift,h.nx,h.ny,h.w*widths[layer],i%23==0)
    end
    M.paint(hues[layer],layer==1 and .22 or layer==2 and .35 or layer==3 and .57 or .84)
  end
end
local function streamers(body,side,strength)
  local t=M.t
  for layer=1,3 do
    for n=1,29 do
      local id=n+layer*29+side*7
      local start=(id*.618034+M.flow*.023)%1
      if M.open then start=start*.96 end
      local life=.5+.5*sin(id+t*1.9)
      for j=0,6 do
        local u=j/6
        local x,y,nx,ny,w=M.at(body,start+.016*u*u)
        local r=side*w*(.64+(.43+.74*life+.38*strength)*u)
        local lean=.16*w*sin(id+t*2+u*5)*u
        M.pen(x+nx*r-ny*lean,y+ny*r+nx*lean,ny,-nx,w*(.076+.067*life)*(1-u)^1.42,j==0)
      end
    end
    M.paint(layer==1 and 0xff2943 or layer==2 and 0xff6722 or 0xffcc37,.54+.21*strength)
  end
end
-- Dark cells and molten flecks shear past one another at different rates.
local cells={0x6a0b26,0x910e0b,0xff6512,0xff9f07,0xffdb29,0xffee8e}
local function granules(body,flare)
  for layer=1,6 do
    for n=1,26 do
      local id=layer*26+n
      local u=(id*.618034+M.flow*(.014+.0013*layer))%1
      local x,y,nx,ny,w=M.at(body,u)
      local churn=id*17.53+M.t*(.7+.079*(id%7))
      local reach=w*(.21+.46*(.5+.5*cos(churn)))
      local center=w*.47*sin(churn+.6*layer)
      local size=w*(.28-.038*layer)*(.62+.37*sin(2*churn))
      for j=0,7 do
        local a=math.pi*j/7
        local d=center+size*.81*cos(a*2+churn)
        local h=reach*cos(a)
        M.pen(x+nx*d+ny*h,y+ny*d-nx*h,nx,ny,size*sin(a),j==0)
      end
    end
    M.paint(cells[layer],layer<3 and .41 or .5+.21*flare)
  end
end
local function cinders(body,side)
  local t=M.t
  for layer=1,2 do
    for n=1,59 do
      local id=n+layer*59+side*21
      local u=(id*.75488+t*(.19+.062*(id%5)))%1
      local x,y,nx,ny,w=M.at(body,(id*.618034+M.flow*.019+.009*u)%1)
      local along=w*side*(1.02+u*(.87+.34*(id%4)))
      local size=(.016+.015*(n%3))*sin(math.pi*u)*w
      x=x+nx*along;y=y+ny*along
      M.pen(x+ny*3*size,y-nx*3*size,nx,ny,0,true)
      M.pen(x,y,nx,ny,size)
      M.pen(x-ny*2*size,y+nx*2*size,nx,ny,0)
    end
    M.paint(layer==1 and 0xff693d or 0xffdf7b,.9)
  end
end
function C.draw(hub,s,p,d,b)
  local body=M.path(1);local skin=M.path(2)
  local level=T.pressure(d,M.tick);local charge=level/125
  local f=T.wind(level,d.returning);local target=T.sample(b)
  local edge=target and (f-target)*.05 or 0
  local heat=M.unit(max(0,edge)+.69*s.surge)
  local flare=.19+.56*M.lock+.25*heat
  surface(hub,body,charge,heat)
  M.aura(body,3.54,0x97223e,0xff2117,0xff5107,1.08+flare*.22)
  prominences(body,-1,charge,heat);prominences(body,1,charge,heat)
  streamers(body,1,heat);streamers(body,-1,heat)
  M.ribbon(body,1.28,0xff3211,.37)
  M.ribbon(body,1.07,0xff670c,.65)
  M.ribbon(body,.88,0xffbe13,.88)
  M.ribbon(body,.76,0xffe684,.87)
  M.ribbon(body,.63,0xff9f22,.92)
  M.ribbon(body,.55,0xf4530a,.89)
  M.ribbon(body,.43,0xae2110,.74)
  M.ribbon(body,.32,0x791128,.61)
  for j=-5,5 do
    local k=j/5;local bright=j%3~=0
    for i=0,N do
      local h=body[i];local a=h.a;local q=a*9+M.t+j*.62
      local lift=.14*sin(q)+.073*cos(2*q+M.flow)+.34*h.noise
      local wave=.59*k+lift*(1-.63*abs(k))
      local width=.092+.072*cos(3*q+j)+.046*sin(a*37-j-M.t*3)
      M.shift(skin[i],h,wave*h.w,max(.012,width))
    end
    M.ribbon(skin,1,not bright and 0x7d171a or j%2==0 and 0xffdf45 or 0xff7d09,bright and .53 or .42)
  end
  granules(body,flare)
  for side=-1,1,2 do
    for i=0,N do
      local h=body[i];local x=.7+.07*h.noise+.049*cos(18*h.a+M.t*4)
      M.shift(skin[i],h,h.w*side*x,.038+.026*cos(7*h.a+M.t*2))
    end
    M.ribbon(skin,2.4,0xffed5c,.73)
    M.ribbon(skin,1,0xffffdc,.82+.16*flare)
    M.trails(skin,.21*M.t*side,2.13,0xfffeed,.89,side)
    cinders(body,side)
  end
  for j=1,7 do
    local q=(j*.618+.027*M.flow)%1
    local x,y,nx,ny,w=M.at(body,q)
    local r=w*(.15+flare*.48)*(.72+.28*sin(M.t*2+j))
    M.dot(j,x+nx*w*.6,y+ny*w*.6,r)
  end
  M.flares(M.dots,7,0xff862a,0xfff8bf,.98)
end
return C

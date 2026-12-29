-- A corona discharge between six floating electrodes, never a simulated
-- magnet hit. The actual damage flash and impact jet are painted above this.
local M=require('__Paranoidal-Nuclear__.controls.torus.mesh')
local T=require('__Paranoidal-Nuclear__.controls.helion-tuning')
local S={id='storm',lamp=0xa98bff,volume=0x5c31ff,rim=0xabbaff}
local sin,cos,min,floor=math.sin,math.cos,math.min,math.floor
local N,tau=M.N,M.tau
local pitch=N/6
local function squall(hub,main,ghost,d)
  local t=M.t;local lock=M.lock
  local route=T.route(d);local pulse=(t*2.35)%min(6,d.links+1)
  for port=1,6 do
    local _,connected=T.outlet(d,port)
    local active=port==route[d.links+1]
    local struck=route[1+floor(pulse)]==port
    local current=(connected and .76 or active and .33 or .08)+.27*lock+(struck and .52*(1-pulse%1) or 0)
    local start=(port-1)*pitch
    for k=0,pitch do
      local i=start+k;local h=hub[i];local a=h.a
      local up=sin(math.pi*k/pitch)
      local q=t*6+port*3.1
      -- Independent, continuous low and high frequencies give the leaders
      -- angular kinks without changing the entire bolt on a random tick.
      local noise=sin(q+1.66*k)+.68*sin(2.4*q+11.7*k)+.48*cos(3*q+k*k*7.13)
      local arch=.21*sin(2*a-M.flow)+.34*sin(6*a+t*3)
      local reach=h.w*up*(.85+.22*lock)
      local dx=arch*h.w+reach*(.31*noise+.51*cos(q*.38+k*.33))
      local width=(.78-.24*up+.13*noise)*(.61+.64*current)
      local gap=connected and 1 or 1-.88*up^6*(1-.63*lock)
      M.shift(main[i],h,dx,width*gap)
      main[i].jitter=noise
      M.shift(ghost[i],h,arch*h.w-reach*(.34*noise+.75*sin(q*.51+k*.22)),width*.57)
    end
    local h=main[start]
    local glow=.27+.35*current+.22*lock+(active and .48*(1+.33*sin(t*9)) or 0)
    M.dot(port,h.x,h.y,h.w*glow,t*.21+port)
  end
end
-- Leaders split at fixed points on the main stroke. Their return tips fade
-- before the casing: only an actual trip can strike a numbered shoe.
local fork={}
local function forks(main,layer)
  local t=M.t
  for j=0,17 do
    local id=j+layer*18
    local index=floor(j/3)*pitch+3+j%3*8+layer*2
    local sign=id%2==0 and 1 or -1
    local phase=2.7*t+id
    local h=main[index];local energy=.55+.45*cos(phase*1.35)
    local length=sign*(1.55+.42*sin(phase))*(.76+.31*M.lock)*h.w
    for k=0,10 do
      local u=k/10;local a=main[min(index+k,N)]
      local noise=sin(4.1*k+3*phase)+.47*sin(k*k*6.38-phase)
      local off=length*u^.72*(1+.24*noise)
      local n=j*11+k;local v=fork[n] or {};fork[n]=v
      v.x=h.x+(a.x-h.x)*.49+h.nx*off
      v.y=h.y+(a.y-h.y)*.49+h.ny*off
      v.w=(1-u)^1.2*(.029+.097*energy)*h.w
      v.nx=-h.ny+h.nx*.4;v.ny=h.nx+h.ny*.4
    end
  end
  -- A soft return stroke and a very fine white leader share the same kinks.
  for k=1,3 do
    local width=k==1 and 3.4 or k==2 and 1.12 or .54
    for i=0,197 do
      local v=fork[i];M.pen(v.x,v.y,v.nx,v.ny,v.w*width,i%11==0)
    end
    M.paint(k==1 and 0x5824ff or k==2 and 0x568bff or 0xd8fdff,k==1 and .25 or .87)
  end
  for j=0,17 do
    local root=fork[j*11+4];local sign=j%2==0 and 1 or -1
    local r=.63+.42*sin(t*4+j*17)
    for k=0,8 do
      local u=k/8;local q=r*u*sign
      local d=u*(.29*sin(7*k+j+t*8)-.38*sign)
      M.pen(root.x+q*root.nx-d*root.ny,root.y+q*root.ny+d*root.nx,
        root.ny,-root.nx,root.w*(1-u)*.74,k==0)
    end
  end
  M.paint(0x9caaff,.79)
end
local function conduct(main,phase)
  for n=0,5 do
    for k=0,19 do
      local u=k/19;local j=(n+u)*pitch
      local h=main[floor(j)];local f=j%1;local b=main[min(N,floor(j)+1)]
      local active=M.unit(cos(phase-n*tau/6))^6
      local w=(.05+.19*active)*sin(math.pi*u)*h.w
      M.pen(h.x+(b.x-h.x)*f,h.y+(b.y-h.y)*f,h.nx,h.ny,w,k==0)
    end
  end
  M.paint(0xe4f6ff,.83)
end
-- Bow the jumpers round the live phase needles, including opposite ports.
local function jumper(h,v,steps,head)
  local dx,dy=v.x-h.x,v.y-h.y
  local cross=h.x*(v.y+.09)-v.x*(h.y+.09)
  local bow=math.abs(cross)<.01 and .36 or cross>0 and .103 or -.103
  for j=0,steps do
    local u=j/steps
    local q=sin(math.pi*u)*(.026*sin(u*28.8+M.t*9)+bow)
    local width=head and .008+.026*M.unit(1-math.abs(u-head)*4)^2 or .008
    M.pen(h.x+dx*u+dy*q/M.tilt,h.y+dy*u-dx*q*M.tilt,dy,-dx,width,j==0)
  end
end
local function switchboard(d)
  local path=T.route(d)
  for i=1,6 do
    local a=(i-1)*tau/6-tau*.25
    local x,y=cos(a)*2.87,sin(a)*1.79-.09
    M.dot(i,x,y,.16)
    M.disc(x,y,.23,.21,14)
  end
  M.paint(0x887fe9,.81)
  for i=1,d.links do
    jumper(M.dots[path[i]],M.dots[path[i%6+1]],12)
  end
  M.paint(0x529dff,.72)
  -- Show the most recently closed path and the direction of the next jump.
  if d.links>0 then
    local pulse=(M.t*2.35)%d.links
    local i=d.links==6 and 1+floor(pulse) or d.links
    jumper(M.dots[path[i]],M.dots[path[i%6+1]],18,pulse%1)
    M.paint(d.links==6 and 0xffffff or 0x79ffff,.94)
  end
  for i=1,d.links do
    local h=M.dots[path[i]];M.disc(h.x,h.y,.14,.12,12)
  end
  M.paint(0xe8ffff,1)
  if d.links<6 then
    local h=M.dots[path[d.links+1]]
    M.disc(h.x,h.y,.35,.32,20,.78);M.paint(0xffc448,.98)
    if d.miss then
      local miss=M.dots[d.miss]
      M.disc(miss.x,miss.y,.45,.41,20,.91);M.paint(0xff5726,.9)
    end
  end
end
function S.draw(hub,s,p,d)
  local main,ghost,cloud=M.path(1),M.path(2),M.path(3)
  local t,lock=M.t,M.lock
  squall(hub,main,ghost,d)
  for i=0,N do
    local h=hub[i];local a=h.a
    local fall=.5+.5*cos(6*a+math.pi)
    local swirl=(.78+.17*sin(19*a+t*3)+.14*sin(11*a-t*5)+.073*cos(32*a-7*t))
    M.shift(cloud[i],h,h.w*.26*sin(6*a+t),(.69+.67*fall)*swirl)
  end
  M.aura(cloud,3.54,0x331290,0x5c20db,0x6952f9,.96+.25*lock)
  for k=1,5 do
    -- Corona wisps are phase-shifted off the same jagged spine.
    local sheet=M.path(4)
    for i=0,N do
      local h=hub[i];local a=h.a
      local n=main[i].jitter*.34+.56*cos(a*8-t*3+k)
      local d=(.54+.15*k)*sin(a*3+3*k+M.flow)+n*.47
      M.shift(sheet[i],h,h.w*d,.014+.043*cos(i+t+k)^2)
    end
    M.ribbon(sheet,1,k%2==1 and 0x9a5fff or 0x395bff,.76)
  end
  M.ribbon(ghost,1.08,0x6a22ff,.28)
  M.ribbon(ghost,.68,0x5450ff,.53)
  M.ribbon(ghost,.29,0x826fff,.85)
  M.ribbon(ghost,.091,0xd3cfff,.97)
  M.aura(main,1.51,0x302cff,0x2045ff,0x6588ff,1.28)
  forks(main,1);forks(main,2)
  M.ribbon(main,.46,0x2941ff,.41)
  M.ribbon(main,.31,0x3e68ff,.77)
  M.ribbon(main,.19,0x73caff,.81)
  M.ribbon(main,.108,0xc0f4ff,.95)
  M.ribbon(main,.054,0xffffff,1)
  conduct(main,t*3.1)
  M.trails(main,t*.31,.22,0xffffff,.91,1)
  for k=1,3 do
    for i=1,6 do
      local h=M.dots[i];local size=h.r*(1-.15*k)
      local rotation=t*(i%2==1 and 1 or -1)*1.9+k*.53
      for j=0,22 do
        local u=j/22;local a=rotation+u*tau*.73
        local r=size*(.87+.28*u+.056*sin(a*8+t*4))
        M.pen(h.x+cos(a)*r,h.y+sin(a)*r*.9,cos(a),sin(a),.048*sin(u*math.pi),j==0)
      end
    end
    M.paint(k==1 and 0xa096ff or 0x94f8ff,.84)
  end
  M.flares(M.dots,6,0x836cff,0xe5fdff,.98,6)
  if s.on and not s.waiting and not M.open then switchboard(d) end
end
return S

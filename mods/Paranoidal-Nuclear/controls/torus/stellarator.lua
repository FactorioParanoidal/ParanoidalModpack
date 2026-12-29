-- The winding is a torus knot, not a row of identical closed ellipses.
-- At twelve o'clock the end of pass j joins the start of (j + turns) mod n.
local M=require('__Paranoidal-Nuclear__.controls.torus.mesh')
local T=require('__Paranoidal-Nuclear__.controls.helion-tuning')
local S={id='stellarator',lamp=0x5affd6,volume=0x4055ec,rim=0x8fffc1}
local sin,cos,floor=math.sin,math.cos,math.floor
local N,tau=M.N,M.tau
local function support(hub,p)
  local base=M.path(1);local t=M.t;local sweep=.48*M.flow
  local bow=.69+.23*M.lock
  for i=0,N do
    local h=hub[i];local a=h.a
    local q=3*a-sweep+.18*sin(3*a+t)
    local k=h.w*bow
    M.offset(base[i],h,k*cos(q),k*.86*sin(q),1)
    local g=base[i];g.ca=h.ca;g.sa=h.sa;g.a=a
    g.bend=2*a+.53*sin(3*a+sweep)+.25*cos(5*a-t)+.008*p.pitch*sin(a+.7*t)
    g.oval=1.13+.19*cos(q-.4)+.25*M.lock
  end
  return base
end
-- Project both the cross section and depth. Duplicate only the near half in
-- front of the dim back wires; this reveals which one crosses OVER the other.
local function winding(base,n,j,d,p,connected)
  local thread=M.path(j+2);local lift=.69+p.elong*.005
  local turn=d.turns/n
  local spin=.81*M.flow+d.seam*.01*tau+j*tau/n
  local width=(.063+.31/n)*(.87+.25*M.lock)
  for i=0,N do
    local h=base[i];local q=h.bend+spin+(h.a+tau*.25)*turn
    local cq,sq=cos(q),sin(q)
    local depth=.78*h.sa*cq+M.tilt*sq
    local size=h.oval*h.w
    local gap=connected and 1 or M.smooth((1-cos(h.a+tau*.25))*42-.18)
    M.offset(thread[i],h,size*cq,size*sq*lift,width*(1.07+.36*depth)*gap)
    local k=thread[i];k.near=M.smooth(.57+depth*1.52)
    k.shine=.81+.19*sin(2*q-h.a)+.21*cos(4*q-3*h.a+M.flow)
    k.ridge=.34*sq+.15*sin(3*q+h.a-M.flow)
  end
  return thread
end
local function filigree(base,d)
  for k=0,3 do
    for n=1,10 do
      local start=(n*.618034+.22*k+.024*M.flow)%1
      if M.open then start=start*.80 end
      for j=0,18 do
        local u=j/18;local along=start+u*(.13+.042*cos(n*4+k))
        local x,y,nx,ny,w=M.at(base,along)
        local q=along*M.span*(2+d.turns/d.passes)+n*1.99+.81*M.flow+d.seam*.01*tau
        local r=(1.23+.24*(n%3)+.13*sin(q*2))*w
        local a=along*M.span-tau*.25
        local dx,dy=r*cos(q),r*sin(q)
        M.pen(x+cos(a)*dx,y+sin(a)*dx*M.tilt-dy*.91,nx,ny,.024*sin(u*math.pi)*w,j==0)
      end
    end
    M.paint(k%2==0 and 0x71ffd5 or 0xabafff,.59)
  end
end
function S.draw(hub,s,p,d)
  local n=d.passes;local closed=T.winding(d)
  local base=support(hub,p);local lock=M.lock
  M.aura(base,3.57,0x3534cd,0x005eda,0x00baba,.96)
  filigree(base,d)
  for j=0,n-1 do
    local thread=winding(base,n,j,d,p,closed==n)
    -- 23 shared layers + five per pass, at most 68 even with nine passes.
    M.ribbon(thread,1.37,0x9c9bff,.74)
  end
  -- An indigo core separates the receding half of the knot from the near
  -- wires. Two jade guide filaments catch a reflection deep in the glass.
  M.ribbon(base,1.39,0x0c1749,.43,2)
  M.ribbon(base,.81,0x05a7c7,.16+.15*lock,2)
  for sign=-1,1,2 do
    local fibre=M.path(12)
    for i=0,N do
      local h=base[i];local a=h.bend+M.flow
      M.offset(fibre[i],h,.47*h.w*cos(a)*sign,.47*h.w*sin(a)*sign,.034+.016*sin(3*a))
    end
    M.ribbon(fibre,1,0x71fdeb,.51+.31*lock)
  end
  for j=0,n-1 do
    local thread=M.path(j+2);local view=M.path(12)
    local active=closed==n or j%(n/closed)==0
    for i=0,N do
      local a=thread[i]
      M.shift(view[i],a,0,a.near*a.shine)
    end
    local edge=active and 0x08efb1 or 0x6743f1
    local core=active and 0xdcffe4 or 0xb798ff
    M.ribbon(view,4.23,active and 0x00b8f5 or 0x602acc,.19,2)
    M.ribbon(view,2.13,edge,.41)
    M.ribbon(view,1.03,edge,.92)
    for i=0,N do
      local a=thread[i]
      M.shift(view[i],a,a.ridge*a.w,a.near*(.16+.25*a.shine^2))
    end
    M.ribbon(view,1,core,.97)
  end
  -- One gold carrier visits every connected pass, preserving position when
  -- the traveller crosses the north seam. No unseen part is traversed twice.
  local step=M.flow*.31+M.t*.09
  for k=1,3 do
    for j=1,5 do
      local start=step+j*closed/5
      for i=0,28 do
        local u=i/28;local along=start+.127*u
        local pass=(floor(M.open and start or along)*d.turns)%n
        local point=M.open and .84*(start%1)+u*.127 or along%1
        local path=M.path(pass+2);local depth=path[floor(point*N)].near
        local x,y,nx,ny,w=M.at(path,point)
        local tip=sin(u*math.pi)*(.21+u*1.34)*(.43+.57*depth)
        M.pen(x,y,nx,ny,w*tip*(k==1 and 3.91 or k==2 and 1.41 or .51),i==0)
      end
    end
    M.paint(k==1 and 0xff8411 or k==2 and 0xffd84a or 0xfffce1,k==1 and .32 or .94)
  end
  for j=1,5 do
    local start=step+j*closed/5;local along=start+.083
    local pass=(floor(M.open and start or along)*d.turns)%n
    local point=M.open and .84*(start%1)+.083 or along%1
    local path=M.path(pass+2);local depth=path[floor(point*N)].near
    local x,y,nx,ny,w=M.at(path,point)
    M.dot(j,x,y,w*(1.8+1.35*lock)*(1.12+depth),math.atan2(-nx,ny))
  end
  M.flares(M.dots,5,0xffad39,0xfffbd6,.97)
end
return S

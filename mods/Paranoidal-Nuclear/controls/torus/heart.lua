-- The annular plasma is compressed from both sides. A mechanical sweep on
-- the inner rim shows the same four-second clock that the Strike button reads.
local M=require('__Paranoidal-Nuclear__.controls.torus.mesh')
local T=require('__Paranoidal-Nuclear__.controls.helion-tuning')
local H={id='heart',lamp=0xff5181,volume=0xff1666,rim=0xffbd9b}
local sin,cos,abs,min,max=math.sin,math.cos,math.abs,math.min,math.max
local tau,N=M.tau,M.N
local function timing(b,clock,flash)
  local _,phase=T.sample(b);if not phase then return end
  local start=phase*.01*tau-tau*.25
  local angle=(clock-.25)*tau
  local aim=(b.settings.phase*.01-.25)*tau
  for i=0,64 do
    local a=i*tau/64;local ca,sa=cos(a),sin(a)
    M.pen(3.08*ca,3.08*M.tilt*sa-.08,ca,sa*M.tilt,.027)
  end
  M.paint(0xe18295,.57)
  for i=0,19 do
    local a=i*tau/20;local ca,sa=cos(a),sin(a)*M.tilt
    local r=i%5==0 and 3.41 or 3.27
    M.pen(3.12*ca,3.12*sa-.08,-sa,ca,.032,true)
    M.pen(r*ca,r*sa-.08,-sa,ca,.019)
  end
  M.paint(0xffb299,.78)
  -- The amber diamond marks the last strike. Only the pale gate is the target.
  for _,side in ipairs({-1,1}) do
    local a=start+side*.16;local ca,sa=cos(a),sin(a)
    M.pen(ca*2.52,sa*2.52*M.tilt-.08,-sa,ca,.12,true)
    M.pen(ca*3.59,sa*3.59*M.tilt-.08,-sa,ca,.043)
  end
  M.paint(0x99fcff,.97)
  local x,y=cos(aim),sin(aim)*M.tilt
  M.pen(x*2.19,y*2.19-.08,-y,x,0,true)
  M.pen(x*2.44,y*2.44-.08,-y,x,.17)
  M.pen(x*2.81,y*2.81-.08,-y,x,0)
  M.paint(0xffb345,1)
  for k=1,3 do
    for j=0,22 do
      local u=j/22;local a=angle-(1-u)*1.57;local ca,sa=cos(a),sin(a)
      M.pen(3.08*ca,3.08*M.tilt*sa-.08,ca,sa,(.36-.088*k)*u^2)
    end
    M.paint(k==1 and 0xff254f or k==2 and 0xff8152 or 0xfff9df,.32*k)
  end
  M.dot(1,3.08*cos(angle),3.08*M.tilt*sin(angle)-.08,.24+.11*flash)
  M.flares(M.dots,1,0xff5366,0xfff8d7,1)
end
local jet={0xb40869,0xf51545,0xff483a,0xffb955,0xfffce4}
local radii={.57,.35,.19,.093,.039}
local function injectors(core,power,flash)
  if M.open then return end
  for side=-1,1,2 do
    for k=1,5 do
      for n=0,15 do
        local h=core[n*N/16];local r=side==1 and 11.1 or 6.14
        local x,y=r*h.ca,r*M.tilt*h.sa-.2
        local spark=.71+.23*cos(M.flow*3-n*tau/4)
        for j=0,12 do
          local u=j/12;local focus=sin(math.pi*u)
          local twist=sin(M.cycle+n+u*5)+.46*cos(9*u+n)
          local d=side*.19*twist*focus*(1-.83*power)
          local wave=.68+.32*cos(u*9-M.t*17+n*math.pi)
          local w=radii[k]*h.w*spark*(.22+focus*.42+u*u*wave)*(.54+.83*power)
          M.pen(x+(h.x-x)*u-h.sa*d,y+(h.y-y)*u+h.ca*d,-h.sa,h.ca,w,j==0)
        end
      end
      M.paint(jet[k],(.09+.46*power+.35*flash)*k*.226)
    end
  end
end
-- Individual beads approach the pinch from both banks, then rebound as fine
-- golden sparks. The sheet between two strokes can cool almost to invisibility.
local function eject(core,elapsed,drive,lock)
  if M.open then return end
  local rebound=elapsed<.5
  local time=rebound and elapsed/.29 or (1-elapsed)/.23
  if time>=1 then return end
  for side=-1,1,2 do
    for k=1,2 do
      for i=0,63 do
        local a=core[(i%16)*N/16]
        local speed=.83+.74*(.5+.5*sin(i*3.65))
        local u=M.unit(time*speed)
        local r=(1.61+.62*lock)*side*u^.7
        local q=(.18+.42*u)*sin(i*8.01+u)
        local w=(k==1 and .088 or .033)*(1-u)*a.w
        local x,y=a.x+a.nx*r+a.ny*q*u,a.y+a.ny*r-a.nx*q*u
        local tail=(rebound and 1 or -1)*side*(.13+.47*speed)*(1-u)
        M.pen(x+a.nx*tail,y+a.ny*tail,a.ny,-a.nx,0,true)
        M.pen(x,y,a.ny,-a.nx,w)
      end
      M.paint(k==1 and 0xff3432 or 0xffefb8,(.42+.54*drive)*(k==1 and .66 or 1))
    end
  end
end
local function pressure(core,hub,elapsed)
  if elapsed>=.46 then return end
  local wave=M.path(5)
  local u=elapsed/.46
  for side=-1,1,2 do
    for layer=1,3 do
      for i=0,N do
        local h=core[i]
        local d=(.25+1.9*math.sqrt(u)-layer*.073+.073*sin(8*h.a-M.flow))*hub[i].w
        M.shift(wave[i],h,d*side,.021+.068*(1-u)^3)
      end
      M.ribbon(wave,layer==1 and 4 or 1,layer==1 and 0xff5478 or 0xffdec6,(1-u)*.73)
    end
  end
end
function H.draw(hub,s,p,d,b)
  local clock=T.clock(M.tick)
  local elapsed=(clock-p.phase*.01)%1
  local pulse=min(elapsed,1-elapsed)
  local drive=1-M.smooth(pulse/(.14+.0015*d.width))
  local flash=(1-M.smooth(pulse/.071))*(.5+.5*M.lock)
  local core,heart=M.path(1),M.path(2)
  local rhythm=cos(tau*elapsed);local swell=1-.46*drive+.12*sin(2*tau*elapsed)
  local t=M.t;local lock=M.lock
  for i=0,N do
    local h=hub[i];local a=h.a
    local lobe=.5+.5*cos(16*a)
    local curl=sin(8*a+M.flow*.86)*(.25+.46*(1-drive))
    local swellAt=swell*(.75+(.39+.093*lock)*lobe+.095*cos(8*a)+.059*cos(7*a-M.flow))
    local push=h.w*(.35-.74*drive+.1*curl+.15*sin(4*a+rhythm)*M.match)
    M.offset(core[i],h,push,.16*h.w*cos(6*a+M.cycle),swellAt)
    local v=core[i];v.a=a;v.ca=h.ca;v.sa=h.sa
    M.shift(heart[i],v,h.w*.095*curl,.22+.38*flash+.12*lock+.25*lobe)
  end
  M.aura(core,2.61,0xaf084c,0xed0041,0xff4541,1.05+.31*drive)
  injectors(core,drive,flash)
  -- Petal skins turn inside out at compression. Fine caustics trace the
  -- pinch instead of decorating a static ellipse with a colour pulse.
  for side=-1,1,2 do
    for j=1,6 do
      local sheet=M.path(3)
      for i=0,N do
        local h=core[i];local a=h.a
        local petal=sin(8*a+side*j*.11+.18*sin(2*t))
        local edge=1.02-.106*j+.22*petal^2+.06*sin(16*a+M.flow*2+j)
        local z=side*edge*h.w*(.76+.31*cos(4*a+2*t+side))
        M.shift(sheet[i],h,z,.022+.011*j+.036*flash+.026*petal^4)
      end
      M.ribbon(sheet,1.06,j<3 and 0xff72ac or j<5 and 0xff174f or 0xff923b,.35+.066*j)
    end
    M.trails(core,side*(t*.26+M.flow*.042),.17,0xffb07f,.88,side)
  end
  M.tube(heart,1.13,0xff1743,0xffad59,1)
  M.ribbon(heart,.19,0xfffbd7,.88)
  M.ribbon(heart,2.42,0xffcf9a,.33*flash,2)
  pressure(core,hub,elapsed)
  eject(core,elapsed,drive,lock)
  for j=1,16 do
    local h=core[(j-1)*N/16]
    local q=(.11+.48*flash+.23*drive+.13*lock)*(1+.21*cos(t*4+j*tau/4))
    M.dot(j,h.x,h.y,q*min(1.2,h.w*1.42),h.a)
  end
  M.flares(M.dots,16,0xff6c5a,0xfff4cd,.87,4)
  timing(b,clock,flash)
end
return H

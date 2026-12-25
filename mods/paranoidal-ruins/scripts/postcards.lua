-- At first physical discovery the surveyor supplies a missing detail in
-- chalk. A short-lived, force-local drawing, not another map tag or timer.
local sun,blue,red,leaf={1,0.8,0.34},{0.45,0.9,1},{1,0.42,0.44},{0.49,1,0.58}
local paper,shade={1,0.96,0.81},{0.11,0.1,0.18,0.8}
local pictures={}
local function pen(r,force)
  local g,s,f,ttl={},r.surface,{force},60*45
  local function at(x,y) return {r.x+x,r.y+y} end
  function g.line(x,y,u,v,c,w)
    rendering.draw_line{surface=s,forces=f,from=at(x,y),to=at(u,v),color=c or paper,
      width=w or 3,time_to_live=ttl}
  end
  function g.path(t,c,w)
    for i=3,#t,2 do g.line(t[i-2],t[i-1],t[i],t[i+1],c,w) end
  end
  function g.dot(x,y,radius,c,open)
    rendering.draw_circle{surface=s,forces=f,target=at(x,y),radius=radius,color=c or paper,
      filled=not open,width=3,time_to_live=ttl}
  end
  function g.text(x,y,text,c,scale)
    rendering.draw_text{surface=s,forces=f,target=at(x,y),text=text,alignment="center",
      vertical_alignment="middle",color=c or paper,scale=scale or 1.15,time_to_live=ttl}
  end
  return g
end
pictures["pd-growth-marks"]=function(g)
  g.line(-1.6,2,-1.6,-2.8,paper)
  for i=1,5 do g.line(-1.6,2-i*0.88,-1,2-i*0.88,sun); g.text(-0.4,2-i*0.88,2099+i,paper,0.65) end
  g.line(-1.6,-3.15,-1,-3.15,leaf); g.text(-0.4,-3.15,"?",leaf,0.8)
end
pictures["pd-two-cups"]=function(g)
  for _,k in ipairs({-1,1}) do
    g.dot(k*0.5,k*0.5,0.42,paper,true); g.dot(k*1.03,k*0.5,0.15,sun,true)
  end
  g.path({-0.8,-1,-1.1,-1.4,-0.8,-1.9,-1,-2.3},paper)
end
pictures["pd-switchboard"]=function(g)
  g.line(-3,0.5,3.8,0.5,sun); g.line(0.5,-3,0.5,3.8,blue)
  for _,t in ipairs({{-3,0.5,"01"},{3.6,0.5,"02"},{0.5,-3,"03"},{0.5,3.5,"04"}}) do
    g.dot(t[1],t[2],0.65,shade); g.text(t[1],t[2],t[3],paper,0.9)
  end
end
pictures["pd-umbrella"]=function(g)
  for i=-3,3 do
    local y=-3+math.abs(i)*0.4
    g.line(i+0.9,y-1.6,i+0.5,y-0.5,blue); g.line(0.5,-3.2,i+0.5,y,sun)
  end
end
pictures["pd-shadow-dial"]=function(g)
  g.dot(0.5,0.5,3.1,paper,true); g.line(0.5,0.5,0.5,-2.5,shade,10)
  g.text(0.5,1.8,"XII",sun)
end
pictures["pd-kite"]=function(g)
  g.path({-2.5,2.4,-1,1.5,1.5,-2.5,0.5,-0.3},paper)
  g.path({0.5,-0.3,-1.2,-2.3,0.5,-3.6,2.2,-2.3,0.5,-0.3},red,5)
  g.line(-1.2,-2.3,2.2,-2.3,sun); g.line(0.5,-3.6,0.5,-0.3,sun)
end
pictures["pd-stepping-stones"]=function(g)
  local n=0
  for i=0,5 do for j=0,i%2 do
    n=n+1; g.text(j-0.5,2.5-i,n,paper,0.8)
  end end
  g.dot(-0.2,-1.5,0.17,red)
end
pictures["pd-soft-landing"]=function(g)
  for i=1,16 do
    local x,y=2.3*math.sin(i*math.pi/8),2.3*math.cos(i*math.pi/8)
    g.dot(x,y,0.37,i%2==0 and red or paper); g.dot(x,y,0.15,sun)
  end
end
pictures["pd-parade"]=function(g)
  for i=-2,2 do
    g.line(-2,-5,i*1.1-2,-7,paper); g.dot(i*1.1-2,-7+math.abs(i)*0.4,0.51,({sun,blue,leaf,red,paper})[i+3])
  end
  for i=0,9 do g.line(-4+(i*3)%5,i-2,-3.7+(i*3)%5,i-2.3,red,5) end
end
pictures["pd-dead-letter"]=function(g)
  g.path({-5,-4,4,-4,4,3,-5,3,-5,-4,0,0,4,-4},paper)
  g.dot(2,1.5,1,red,true); g.text(2,1.5,"25",red)
end
pictures["pd-green-ward"]=function(g)
  for _,k in ipairs({-1,1}) do for j=-1,1 do
    local y=j*4
    g.path({k*2,y,k*5,y,k*5,y+0.5},paper)
  end end
  g.path({-5,0,0,0,1.5,-2,2.3,2,3.5,-0.5,6,-0.5},leaf,5)
end
pictures["pd-wedding"]=function(g)
  g.dot(-0.8,-4,1.25,sun,true); g.dot(0.8,-4,1.25,paper,true)
  for i=1,9 do g.dot(0.5*math.sin(i*5),7-i,0.16,i%2==0 and paper or red) end
end
pictures["pd-cinema"]=function(g)
  for _,k in ipairs({-1,1}) do g.line(0.5,5,k*5,-4,sun) end
  g.line(-5,-5,5,-5,shade,78); g.dot(2.4,-5.1,0.86,paper); g.dot(2.8,-5.3,0.7,shade)
  g.path({-4,-4.3,-2,-5.6,-1,-4.8,0,-5.3,2,-4.3},blue,5)
end
pictures["pd-laundry"]=function(g)
  for k=0,1 do
    local y=k*6-6.5
    g.path({-5.5,y,-2.5,y+0.5,0.5,y,3.5,y+0.5,6.5,y},paper)
    for i=1,7 do
      local x=i*1.5-5.5
      if i~=4 then g.line(x,y+0.25,x+0.22,y+1+(i+k)%3*0.54,({red,blue,sun,paper})[(i+k)%4+1],24) end
    end
  end
end
pictures["pd-toll"]=function(g)
  g.text(-3.4,3,"0.00",leaf,1.6); g.text(3.4,3,"99.99",sun,1.35)
  g.path({-2,6,-2,4.6,-2.6,5.2},paper)
end
pictures["pd-negative"]=function(g)
  g.path({3,0,4,0,4,1,3,1,3,0},red,5); g.line(-5,0.5,3,0.5,red)
end
pictures["pd-runway"]=function(g)
  g.text(-8,0,"09",paper,2); g.text(8,0,"27",paper,2)
  g.path({-4,0,4,0,1,-1.7},paper,6); g.line(4,0,1,1.7,paper,6)
end
pictures["pd-whalefall"]=function(g)
  g.path({-14,-4,-10,0,-3,-5,5,-8,12,-6,15,0,12,6,5,8,-3,5,-10,0,-14,4},blue,4)
  g.dot(10,-2,0.75,sun); g.dot(10,-2,0.36,shade)
end
pictures["pd-last-queue"]=function(g)
  for i=0,5 do g.text(i%2==0 and 11 or -11,10-i*4,i%2==0 and " > " or " < ",sun,1.7) end
  g.text(-6,-11.4,"001",leaf,1.5); g.text(0,14,"999",paper,1.5)
end
pictures["pd-rafts"]=function(g)
  g.path({1.5,1.5,1.9,1.8,4.6,1.4},sun); g.path({3,0,3,-3,5.5,-1,3,-1},paper,5)
  for i=1,4 do g.line(4+i,1-i,6+i,1-i,blue) end
end
pictures["pd-dancehall"]=function(g)
  for i=0,18 do
    local a=i*0.33
    for k=1,2 do
      if k==1 or i<12 then
        local r=2+2*k+i*0.17+(i%2)*0.5
        local x,y=r*math.cos(a),r*math.sin(a)
        g.line(x,y,x-0.55*math.sin(a),y+0.55*math.cos(a),k==1 and paper or red,9)
      end
    end
  end
end
pictures["pd-tenement"]=function(g)
  for i=0,5 do g.text(i%2==0 and -2.4 or 2,math.floor(i/2)*10-9,101+100*math.floor(i/2)+i%2,sun) end
  g.path({0,15,0,10,-8,10,-8,7},paper,4)
end
pictures["pd-rain-harvest"]=function(g)
  for i=1,3 do g.path({-1.5,i*6-13,0.5,i*6-11,2.5,i*6-13},blue,6) end
  g.dot(1.5,10.5,2.4,blue,true)
end
pictures["pd-stadium"]=function(g)
  g.text(-5,0,"Fe",paper,2); g.text(5,0,"Cu",sun,2)
  g.path({-9,-6,-10,-6,-10,7,-9,7},paper); g.path({10,-6,11,-6,11,7,10,7},sun)
end
return function(ruin,force)
  local draw=pictures[ruin.name]
  if not draw then return end
  local g=pen(ruin,force)
  draw(g)
  local y=ruin.half+1.6
  g.line(-9,y,9,y,shade,42)
  g.text(0,y,{"pd-postcard."..ruin.name},paper,1)
end

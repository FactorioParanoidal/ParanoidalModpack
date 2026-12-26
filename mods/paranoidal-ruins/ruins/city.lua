-- The city at 25:00. Eight streets in each size band. The physical scene
-- must still read after its temporary chalk overlay has faded. No loot rolls
-- on discovery: what you see was placed with the street, or it is gone.
local lib=require("ruins.lib")
local R,DMG=lib.R,lib.DMG
local City={}
local wall,fence,pole="stone-wall","bi-wooden-fence","small-electric-pole"
local wood,iron="wooden-chest","iron-chest"
local path,paving,stripe="stone-path","concrete","hazard-concrete-left"
local function tile(b,name,x,y) b:tiles_rect(name,x,y,x,y) end
local function lamp(b,x,y,n) b:put("small-lamp",x,y,{station="light"..n}) end

function City.small(def)
  def("pd-growth-marks",function(b)
    for y=-3,2 do b:put(wall,-3,y,{dmg=DMG(20,80)}) end
    for i=0,3 do b:tiles_rect(i==3 and stripe or path,-2,2-i,-2+i,2-i) end
    b:put(fence,-2,-3):put(fence,-1,-3):put("tree-01",2,-2)
    b:tiles_blob("dirt-4",0,1,3,0.65)
  end)
  def("pd-two-cups",function(b)
    b:tiles_rect(paving,-2,-1,1,0):tiles_rect(path,-3,-2,2,1,0.75)
    b:put(wood,-3,0,{items={["raw-fish"]=1}}):put(wood,2,-1)
    b:put("pipe",-1,-1):put("pipe",0,0)
    b:put("stone-furnace",-3,-4,{dmg=DMG(50,90)})
    b:deco("small-scorchmark",-1.6,-2.5)
  end)
  def("pd-switchboard",function(b)
    -- Operator's cross: one arm, two lines. Rotate it to change subscribers.
    b:tiles_rect(stripe,-3,0,3,0):tiles_rect(path,0,-3,0,3)
    b:put("burner-inserter",0,0,{dir="west"})
    b:put(wood,-1,0,{items={["copper-cable"]=R(6,14)}}):put(iron,1,0)
    b:put(wood,0,-1,{items={["electronic-circuit"]=R(2,4)}}):put(iron,0,1)
    b:put(pole,-3,-2):put(pole,3,-2):put(wood,2,2,{items={wood=3}})
  end)
  def("pd-umbrella",function(b)
    b:tiles_rect("water",-3,2,2,3):tiles_rect(path,-1,-1,1,1)
    for x=-3,3 do b:put("pipe",x,math.abs(x)>=2 and -2 or -3) end
    b:put("pipe",0,-2):put("pipe",0,-1):put("small-lamp",0,0)
    b:put("pipe",0,1):put("pipe",1,1):put("pipe",1,0)
    b:deco("dead-grey-trunk",-2.5,0.5)
  end)
  def("pd-shadow-dial",function(b)
    b:put(pole,0,0)
    for i=0,7 do
      local a=i*math.pi/4
      b:put(i==6 and wall or fence,math.floor(3*math.cos(a)+0.5),math.floor(3*math.sin(a)+0.5))
    end
    b:tiles_rect(stripe,0,-3,0,-1):tiles_blob("sand-1",0.5,0.5,3.8)
  end)
  def("pd-kite",function(b)
    b:put(pole,1,-1):put(pole,-3,2,{dead=1})
    b:put("dead-dry-hairy-tree",2,2)
    for i=0,3 do tile(b,path,i-3,2-i) end
    b:tiles_blob("grass-2",1,-1,3,0.8)
  end)
  def("pd-stepping-stones",function(b)
    for i=0,5 do b:tiles_rect(i%2==0 and path or paving,-1,2-i,i%2==0 and -1 or 0,2-i) end
    b:tiles_rect("water",-3,-1,2,0):put("big-sand-rock",1,-3)
    b:put("tree-01",-3,2)
  end)
  def("pd-soft-landing",function(b)
    b:tiles_blob("dirt-4",0,0,1.9):tiles_blob("grass-1",0,0,4)
    b:put("crash-site-spaceship-wreck-small-1",-1,-1,{w=2,h=2}):deco("medium-scorchmark",0,0)
    b:ring(fence,-4,-4,3,3,{gap=0.5,dead=0.25})
    b:put("tree-01",2,-2):put("tree-01",-2,2)
  end)
end

function City.medium(def)
  def("pd-parade",function(b)
    b:tiles_rect(stripe,-2,-6,-2,6,0.55):tiles_rect(paving,-4,-7,0,7):tiles_rect(paving,0,-7,7,-3)
    b:put("car",-3,-5,{dmg=DMG(80,180),dir="northeast"})
    for i=0,3 do b:put(pole,-6+i*4,-8) end
    for y=-2,5,2 do b:put(fence,-5,y):put(fence,1,y) end
    b:scatter_deco(lib.STUMPS,5,nil,{3,0,7,6})
    b:put("small-lamp",5,-1):put("small-lamp",6,-1)
  end):weight(0.65):far(600)
  def("pd-dead-letter",function(b)
    -- The forwarding address is the input. The second postman returns the
    -- undelivered letters to a side room; both arms need their own fuel.
    b:tiles_rect(path,-6,-4,5,3,0.75)
    b:put(iron,-2,0,{items={["copper-plate"]=7}})
    b:put("burner-inserter",-1,0,{dir="west"}):put(wood,0,0)
    b:put("burner-inserter",0,-1,{dir="south"}):put(iron,0,-2)
    b:put(wood,3,2,{items={wood=4}})
    for x=-5,4 do if x~=0 then b:put(fence,x,-1,{dead=0.15}) end end
    b:put("small-lamp",-4,-3):put("small-lamp",4,-3)
    b:tiles_rect(stripe,-1,4,0,7)
  end)
  def("pd-green-ward",function(b)
    b:ring(wall,-7,-7,6,6,{door={{-1,6},{0,6}},gap=0.22,dead=0.2})
    for _,x in ipairs({-5,2}) do for y=-5,3,4 do
      b:tiles_rect("refined-concrete",x,y,x+2,y+1)
      b:put("pipe",x<0 and x-1 or x+3,y)
    end end
    b:put("tree-01",3,-1); b:tiles_blob("grass-1",3,-1,1.9,1,true)
    b:put(wood,0,-5,{items={["raw-fish"]=R(1,3)}})
    b:tiles_rect(paving,-1,-5,0,7)
  end)
  def("pd-wedding",function(b)
    b:tiles_rect("refined-concrete",-3,-7,2,-4):tiles_rect(path,-1,-3,0,7)
    b:tiles_rect("water",-7,-3,6,0)
    for _,x in ipairs({-4,3}) do
      for y=2,6,2 do b:put(fence,x,y):put(fence,x+(x<0 and 1 or -1),y) end
      b:put("tree-01",x,-5)
    end
    b:put("small-lamp",-2,-6):put("small-lamp",1,-6)
  end)
  def("pd-cinema",function(b)
    for x=-5,5 do b:put(wall,x,-6,{dmg=DMG(15,100)}) end
    b:tiles_rect("refined-concrete",-5,-5,5,-4)
    for y=-1,3,2 do for x=-5,5,2 do
      if x~=1 then b:put(fence,x,y,{dead=0.22}) end
    end end
    b:tiles_rect("dirt-4",-6,-3,6,6,0.7)
    b:put("burner-generator",-4,5,{station="projector"})
    b:put(pole,-1,5,{station="mast1"}); lamp(b,0,5,1)
    b:put(wood,3,5,{station="reel",items={wood=4}})
  end):weight(0.8)
  def("pd-laundry",function(b)
    for _,x in ipairs({-6,0,6}) do for _,y in ipairs({-5,1}) do b:put(pole,x,y) end end
    b:tiles_rect("water",-6,4,2,5):tiles_blob("dirt-4",4,4,3)
    b:put("bob-small-storage-tank",4,4,{fluids={water=350}})
    b:put("pipe",4,3):put("pipe",4,2):put(wood,6,5,{items={barrel=1}})
  end)
  def("pd-toll",function(b)
    b:tiles_rect(stripe,0,-8,0,7,0.56):tiles_rect(paving,-5,-8,5,7,0.84)
    for x=-7,7 do if math.abs(x)>5 or math.abs(x)<2 then b:put(wall,x,0) end end
    for x=2,5 do b:put(fence,x,0,{dead=x==4 and 1 or 0}) end
    b:put(iron,0,1,{items={["copper-plate"]=R(2,7)}}):put("small-lamp",0,-1)
    b:tiles_blob("nuclear-ground",-3,0,2,1,true):deco("medium-scorchmark",-3.5,0)
    b:put("dead-grey-trunk",-7,5)
  end)
  def("pd-negative",function(b)
    for i=0,4 do for j=0,4 do
      local light=(i+j)%2==0
      tile(b,light and "refined-concrete" or "nuclear-ground",i-6,j-2)
      if not (i==1 and j==2) then tile(b,light and "nuclear-ground" or "refined-concrete",i+2,j-2) end
    end end
    b:put("small-lamp",-4,-4):put("small-lamp",4,-4)
    b:put(wood,0,5,{items={["refined-concrete"]=1}})
    b:tiles_rect(path,0,-5,0,3)
  end)
end

function City.large(def)
  def("pd-runway",function(b)
    b:tiles_rect(stripe,-15,0,15,0,0.56):tiles_rect(paving,-16,-3,15,3,0.92)
    for x=-15,-10,2 do b:tiles_rect("refined-concrete",x,-3,x,3) end
    for i=1,5 do
      local x=(i-3)*6
      b:put(pole,x,-5,{station="mast"..i}); lamp(b,x,-4,i)
      b:put(pole,x,5,{station="mast"..(i+5)}); lamp(b,x,4,i+5)
    end
    b:put(pole,-14,0,{station="cross"})
    b:put("burner-generator",-13,-8,{station="projector",dmg=DMG(30,75)})
    b:put(wood,-10,-8,{items={wood=6}})
    b:put("big-rock",9,-12):put("big-rock",-5,9)
    b:deco("medium-scorchmark",11,0):scatter_deco(lib.STUMPS,6,nil,{0,7,15,15})
  end):weight(0.7):far(700)
  def("pd-whalefall",function(b)
    b:tiles_blob("sand-1",0,0,14,0.8)
    for x=-12,11 do b:put("pipe",x,0,{dead=0.12}) end
    for _,k in ipairs({-1,1}) do
      for x=-8,6,3 do
        local n=7-math.floor(math.abs(x-2)/2)
        for y=1,n do b:put("pipe",x+math.floor(y*y/20),k*y,{dead=0.14}) end
      end
      for j=1,4 do b:put(wall,-10-j,k*j,{dmg=DMG(60,140)}) end
      b:put("crash-site-spaceship-wreck-medium-1",10,k*4,{w=3,h=2})
    end
    b:put("storage-tank",12,-1,{dmg=DMG(50,110)})
    b:scatter_deco(lib.STUMPS,9)
  end):weight(0.7)
  def("pd-last-queue",function(b)
    -- One long, pointless queue. Keep the two-tile gaps at alternating ends.
    for i=0,5 do
      local y=10-i*4
      local dx=i%2==0 and -1 or 1
      for x=-9,9 do b:put(fence,x+dx,y,{dead=0.08}) end
      b:tiles_rect(path,-11,y+1,11,y+2,0.75)
    end
    b:tiles_rect(stripe,-13,-13,-12,13):tiles_rect(stripe,12,-13,13,13)
    b:tiles_blob("grass-1",-6,-13,3):put("tree-01",-6,-13)
    b:put("small-lamp",10,13):put("small-lamp",-9,-13)
  end)
  def("pd-rafts",function(b)
    -- Paint dry islands first. Don’t bury real buildings under water or
    -- leave a single-cell causeway across which a boat could not pass.
    local isles={{-11,-9},{7,-10},{-2,1},{-11,10},{10,9}}
    for i,v in ipairs(isles) do
      local x,y=v[1],v[2]
      b:tiles_rect(path,x-3,y-3,x+3,y+3)
      if i%2==1 then b:put("tree-01",x+1,y-1) else b:put("stone-furnace",x,y) end
      b:put(fence,x-2,y+2):put(fence,x-1,y+2)
    end
    b:tiles_rect(paving,2,0,4,1):put(wood,3,0,{items={wood=6,["raw-fish"]=2}})
    b:put(pole,1,1):tiles_rect("water",-14,-13,13,13)
    b:put(wood,4,14,{items={landfill=12}})
  end):weight(0.6):far(600)
  def("pd-dancehall",function(b)
    for i=-5,4 do for j=-5,4 do
      b:tiles_rect((i+j)%2==0 and path or paving,2*i,2*j,2*i+1,2*j+1,0.95)
    end end
    for _,x in ipairs({-12,11}) do
      for y=-10,10,5 do b:put("small-lamp",x,y,{dead=0.2}) end
    end
    b:tiles_rect("refined-concrete",-5,-14,4,-11)
    b:put("programmable-speaker",-4,-13):put("programmable-speaker",3,-13,{dead=1})
    b:put("tree-01",1,11):ring(fence,-14,-15,13,13,{gap=0.44,dead=0.3})
  end)
  def("pd-tenement",function(b)
    -- Six households, six different floor plans, a common stairwell.
    for i=0,5 do
      local x,y=i%2==0 and -13 or 3,math.floor(i/2)*10-14
      local door=x+(i%2==0 and 9 or 0)
      b:ring(wall,x,y,x+9,y+8,{door={{door,y+4},{door,y+5}},gap=0.3,dead=0.22})
      if i==2 then b:tiles_rect("water",x+3,y+3,x+5,y+5) end
      b:tiles_rect(i%2==0 and path or paving,x+1,y+1,x+8,y+7,0.73)
      if i==0 then b:put("tree-01",x+4,y+2):put("tree-01",x+6,y+5)
      elseif i==1 then b:put("stone-furnace",x+6,y+1):put(wood,x+5,y+5,{items={wood=3}})
      elseif i==2 then b:put("pipe",x+2,y+5):put("pipe",x+2,y+6)
      elseif i==3 then b:put("burner-assembling-machine",x+3,y+2,{dmg=DMG(30,60)})
      elseif i==4 then
        for k=1,3 do b:put("small-lamp",x+1+2*k,y+2,{station="window"..k}) end
      else b:deco("big-scorchmark",x+4,y+4):put("dead-grey-trunk",x+5,y+4) end
    end
    b:tiles_rect(stripe,-1,-14,0,14,0.6)
  end):weight(0.65):far(600)
  def("pd-rain-harvest",function(b)
    b:tiles_blob("dirt-4",0,0,14,0.74)
    for y=-12,8 do b:put("pipe",0,y) end
    for i=1,3 do
      local y=i*7-15
      for _,k in ipairs({-1,1}) do
        for x=1,4+i*2 do b:put("pipe",k*x,y,{dead=0.16}) end
        for j=1,4 do b:put("pipe",k*(4+i*2),y-j) end
        b:put("big-sand-rock",k*(5+i*2)-1,y-6)
      end
    end
    b:put("storage-tank",0,9,{fluids={water=R(800,2000)}})
    b:put(iron,-3,10,{items={pipe=6,barrel=2}})
    b:tiles_rect(path,-2,12,4,14)
  end)
  def("pd-stadium",function(b)
    -- Two different lap lengths, one actual competitor from each stock.
    for i=1,2 do
      local w,h=6+i,3+i
      for x=-w,w do
        -- Three tiles at each split: a normal belt moves less than two
        -- tiles between the journal's samples. The north middle is the loader.
        local north=x==0 and "lap"..i or math.abs(x)==1 and "north"..i..":"..x or nil
        local south=math.abs(x)<=1 and "south"..i..":"..x or nil
        b:put("bob-basic-transport-belt",x,-h,{dir=x==w and "south" or "east",station=north})
        b:put("bob-basic-transport-belt",x,h,{dir=x==-w and "north" or "west",station=south})
      end
      for y=-h+1,h-1 do
        b:put("bob-basic-transport-belt",w,y,{dir="south"}):put("bob-basic-transport-belt",-w,y,{dir="north"})
      end
    end
    b:put(iron,0,0,{station="runners",items={["iron-plate"]=1,["copper-plate"]=1}})
    b:tiles_rect(stripe,0,-7,0,-3):tiles_rect("grass-1",-6,-3,6,3)
    for _,k in ipairs({-1,1}) do for x=-10,10,2 do
      b:put(fence,x,k*8,{dead=0.25}):put(fence,x,k*10,{dead=0.35})
    end end
    b:put(pole,10,-6):put(pole,-10,-6)
  end):weight(0.45):far(900):tag("rare")
end
return City

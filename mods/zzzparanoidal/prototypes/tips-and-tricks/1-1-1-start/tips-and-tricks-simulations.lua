local lesson = require("prototypes.tips-and-tricks.lesson")
local simulations = {}

-- Work backwards from the product. The output belt is blocked, not starved.
simulations.introduction = lesson('start',4,240,[=[
    text(0,-3.95,'P A R A N O I D A L',gold,1.52)
    local steps={'iron-plate','assembling-machine-1','iron-gear-wheel','iron-chest'}
    local frames={}
    for i,name in ipairs(steps) do
        local x=(i-2.5)*6.45
        box(x,-0.45,4.4,4.5,paper)
        frames[i]=box(x,-0.45,4.4,4.5,edge,true)
        icon(x,-0.96,name,1.66)
        text(x,0.93,L('stage-'..i),muted)
        if i<4 then arrow(x+2.35,-0.45,x+4.12,-0.45,blue) end
    end
    local slots={}
    for i=1,5 do slots[i]=box(7.86+0.6*i,2.4,0.48,0.38,red) end
    local answer=text(0,3.54,'',green,1.17)
    local gear=icon(5.62,-0.45,'iron-gear-wheel',0.61)
    return function(t,i,f,changed)
        if changed then
            for j,frame in ipairs(frames) do frame.color=(j==5-i and (j==4 and red or gold) or edge) end
            for j,slot in ipairs(slots) do slot.color=i<4 and red or (j==1 and green or edge) end
            answer.text=L('check-'..i)
            gear.visible=i==4
        end
        if i==4 then gear.target={5.62+1.66*(t%75)/75,-0.45} end
    end
]=])

-- Demonstrate the break and the recovery without manipulating real files.
simulations.update = lesson('update',3,270,[=[
    local icons={'transport-belt','inserter','assembling-machine-2'}
    local borders={}
    for i=1,3 do
        local x=(i-2)*7.65
        box(x,-1,5,4.9,paper)
        borders[i]=box(x,-1,5,4.9,green,true)
        icon(x,-1.62,icons[i],1.65)
        text(x,0.48,L('part-'..i),muted)
        if i<3 then line(x+2.52,-1,x+5.13,-1,muted,3) end
    end
    local mark=text(0,-4.06,'',red,1.14)
    local result=text(0,3.14,'',green,1.2)
    local dot=cursor(green)
    return function(t,i,f,changed)
        local broken=i==2
        if changed then
            mark.text=L('set-'..i)
            mark.color=broken and red or blue
            borders[2].color=broken and red or green
            result.text=L('choice-'..i)
            result.color=broken and red or green
            dot.color=result.color
        end
        dot.target={-5.06+(broken and 2.45 or 10.1)*(t%135)/135,-1}
    end
]=])
return simulations

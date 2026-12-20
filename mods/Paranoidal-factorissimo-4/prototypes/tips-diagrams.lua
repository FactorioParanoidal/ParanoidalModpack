-- The cutaways illustrate both sides of the wall on a single simulation surface.
local diagrams = {}
local common = [=[
local sim, surface = game.simulation, game.surfaces[1]
sim.camera_position, sim.camera_zoom, sim.hide_cursor = {0,0}, 0.83, true
surface.always_day = true
local white, gold, green = {1,1,1}, {1,0.78,0.25}, {0.5,1,0.4}
local blue, red, grey = {0.3,0.8,1}, {1,0.36,0.25}, {0.55,0.63,0.68}
local function label(x,y,key,color)
    return rendering.draw_text{surface=surface,target={x,y},alignment='center',vertical_alignment='middle',
        font='default-bold',scale=1.13,color=color or white,text={'factory-lesson.'..key}}
end
local function icon(x,y,item,size)
    return rendering.draw_sprite{surface=surface,target={x,y},sprite='item/'..item,x_scale=size,y_scale=size}
end
local function box(x,y,w,h,c,fill)
    return rendering.draw_rectangle{surface=surface,left_top={x-w/2,y-h/2},right_bottom={x+w/2,y+h/2},
        width=3,filled=fill or false,color=c,draw_on_ground=true}
end
local function dot(x,y,c)
    return rendering.draw_circle{surface=surface,target={x,y},radius=0.19,color=c,filled=true}
end
local function number(x,y,n,c)
    local value=label(x,y,'value',c)
    value.text=tostring(n)
    return value
end
box(0,0,27,13.4,{0.04,0.065,0.085},true)
local caption=label(0,5.75,'value',gold)
local function scene()
]=]
local function lesson(name, phases, duration, body)
    local clock = string.format([=[
end
local update, tick, last = scene(), 0, nil
local function step()
    local i=math.floor(tick/%d)%%%d+1
    if i~=last then caption.text={'factory-lesson.%s-'..i} end
    update(i,(tick%%%d)/%d,tick)
    last, tick=i,tick+3
end
step()
script.on_nth_tick(3, step)
]=], duration, phases, name, duration, duration)
    return {init=common..body..clock, mods={}, generate_map=false}
end

diagrams.introduction = lesson('size',4,210,[=[
    label(-8,-5.7,'outside',blue)
    label(-3,-5.7,'inside',green)
    local frames={}
    for i,pair in ipairs({{8,30},{12,46},{16,60},{20,90}}) do
        local y=-6.1+i*2.39
        frames[i]=box(-7,y,11.4,2.25,gold)
        icon(-11.25,y,'factory-'..i,1.56)
        number(-8,y,pair[1]..' × '..pair[1],blue)
        number(-3.52,y,pair[2]..' × '..pair[2],green)
    end
    label(6,-5.7,'pole',blue)
    box(4,0,6,6,grey)
    box(9,-1,6,6,{0.15,0.39,0.56},true)
    box(9,-1,6,6,blue)
    icon(9,-1,'small-electric-pole',1.8)
    local factory=icon(4,0,'factory-1',3)
    box(4,3,1.5,0.35,gold,true)
    label(7,3.8,'gate',gold)
    local player=dot(4,4.7,green)
    return function(i,f)
        for k,r in ipairs(frames) do r.visible=k==i end
        factory.sprite='item/factory-'..i
        player.target={4,4.7-f*2.7}
    end
]=])

-- Indicator colours and direction/dot conventions from component.lua.
local ports = [=[
    local rows={{'transport-belt',green},{'pipe',blue},{'steel-chest',{0.83,0.53,0.32}},
                {'heat-pipe',red},{'factory-circuit-connector',gold}}
    local border,lights={},{}
    for j,row in ipairs(rows) do
        local y=(j-3)*2.02
        border[j]=box(0,y,25.3,1.9,row[2])
        label(-9.45,y,'type-'..j,row[2])
        icon(-5,y,row[1],1.28)
        icon(5,y,row[1],1.28)
        box(0,y,0.2,1.7,grey,true)
        lights[j]=dot(0,y,row[2])
        if research then
            if j==1 then
                for k,v in ipairs({'underground-belt','loader','inserter'}) do icon(6.5+k*1.52,y,v,1.17) end
            else
                local technology=({'','fluid','chest','heat','circuit'})[j]
                rendering.draw_sprite{surface=surface,target={9.5,y},sprite='technology/factory-connection-type-'..technology}
            end
        else
            if j<=3 then number(1.7,y,'→',row[2]) end
            label(9.5,y,'mode-'..j,row[2])
        end
    end
    label(-5,-5.82,'outside',grey)
    label(5,-5.82,'inside',grey)
    label(0,-5.82,'wall',white)
    return function(i,f)
        for j,r in ipairs(border) do
            r.visible=i==j
            local moving=j<4 and i==j
            lights[j].target={moving and (f*8-4) or 0,(j-3)*2.02}
        end
    end
]=]
diagrams.connections = lesson('link',5,216,'local research=true\n'..ports)
diagrams.settings = lesson('port',5,216,'local research=false\n'..ports)

diagrams.recursion = lesson('nest',3,300,[=[
    local answers={}
    for i,inner in ipairs({1,2,3}) do
        local x=(i-2)*8.4
        box(x,-0.55,7.36,7.1,grey)
        icon(x-2.27,-2.81,'factory-2',1.49)
        number(x,-2.81,'II',blue)
        icon(x,0.15,'factory-'..inner,2)
        number(x,2,({'I','II','III'})[i],white)
        answers[i]=label(x,4.14,'value',grey)
    end
    local title=label(0,-5.58,'value',gold)
    return function(i,f)
        title.text={'factory-lesson.level-'..i}
        for j,a in ipairs(answers) do
            local allowed=i==3 or (i==2 and j==1)
            a.text=f<0.44 and '?' or {'factory-lesson.'..(allowed and 'active' or 'offline')}
            a.color=f<0.44 and grey or (allowed and green or red)
        end
    end
]=])

local reductions = {}
for i,tier in ipairs(require('prototypes.hull-config')) do reductions[i]=tier.reduction end
diagrams.hull = lesson('hull',3,300,'local reduction={'..table.concat(reductions,',')..'}\n'..[=[
    label(-6.5,-5.65,'hit',white)
    label(6.6,-5.65,'alarm',red)
    for i,n in ipairs(reduction) do
        local y=(i-2)*3.1
        number(-11.45,y,({'I','II','III'})[i],gold)
        box(-7,y,6,0.74,green,true)
        box(-10+3*(1-n/100),y,6*(1-n/100),0.74,red,true)
        number(-7,y-0.91,'−'..n..'%',green)
        number(-2.51,y,100-n,white)
    end
    local outer=box(6.6,-0.5,9,7.2,red)
    local inner=box(7.7,0,4.5,4,red)
    icon(3.83,-2.24,'factory-2',2)
    icon(7.7,0,'factory-1',2)
    local timer=label(6.6,4.16,'value',gold)
    return function(_,_,t)
        local remaining=math.max(0,10-math.floor(t%900/60))
        local light=remaining>0 and t%60<36 and red or grey
        outer.color,inner.color=light,light
        timer.text={'factory-lesson.seconds',remaining}
    end
]=])
return diagrams

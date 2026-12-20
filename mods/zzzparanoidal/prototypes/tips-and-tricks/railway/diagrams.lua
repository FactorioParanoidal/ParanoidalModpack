-- Animated reference cards complement the real train demonstrations in simulations.lua.
-- Travel along the diagrams is illustrative, not simulated train physics.
local lesson = require("prototypes.tips-and-tricks.lesson")
local diagrams = {}

diagrams.path = lesson('path',3,245,[=[
    local engines={'yir_usl','locomotive','bob-locomotive-2','bob-locomotive-3','bet-locomotive','hiend_loco'}
    local cards={}
    for i,name in ipairs(engines) do
        local x=(i-3.5)*4.23
        box(x,-0.52,3.8,7.48,paper)
        cards[i]=box(x,-0.52,3.8,7.48,edge,true)
        icon(x,-3.16, i==1 and 'scrap-rail' or (i<5 and 'rail' or 'bet-fuel-1-full'),0.98)
        icon(x,-1,'entity/'..name,1.58)
        local speed=math.floor(prototypes.entity[name].max_speed*216+0.5)
        text(x,1.13,speed,blue,1.45)
        meter(x-1.42,2.4,2.84,speed/432,blue)
    end
    local engine=icon(-11,4,'entity/yir_usl',0.86)
    track(-12,4,12)
    return function(t,i,f,changed)
        if changed then
            for j,frame in ipairs(cards) do
                local group=j==1 and 1 or (j<5 and 2 or 3)
                frame.color=group==i and gold or edge
            end
            engine.sprite='entity/'..engines[({1,2,5})[i]]
        end
        engine.target={-11.6+f*23.2,4}
    end
]=])

diagrams.stock = lesson('stock',3,255,[=[
    local engines={
        {'yir_usl',200,20},{'locomotive',800,25},{'bob-locomotive-2',1100,30},{'bob-locomotive-3',1350,35},
        {'bob-armoured-locomotive',750,22.5},{'bob-armoured-locomotive-2',1000,27.5},
        {'bob-armoured-locomotive-3',1600,32.5},{'bet-locomotive',1000,40},{'hiend_loco',1800,45},
    }
    local wagons={{'yir_us_cargo',10},{'cargo-wagon',20},{'bob-cargo-wagon-2',40},{'bob-cargo-wagon-3',60},
        {'bob-armoured-cargo-wagon',40},{'bob-armoured-cargo-wagon-2',60},{'bob-armoured-cargo-wagon-3',80},{'hiend_wagon',60}}
    text(-8.88,-4.32,L('speed'),blue)
    text(-3.78,-4.32,L('power'),gold)
    text(1.38,-4.32,L('efficiency'),green)
    text(8.7,-4.32,L('slots'),gold)
    line(4.4,-4.68,4.4,4.51,edge,2)
    for i,row in ipairs(engines) do
        local y=-4.23+i*0.92
        icon(-12.03,y,'entity/'..row[1],0.8)
        local speed=math.floor(prototypes.entity[row[1]].max_speed*216+0.5)
        meter(-11.12,y,2.59,speed/432,blue)
        text(-6.92,y,speed,nil,0.98,'right')
        meter(-6.02,y,2.59,row[2]/1800,gold)
        text(-1.68,y,row[2],nil,0.98,'right')
        meter(-0.88,y,2.59,row[3]/45,green)
        text(3.78,y,row[3]..'%',nil,0.98,'right')
    end
    for i,row in ipairs(wagons) do
        local y=i-4.3
        icon(5.64,y,'entity/'..row[1],0.86)
        meter(6.7,y,4.1,row[2]/80,gold)
        text(12.05,y,row[2],nil,1,'right')
    end
    local marks={box(-4.37,-2.39,16.3,0.91,gold,true),box(-4.37,3.59,16.3,1.84,gold,true),box(8.7,2.71,7.36,0.95,gold,true)}
    return function(_,i,_,changed)
        if changed then for j,mark in ipairs(marks) do mark.visible=i==j end end
    end
]=])

diagrams.fuel = lesson('fuel',3,260,[=[
    local fuels={ 'coal','solid-fuel','angels-pellet-coke','rocket-fuel','bob-enriched-fuel','high-octane-enriched-fuel',
        'nuclear-fuel','clowns-turbonuclear-fuel','bet-fuel-1-full','bet-fuel-2-full','bet-fuel-3-full','bet-fuel-4-full' }
    for _,x in ipairs({-6.38,6.38}) do
        text(x-1.61,-4.19,L('accel'),gold)
        text(x+3.26,-4.19,L('top'),blue)
    end
    for n,id in ipairs(fuels) do
        local x=n<=6 and -12 or 0.76
        local y=-3.12+((n-1)%6)*1.38
        local fuel=prototypes.item[id]
        icon(x+0.48,y,id,0.98)
        for k,mult in ipairs({fuel.fuel_acceleration_multiplier,fuel.fuel_top_speed_multiplier}) do
            local start=x+1.49+(k-1)*4.97
            meter(start,y,2.55,mult/3.5,k==1 and gold or blue)
            text(start+4.49,y,'×'..string.format('%.3g',mult),nil,1,'right')
        end
    end
    local marks={box(-6.39,-1.05,12.41,5.51,gold,true),box(-6.39,1.02,12.41,1.31,gold,true),box(6.37,3.78,12.41,1.31,gold,true)}
    return function(_,i,_,changed)
        if changed then for j,mark in ipairs(marks) do mark.visible=j==i end end
    end
]=])

diagrams.overload = lesson('load',3,235,[=[
    local rows={{1,0},{1,20},{3,60}}
    local marks={}
    for i,row in ipairs(rows) do
        local y=(i-2)*2.85
        local empty=2000+row[1]*1000
        local mass=empty+row[2]*150
        local factor=math.max(0.1,empty/mass)
        marks[i]=box(-4.86,y,15.55,2.53,gold,true)
        icon(-11.8,y,'locomotive',1.14)
        for j=1,row[1] do
            local x=-11.8+1.55*j
            icon(x,y-0.27,'cargo-wagon',1.02)
            text(x,y+0.72,row[2]/row[1],muted,0.93)
        end
        meter(-5.84,y-0.45,5.58,mass/14000,muted)
        meter(-5.84,y+0.45,5.58,factor,green)
        text(2.42,y-0.45,mass,muted,1,'right')
        text(2.42,y+0.45,math.floor(100*factor+0.5)..'%',green,1,'right')
    end
    text(-3.45,-4.49,L('mass'),muted,0.94)
    text(8.05,-4.31,L('curve'),blue)
    line(5.1,3.6,5.1,0,edge,7)
    for j=1,20 do
        local a,b=(j-1)*math.pi/40,j*math.pi/40
        line(8.1-3*math.cos(a),-3*math.sin(a),8.1-3*math.cos(b),-3*math.sin(b),gold,7)
    end
    line(8.1,-3,12,-3,edge,7)
    text(9.45,0,'50%',gold,1.4)
    text(8.7,2.68,'100%',muted,1.24)
    local train=icon(5.1,3.6,'locomotive',1.18)
    return function(t,i,f,changed)
        if changed then for j,mark in ipairs(marks) do mark.visible=i==j end end
        local d=f*(7.5+3*math.pi)
        if d<3.6 then train.target={5.1,3.6-d}
        elseif d<3.6+3*math.pi then
            local a=(d-3.6)/6
            train.target={8.1-3*math.cos(a),-3*math.sin(a)}
        else train.target={8.1+d-3.6-3*math.pi,-3} end
    end
]=])

diagrams.mu = lesson('pair',3,260,[=[
    local rows={{1,0,0,-1},{1,-1,0,0},{1,0,0,-1}}
    local marks,answers={},{}
    for i,layout in ipairs(rows) do
        local y=(i-2)*3.04
        marks[i]=box(0,y,25.2,2.83,gold,true)
        text(-12,y,L('pair-mode-'..i),muted,1.02,'left')
        track(-5,y+0.53,4.58)
        for j,d in ipairs(layout) do
            local x=(j-2.5)*2.32
            icon(x,y+0.02,d==0 and 'cargo-wagon' or 'locomotive',1.16)
            if d~=0 then arrow(x+0.68*d,y-0.93,x-0.68*d,y-0.93,(i==1 and d<0) and red or green) end
        end
        answers[i]=text(9.54,y,'?',gold,1.56)
    end
    local direction=cursor(blue)
    return function(t,i,f,changed)
        if changed then
            for j,mark in ipairs(marks) do
                mark.visible=i==j
                answers[j].text='?'
                answers[j].color=muted
            end
        end
        if f>=0.5 and f<0.51 then
            answers[i].text=i==1 and '×1' or '×2'
            answers[i].color=i==1 and gold or green
        end
        direction.target={4.58-9.58*f,(i-2)*3.04+0.53}
    end
]=])

diagrams.electric = lesson('charge',4,160,[=[
    icon(-10.2,0,'bet-charger-1',2)
    icon(1.42,0,'bet-locomotive',2)
    text(-10.2,1.8,L('charger'),blue)
    text(1.42,1.8,L('locomotive'),blue)
    arrow(-9.24,-1.3,-7.2,-2.64,green)
    arrow(-7.2,-2.64,-1.27,-2.64,green)
    arrow(-1.27,-2.64,0.52,-1.22,green)
    arrow(0.52,2.18,-1.24,2.98,gold)
    arrow(-1.24,2.98,-7.24,2.98,gold)
    arrow(-7.24,2.98,-9.24,2.18,gold)
    text(-4.25,-3.98,L('full'),green)
    text(-4.25,4.03,L('empty'),gold)
    local pack=icon(-10.2,0,'bet-fuel-1-empty',1.03)
    local nodes={{-9,-1.4},{-7.2,-2.64},{-1.27,-2.64},{0.6,-1.2},{0.6,2.18},{-1.24,2.98},{-7.24,2.98},{-9,2.18}}
    line(4.3,-4.48,4.3,4.48,edge,2)
    text(8.4,-4.06,L('charge-rate'),blue)
    for j,rate in ipairs({1,5,25,50}) do
        local y=-2.56+(j-1)*2.03
        icon(5.6,y,j==4 and 'super_charger' or 'bet-charger-'..j,1.28)
        text(7.43,y,'×'..rate,gold)
        text(11.98,y,L('mw',rate*2),nil,1,'right')
    end
    return function(t,i,f,changed)
        if changed then pack.sprite=i<=2 and 'item/bet-fuel-1-full' or 'item/bet-fuel-1-empty' end
        local pos=(i-1)*2+f*2
        local a,b=nodes[math.floor(pos)+1],nodes[math.floor(pos+1)%8+1]
        pack.target={a[1]+(b[1]-a[1])*(pos%1),a[2]+(b[2]-a[2])*(pos%1)}
    end
]=])

diagrams.elevated = lesson('bridge',3,260,[=[
    local spans={11,16,24}
    local marks={}
    text(-7.92,-4.23,L('support'),blue)
    text(5.46,-4.23,L('wire'),gold)
    for i,n in ipairs(spans) do
        local y=(i-2)*2.83+0.32
        local reach=n*0.43
        local id=i==1 and 'rail-support' or 'paranoidal-rail-support-'..i
        icon(-11.27,y,id,1.42)
        line(-8.7,y+0.77,-8.7,y-0.29,muted,5)
        line(-8.7,y-0.29,-8.7+reach,y-0.29,blue,6)
        text(-8.7+reach/2,y+0.52,n,blue,1.08)
        meter(3.28,y,6.72,n/24,gold)
        text(11.48,y,n*2,gold,1.2)
        marks[i]=box(0,y,25.05,2.55,gold,true)
    end
    local train=icon(0,0,'locomotive',0.86)
    return function(t,i,f,changed)
        if changed then for j,frame in ipairs(marks) do frame.visible=i==j end end
        train.target={-8.7+spans[i]*0.43*f,(i-2)*2.83-0.53}
    end
]=])
return diagrams

-- Each example is confined to the tips surface. Never switch real controllers,
-- reset a lab, or ask the sandbox control script to touch the player's base.
local lessons = {}
local common = [=[
local sim,surface=game.simulation,game.surfaces[1]
sim.camera_position,sim.camera_zoom,sim.hide_cursor={0,0},0.83,true
surface.always_day=true
local white,blue,gold,green,red={1,1,1},{0.36,0.82,1},{1,0.76,0.26},{0.48,1,0.51},{1,0.4,0.32}
local function L(k) return {'bpsb-lesson.'..k} end
local function text(x,y,key,color)
    return rendering.draw_text{surface=surface,target={x,y},text=L(key),alignment='center',vertical_alignment='middle',
        use_rich_text=true,font='default-bold',color=color or white,scale=1.1}
end
local function icon(x,y,id,size)
    return rendering.draw_sprite{surface=surface,target={x,y},sprite=id:find('/') and id or 'item/'..id,
        x_scale=size or 1.4,y_scale=size or 1.4,render_layer='light-effect'}
end
local function box(x,y,w,h,color,fill)
    return rendering.draw_rectangle{surface=surface,left_top={x-w/2,y-h/2},right_bottom={x+w/2,y+h/2},
        color=color,draw_on_ground=true,filled=fill or false,width=3}
end
local function bench(x,y,name)
    return surface.create_entity{name=name,position={x,y},force='player',direction=defines.direction.east}
end
box(0,0,27,13.4,{0.04,0.07,0.1},true)
local hint=text(0,5.75,'blank',gold)
local function scene()
]=]
local function lesson(name,body)
    local clock = [=[
end
local update,tick,last=scene(),0,nil
local function step()
    local phase=math.floor(tick/270)%3+1
    if phase~=last then hint.text=L(topic..'-'..phase) end
    update(phase,tick%270/270,phase~=last)
    tick,last=tick+3,phase
end
step()
script.on_nth_tick(3,step)
]=]
    lessons[name]={init='local topic="'..name..'"\n'..common..body..clock,mods={},generate_map=false,checkboard=true}
end

-- A real ghost line is built and dismantled on this surface only.
local build = [=[
    text(0,-5.45,topic..'-title',blue)
    local reset=topic=='reset'
    local plan=icon(-9,0,'blueprint',2)
    local right=icon(9,0,reset and 'utility/reset' or 'blueprint',2)
    text(-9,2.1,reset and 'saved' or 'library')
    text(9,2.1,reset and 'clear' or 'base')
    box(0,0,12,6,blue)
    local row={}
    local function clear()
        for _,e in pairs(row) do if e.valid then e.destroy() end end
        row={}
    end
    return function(i,f,changed)
        if changed then
            if i==1 then
                clear()
                for x=-4,4 do
                    row[x]=surface.create_entity{name='entity-ghost',inner_name='transport-belt',force='player',
                        position={x+0.5,0.5},direction=defines.direction.east}
                end
            elseif reset and i==2 then
                clear()
            elseif reset then
                row[0]=bench(0.5,0.5,'iron-chest')
            end
        end
        if i==(reset and 1 or 2) then
            local x=math.floor(f*9)-4
            if row[x] and row[x].valid and row[x].type=='entity-ghost' then
                local _,built=row[x].revive()
                if built then row[x]=built end
            end
        end
        plan.target={-9+5*(i==(reset and 3 or 1) and f or 0),-0.8}
        right.visible=reset and i==2 or not reset and i==3
    end
]=]
lesson('introduction',build)
lesson('reset',build)

-- Compare two choices one row at a time. Labels describe the actual outcomes,
-- not clickable controls or a claimed live view of a player's force.
local function compare(name,left,right,icons)
    lesson(name,string.format('local left,right=%q,%q\nlocal icons={%q,%q,%q}\n',left,right,icons[1],icons[2],icons[3])..[=[
        text(-6.9,-5.45,left,blue)
        text(6.9,-5.45,right,green)
        local borders,answers={},{}
        for j,sprite in ipairs(icons) do
            local y=(j-2)*3.05
            icon(0,y,sprite,1.51)
            borders[j]=box(0,y,25.4,2.86,gold)
            text(-6.9,y,topic..'-a'..j,white)
            answers[j]=text(6.9,y,'blank',white)
        end
        local marker=icon(0,0,'blueprint',0.66)
        return function(i,f,changed)
            for j,b in ipairs(borders) do
                if changed then b.visible=j==i end
                answers[j].text=j==i and f<0.39 and '?' or L(topic..'-b'..j)
            end
            marker.target={-11.7+23.4*math.min(1,f*2.5),(i-2)*3.05+1.1}
        end
    ]=])
end
compare('isolation','full','none',{'lab','infinity-chest','utility/reset'})
compare('choice','personal','team',{'blueprint','blueprint-book','utility/reset'})
compare('god','none','full',{'construction-robot','iron-chest','blueprint'})
compare('properties','setting','effect',{'space-location/nauvis','small-electric-pole','solar-panel'})
if mods['Paranoidal-factorissimo-4'] then
    compare('factory','inside','lab',{'construction-robot','utility/reset','factory-1'})
end

lesson('force',[=[
    text(-7,-5.4,'base',blue)
    text(7,-5.4,'lab',green)
    box(-7,0,10,8,blue)
    box(7,0,10,8,green)
    icon(-7,0,'gun-turret',2.4)
    icon(7,0,'lab',2.4)
    text(0,-3,'relay',gold)
    local warning=text(-7,2.55,'attack',red)
    local event=text(7,2.55,'alert',red)
    local route=icon(0,0,'repair-pack',1.06)
    return function(i,f)
        warning.visible=i<3
        event.visible=i==2
        route.visible=i>1
        route.target={i==2 and -7+14*f or 7-14*f,-2}
    end
]=])

-- Feed an actual belt from a finite test stream. Leave the end blocked for
-- one phase, then drain it. No infinite entities can spill into another save.
lesson('recipes',[=[
    text(0,-5.4,'test',blue)
    for i,name in ipairs({'electric-energy-interface','infinity-pipe','heat-interface','infinity-cargo-wagon','loader'}) do
        icon((i-3)*3.5,-2.9,name,1.25)
    end
    icon(-10,0.5,'infinity-chest',1.8)
    icon(10,0.5,'infinity-chest',1.8)
    text(-10,2.5,'input',green)
    local output=text(10,2.5,'output',green)
    local first,last
    for x=-8,7 do
        local belt=bench(x+0.5,0.5,'transport-belt')
        if x==-8 then first=belt.get_transport_line(1) end
        if x==7 then last=belt.get_transport_line(1) end
    end
    return function(i,_,changed)
        if changed then
            output.text=L(i==2 and 'blocked' or 'output')
            output.color=i==2 and red or green
        end
        if i~=2 then last.remove_item{name='iron-plate',count=1} end
        first.insert_at_back{name='iron-plate',count=1}
    end
]=])
return lessons

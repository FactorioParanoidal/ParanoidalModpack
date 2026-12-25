-- Each tip gets only its own drawing code. No control stage, player or shared clock.
-- Coordinates are in tiles; text, markers and sprites are reused across frames.
local canvas = [=[
local sim, surface = game.simulation, game.surfaces[1]
local paper, edge, muted = {0.063,0.091,0.13}, {0.22,0.29,0.36}, {0.70,0.78,0.85}
local gold, blue, green, red = {1,0.73,0.29}, {0.34,0.79,1}, {0.55,0.94,0.42}, {1,0.39,0.31}
local function L(key, ...) return {'paranoidal-lesson.'..key, ...} end
local function text(x,y,value,color,size,align)
    return rendering.draw_text{surface=surface,target={x,y},text=value,font='default-bold',use_rich_text=true,
        color=color or {1,1,1},scale=size or 1.06,alignment=align or 'center',vertical_alignment='middle'}
end
local function box(x,y,w,h,color,outline)
    return rendering.draw_rectangle{surface=surface,left_top={x-w/2,y-h/2},right_bottom={x+w/2,y+h/2},
        width=2,filled=not outline,color=color,draw_on_ground=true}
end
local function line(x,y,u,v,color,width)
    return rendering.draw_line{surface=surface,from={x,y},to={u,v},color=color,width=width or 3,draw_on_ground=true}
end
local function arrow(x,y,u,v,color)
    local a,b = u-x,v-y
    local len = math.sqrt(a*a+b*b)
    a,b = a/len,b/len
    line(x,y,u,v,color)
    for i=-1,1,2 do line(u,v,u-0.38*a+i*0.23*b,v-0.38*b-i*0.23*a,color) end
end
local function icon(x,y,id,scale)
    local path = id:find('/') and id or 'item/'..id
    return rendering.draw_sprite{sprite=path,surface=surface,target={x,y},x_scale=scale or 1,y_scale=scale or 1,
        render_layer='light-effect'}
end
local function meter(x,y,w,f,color)
    box(x+w/2,y,w,0.35,edge)
    box(x+w*f/2,y,w*f,0.35,color)
end
local function cursor(color)
    return rendering.draw_circle{surface=surface,target={0,0},color=color,radius=0.16,filled=true}
end
local function track(x,y,u)
    for i=x,u,0.48 do line(i,y-0.34,i,y+0.34,edge,4) end
    line(x,y-0.21,u,y-0.21,muted,2)
    line(x,y+0.21,u,y+0.21,muted,2)
end
local function build()
    sim.camera_position={0,0}
    sim.camera_zoom=0.83
    sim.camera_alt_info=false
    sim.hide_cursor=true
    surface.always_day=true
    box(0,0,27,13.4,{0.025,0.038,0.058})
    box(0,-5.7,25.8,1.35,paper)
    box(-12.77,-5.7,0.15,1.35,gold)
    text(-12.34,-5.7,L(id..'-title'),gold,1.22,'left')
    local counter=text(12.32,-5.7,'',muted,1,'right')
    line(-12.75,4.85,12.75,4.85,edge,2)
    local hint=text(0,5.75,'',nil,1.06)
    local function draw()
]=]
local loop = [=[
    end
    local animate=draw()
    local phase
    return function(t)
        local step=math.floor(t/duration)%count+1
        local changed=step~=phase
        if changed then
            counter.text=step..' / '..count
            hint.text=L(id..'-'..step)
            phase=step
        end
        animate(t,step,(t%duration)/duration,changed)
    end
end
local time, frame=0,nil
local function update()
    if not frame then frame=build() end
    frame(time)
    time=time+2
end
script.on_nth_tick(2,function()
    local ok,err=pcall(update)
    if not ok then
        script.on_nth_tick(2,nil)
        log('Paranoidal lesson '..id..': '..tostring(err))
        pcall(text,0,0,L('error'),red)
    end
end)
]=]
return function(id,count,duration,code)
    local args=string.format('local id,count,duration=%q,%d,%d\n',id,count,duration)
    return {init=args..canvas..code..loop,mods={},generate_map=false}
end

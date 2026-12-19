-- Only the selected tip gets a simulation. No save, player, entities, mod
-- control scripts or production logic: draw the diagram with prototype icons.
-- Simulation init runs as a console chunk, so it must not require modules.
local scenes = require("prototypes.paranoidal.tip-scenes")
local renderer = [=[
local sim, surface = game.simulation, game.surfaces[1]
local blue, gold, green = {0.40,0.78,1}, {1,0.74,0.32}, {0.49,0.94,0.63}
local ink, panel, edge = {0.035,0.045,0.06}, {0.10,0.13,0.17}, {0.26,0.32,0.39}
local white = {0.97,0.98,1}
local function label(key) return {"yuoki-diagram." .. key} end
local function text(x, y, value, color, size, align)
    return rendering.draw_text{surface=surface, target={x,y}, text=value, color=color or white,
        font="default-bold", scale=size or 1.15, alignment=align or "center", vertical_alignment="middle"}
end
local function box(x, y, w, h, color, outline)
    return rendering.draw_rectangle{surface=surface, left_top={x-w/2,y-h/2}, right_bottom={x+w/2,y+h/2},
        filled=not outline, width=2, color=color, draw_on_ground=true}
end
local function line(x, y, u, v, color, width)
    return rendering.draw_line{surface=surface, from={x,y}, to={u,v}, color=color, width=width or 3, draw_on_ground=true}
end
local function icon(x, y, id, scale)
    local fluid = id:sub(1,6) == "fluid/"
    local kind, name = fluid and "fluid" or "item", fluid and id:sub(7) or id
    if not prototypes[kind][name] then return text(x,y,"?",gold) end
    return rendering.draw_sprite{surface=surface, sprite=kind .. "/" .. name, target={x,y},
        x_scale=scale, y_scale=scale, render_layer="light-effect"}
end
local function dot(color)
    return rendering.draw_circle{surface=surface, target={0,0}, radius=0.15, color=color, filled=true}
end
local function arrow(x, right, y, color)
    local wing = x < right and 0.28 or -0.28
    line(x,y,right,y,color,2)
    line(right-wing,y-0.18,right,y,color,2)
    line(right-wing,y+0.18,right,y,color,2)
end

-- Width is proportional to the number of inputs. Counts sit under their
-- own icons, so a return, multiple outputs and a single stack look distinct.
local function flow(row, y, h, recycle)
    local groups, total = {}, 0
    for i, stage in ipairs(row) do
        local group = {}
        for token in stage:gmatch("%S+") do
            local name, count = token:match("^([^:]+):?(.*)$")
            group[#group+1] = {name, count}
        end
        groups[i] = group
        total = total + #group
    end
    local gap, left = 1.72, -11.45
    local extra = (23.8 - (#groups-1)*gap - total*1.95)/#groups
    local centers, links = {}, {}
    local base = y+h/2-0.21
    if recycle then y = y-0.30; h = h-0.60 end
    for i, group in ipairs(groups) do
        local w = #group*1.95 + extra
        local color = i==1 and gold or (i==#groups and green or blue)
        centers[i] = left + w/2
        box(centers[i],y,w,h,panel)
        box(left+0.055,y,0.11,h,color)
        for j, entry in ipairs(group) do
            local x = left + (j-0.5)*w/#group
            local count = entry[2]
            local numbered = count ~= ""
            local scale = math.min(1, h/1.94)
            icon(x, y-(numbered and 0.33*scale or 0), entry[1], (numbered and 0.98 or 1.23)*scale)
            if numbered then text(x,y+0.51*scale,count,color,1.04*scale) end
        end
        left = left + w
        if i < #groups then
            arrow(left+0.15,left+gap-0.15,y,blue)
            links[i] = {left+0.16, left+gap-0.17, y}
            left = left + gap
        end
    end
    if recycle then
        local x, u = centers[#groups], centers[1]
        line(x,y+h/2,x,base,green,2)
        arrow(x,u,base,green)
        line(u,base,u,y+h/2,green,2)
        links[#links+1] = {x,u,base,recycle}
    end
    return links
end

local function bars(row, y, first)
    icon(-10.2,y,row[1],1.45)
    local step = 21.3/#scene.columns
    for j,key in ipairs(scene.columns) do
        local x, value = -8.85+(j-1)*step, row[j+1]
        if first then text(x+step/2,-4.24,label(key),white,1.07) end
        local w = (step-2.85)*value/scene.limits[j]
        box(x+(step-2.85)/2,y,step-2.85,0.45,edge)
        box(x+w/2,y,w,0.45,({blue,gold,green})[j])
        text(x+step-0.25,y,tostring(value)..(scene.unit or ""),white,1.07,"right")
    end
end

-- One schematic day. Compare noon with night, not the duration of a day on any particular surface.
local function daylight()
    local late = scene.collectors
    local a, b = late and "y_alien_solar" or "solar-panel", late and "y_alien_solar2" or "y-stirling-solar-dish"
    local top, mid, zero = -2.65, 0.4, 3.45
    icon(-10.6,top,late and b or a,1.42)
    icon(-10.6,mid,late and a or b,1.42)
    text(-10.6,top+1.23,label(late and "mw3" or "kw60"),gold)
    text(-10.6,mid+1.23,label(late and "mw15" or "kw30"),blue)
    box(-1.9,0.2,12.2,9,panel)
    box(8.2,0.2,8,9,{0.055,0.08,0.15})
    text(-1.9,-3.78,label("day"),gold)
    text(8.2,-3.78,label("night"),blue)
    line(-8,zero,12.2,zero,edge)
    text(-8.6,zero,"0",white)
    local points = {{-8,late and top or zero},{-6,top},{2.2,top},{4.2,late and top or zero},{12.2,late and top or zero}}
    for i=2,#points do
        local p,q=points[i-1],points[i]
        line(p[1],p[2],q[1],q[2],gold,4)
    end
    line(-8,mid,12.2,mid,blue,4)
    local high, flat = dot(white), dot(white)
    local hint = text(0,5.75,"",white)
    local last
    return function(tick)
        local x = -8+20.2*(tick%420)/420
        local level = late and 1 or math.max(0,math.min(1,(x+8)/2,(4.2-x)/2))
        high.target = {x,zero+(top-zero)*level}
        flat.target = {x,mid}
        local phase = x < 4.2 and 1 or 2
        if phase ~= last then hint.text=label(id.."-"..phase); last=phase end
    end
end

local function build()
    sim.camera_position = {0,0}
    sim.camera_zoom = 0.83
    sim.camera_alt_info = false
    sim.hide_cursor = true
    surface.always_day = true
    box(0,0,27,13.4,ink)
    box(-12.67,-5.75,0.14,0.96,gold)
    text(-12.24,-5.75,{"tips-and-tricks-item-name."..tip},white,1.28,"left")
    line(-12.7,5.02,12.7,5.02,edge,2)
    if scene.solar then return daylight() end
    local n = #scene.rows
    local top = scene.columns and -3.48 or -4.85
    local spacing = (4.85-top)/n
    local focus, routes, carried = {}, {}, {}
    for i,row in ipairs(scene.rows) do
        local y = top + (i-0.5)*spacing
        local loop = scene.returns and scene.returns[i]
        if scene.columns then
            bars(row,y,i==1)
        else
            routes[i] = flow(row,y,math.min(2.6,spacing-0.34),loop)
            if loop then
                carried[i] = icon(0,0,loop,0.62)
                carried[i].visible=false
            end
        end
        text(-12.18,y,tostring(i),gold,1.02)
        focus[i] = box(0,y,25.58,spacing-0.10,gold,true)
        focus[i].visible = false
    end
    local marker = not scene.columns and dot(white)
    local hint = text(0,5.78,"",white,1.05)
    local last
    return function(tick)
        local duration = 240
        local index = math.floor(tick/duration)%n+1
        if index ~= last then
            if last then
                focus[last].visible=false
                if carried[last] then carried[last].visible=false end
            end
            focus[index].visible=true
            hint.text=label(id.."-"..index)
            last=index
        end
        if marker then
            local links = routes[index]
            local pos = (tick%duration)/duration*#links
            local link = links[math.floor(pos)+1]
            local x = link[1]+(link[2]-link[1])*(pos%1)
            marker.visible = not link[4]
            if link[4] then
                carried[index].visible=true
                carried[index].target={x,link[3]}
            else
                marker.target={x,link[3]}
            end
        end
    end
end

-- Defer access to simulation objects until the first update. Allocate once;
-- only move the cursor and change the selected row while the tip is open.
local tick, animate = 0, nil
local function update()
    if not animate then animate=build() end
    animate(tick)
    tick = tick+2
end
script.on_nth_tick(2,function()
    local ok, err = pcall(update)
    if not ok then
        script.on_nth_tick(2,nil)
        log("Yuoki tip "..tip..": "..tostring(err))
        pcall(text,0,5.78,label("fallback"),gold)
    end
end)
]=]

return function(tip, id)
	local scene = assert(scenes[id], id)
	local header = string.format("local tip, id, scene = %q, %q, %s\n", tip, id, serpent.line(scene, {comment = false}))
	return {init = header .. renderer, mods = {}, generate_map = false}
end

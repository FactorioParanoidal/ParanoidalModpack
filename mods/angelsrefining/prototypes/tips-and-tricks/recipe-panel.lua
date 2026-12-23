-- Appended to the workshop setup at data stage. Read the finished recipe,
-- not a picture of a particular version of the mod. Progress is the real machine's.
return [=[
local sim,surface=game.simulation,game.surfaces[1]
sim.camera_position,sim.camera_zoom,sim.camera_alt_info,sim.hide_cursor={-3,0.5},0.87,true,true
local spec=prototypes.recipe[recipe]
local blue,green,gold={0.37,0.8,1},{0.6,1,0.48},{1,0.8,0.33}
local function label(x,y,value,color)
  return rendering.draw_text{surface=surface,target={x,y},text=value,color=color,font='default-bold',
    alignment='center',vertical_alignment='middle',scale=1.05}
end
rendering.draw_rectangle{surface=surface,left_top={-12.5,-2.62},right_bottom={-4.45,3.55},
  filled=true,color={0.04,0.065,0.095},draw_on_ground=true}
local function row(entries,y,color)
  for i,v in ipairs(entries) do
    local x=-8.5+(i-(#entries+1)/2)*2.5
    rendering.draw_sprite{sprite=v.type..'/'..v.name,surface=surface,target={x,y},render_layer='light-effect'}
    local n=tostring(v.amount or (v.amount_min..'–'..v.amount_max))
    local shared=v.shared_probability
    local chance=(v.independent_probability or 1)*(shared and (shared.max-shared.min) or 1)
    if (v.extra_count_fraction or 0)>0 then
      n=n..' +1 ('..string.format('%.3g%%',v.extra_count_fraction*100)..')'
    end
    if chance<1 then n=n..' · '..string.format('%.3g%%',chance*100) end
    label(x,y+0.93,n,color)
  end
end
row(spec.ingredients,-1.92,blue)
row(spec.products,1.66,green)
label(-8.5,0.24,{'angels-lesson.cycle',spec.energy},gold)
local progress=rendering.draw_circle{surface=surface,target={-11.8,0.87},color=gold,radius=0.11,filled=true}
local hint=label(-3,6.53,{'angels-lesson.'..recipe},gold)
local tick=0
script.on_nth_tick(3,function()
  if not machine.valid then return end
  progress.target={-11.8+6.6*machine.crafting_progress,0.87}
  tick=(tick+3)%540
  if tick==270 then hint.text={'angels-lesson.'..recipe..'-answer'}
  elseif tick==0 then hint.text={'angels-lesson.'..recipe} end
end)
]=]

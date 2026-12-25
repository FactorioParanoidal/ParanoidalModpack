-- Reshape the three actual reactors after fuel remaps and Reskins' material pass.
local function each(sprite, fn)
  if sprite.layers then
    for _,part in ipairs(sprite.layers) do each(part,fn) end
  else fn(sprite) end
end
local function resize(sprite,k)
  each(sprite,function(p)
    p.scale=(p.scale or 1)*k
    local s=p.shift
    if s then p.shift={(s.x or s[1])*k,(s.y or s[2])*k} end
  end)
end

-- Keep pipe ends at their original 64 pixels/tile. Scaling the bed with the
-- vessel would move the outer pipes 0.4 tiles off axis on a 9x9 reactor.
local function elbows(r,field)
  local pipe=data.raw['heat-pipe']['bob-heat-pipe-'..r] or data.raw['heat-pipe']['heat-pipe']
  local sprites=pipe[field]
  local layers={}
  local function segment(key,x,y,trim)
    local frame=table.deepcopy(sprites[key][1])
    each(frame,function(p)
      local dx,dy=0,0
      if trim then
        -- Recess both external ends beneath the open/closed connector caps.
        local cut=8
        if x<0 then p.x=(p.x or 0)+cut end
        if y<0 then p.y=(p.y or 0)+cut end
        p.width,p.height=p.width-cut,p.height-cut
        dx=x<0 and cut/128 or -cut/128;dy=y<0 and cut/128 or -cut/128
      end
      p.shift={x+dx,y+dy}
      layers[#layers+1]=p
    end)
  end
  for _,x in ipairs({-1,1}) do for _,y in ipairs({-1,1}) do
    segment(x<0 and 't_left' or 't_right',x*r,y*r,true)
    local bend='corner_'..(x<0 and 'right' or 'left')..(y<0 and '_up' or '_down')
    segment(bend,x*r,y*(r-1))
    for i=r-1,1,-1 do segment('straight_horizontal',x*i,y*(r-1)) end
  end end
  return {layers=layers}
end
local columns={1,3,4,6,7,9,10,12}
local function patches(src)
  local out={}
  for i,column in ipairs(columns) do
    local patch=table.deepcopy(src.sheet)
    each(patch,function(p)
      p.x=(p.x or 0)+(column-1)*p.width
      p.variation_count=nil
    end)
    out[i]=patch
  end
  return out
end
local offsets={{0,-.5},{.5,0},{0,.5},{-.5,0}}
local function build(t,old,item)
  local e=table.deepcopy(old)
  e.localised_description={'pnuc-zone.description',tostring(3+2*t)}
  e.next_upgrade=nil
  e.fast_replaceable_group=nil
  e.placeable_by={item=item.name,count=1}
  e.flags[#e.flags+1]='not-rotatable'
  local r=t+1
  local half=r+.5
  local k=half/2.5
  e.collision_box={{-r-.2,-r-.2},{r+.2,r+.2}}
  e.selection_box={{-half,-half},{half,half}}
  -- With scaling enabled Factorio itself stops debiting a full reactor.
  e.scale_energy_usage=false
  e.heat_buffer.connections={}
  e.neighbour_connectable={connections={}}
  for i,column in ipairs(columns) do
    local port=old.heat_buffer.connections[column]
    local x,y=port.position[1]*r/2,port.position[2]*r/2
    local d=offsets[math.ceil(i/2)]
    e.heat_buffer.connections[i]={position={x,y},direction=port.direction}
    -- The engine counts a given neighbour only once, even with both elbows joined.
    e.neighbour_connectable.connections[i]={location={position={x+d[1],y+d[2]},direction=port.direction},
      category='nuclear-reactor',neighbour_category={'nuclear-reactor'}}
  end
  for _,field in ipairs({'connection_patches_connected','connection_patches_disconnected',
      'heat_connection_patches_connected','heat_connection_patches_disconnected'}) do
    e[field]=patches(old[field])
  end
  e.lower_layer_picture=elbows(r,'connection_sprites')
  e.heat_lower_layer_picture=elbows(r,'heat_glow_sprites')
  resize(e.picture,k)
  resize(e.working_light_picture,k)
  resize(e.heat_buffer.heat_picture,k)
  for _,side in ipairs({-1,1}) do
    table.insert(e.picture.layers,{filename='__Paranoidal-Nuclear__/graphics/gallery/gate-'..(side<0 and 'n' or 's')..'.png',
      width=144,height=96,scale=2/3,shift={0,side*(half-.55)}})
  end
  data.raw.reactor[e.name]=e
  item.localised_description=e.localised_description
end
for t,name in ipairs({'nuclear-reactor','bob-nuclear-reactor-2','bob-nuclear-reactor-3'}) do
  local old,item=data.raw.reactor[name],data.raw.item[name]
  if old and item and item.place_result==name then build(t,old,item) end
end
local helion=data.raw.item['pnuc-helion']
if helion then
  local mk3=data.raw.item['bob-nuclear-reactor-3']
  helion.subgroup=mk3.subgroup;helion.order=(mk3.order or '')..'-h[helion]'
end
require('prototypes.instrumentation')

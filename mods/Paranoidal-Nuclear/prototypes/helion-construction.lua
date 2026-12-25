-- RSC precedes Nuclear (including via Reskins). Use its real machines, power,
-- excavation products, work recipes and craft events, not a second builder.
local sites=require('__Rocket-Silo-Construction__/sites')
local drills=require('__Rocket-Silo-Construction__/prototypes/excavation-drill')
local project=sites.helion
local raw=data.raw
local function part(name,amount) return {type='item',name=name,amount=amount} end

-- The north/south doorways and all sixteen future heat ports stay clear.
-- The host is 9 x 10: its centre is on a tile centre in X and an edge in Y.
local function inlets()
  local ports,d={},defines.direction
  local function add(x,y,direction)
    ports[#ports+1]={flow_direction='input',position={x,y},direction=direction}
  end
  for _,side in ipairs({-1,1}) do
    add(2*side,-4.5,d.north);add(2*side,4.5,d.south)
    add(-4,side*.5,d.west);add(4,side*.5,d.east)
  end
  return ports
end

return function(host,tech)
  -- Retain the recipe, filter, stack and unlock IDs of the old direct build.
  local icons=table.deepcopy(host.icons)
  icons[#icons+1]={icon='__Rocket-Silo-Construction__/graphics/icon/rocket_silo_construction.png',
    icon_size=64,scale=.24,shift={-8,-8}}
  local kit={type='item',name=project.kit,place_result=project.machines[1],icons=icons,stack_size=5,
    subgroup=raw.item['bob-nuclear-reactor-3'].subgroup,order='z[helion]',
    localised_name={'pnuc-helion.kit'},localised_description={'pnuc-helion.build'}}
  local recipe={type='recipe',name=project.recipe,enabled=false,energy_required=60,allow_productivity=false,
    ingredients={drills(),part('bob-advanced-processing-unit',40)},results={part(kit.name,1)},main_product=kit.name,
    localised_name=kit.localised_name,localised_description=kit.localised_description}
  local out={host,kit,recipe}
  -- One complete assembly, not a hundred reactor pairs. Keep the time budget
  -- of a full material stage even when the startup work setting changes.
  local assemblies={
    [5]={part('angels-burner-reactor',1),part('bob-heat-pipe-4',32)},
    [6]={part('bob-nuclear-reactor-3',1),part('bob-advanced-processing-unit',120)},
  }
  for stage=1,6 do
    local m=table.deepcopy(raw['assembling-machine'][sites.main.machines[stage]])
    m.name=project.machines[stage];m.fixed_recipe=project.recipes[stage]
    m.minable.result=kit.name;m.placeable_by=table.deepcopy(host.placeable_by)
    m.icon=nil;m.icons=table.deepcopy(icons);m.flags[#m.flags+1]='not-rotatable'
    m.collision_box=table.deepcopy(host.collision_box);m.selection_box=table.deepcopy(host.selection_box)
    m.collision_mask=table.deepcopy(host.collision_mask);m.surface_conditions=table.deepcopy(host.surface_conditions)
    m.circuit_wire_max_distance=host.circuit_wire_max_distance
    m.circuit_connector={}
    for i=1,4 do m.circuit_connector[i]=table.deepcopy(host.circuit_connector) end
    m.localised_name={'RSC.variant-stage',host.localised_name,tostring(stage)}
    m.localised_description={'pnuc-helion.site',{'pnuc-helion.work'..stage}}
    if stage==2 then m.fluid_boxes[1].pipe_connections=inlets() end
    if assemblies[stage] then
      local work=table.deepcopy(raw.recipe[sites.main.recipes[stage]])
      work.name=m.fixed_recipe;work.ingredients=assemblies[stage]
      work.overload_multiplier=1;work.requester_paste_multiplier=1
      work.energy_required=work.energy_required*settings.startup['rsc-st-work-for-insert-material'].value
      work.localised_name={'pnuc-helion.stage'..stage}
      m.localised_name=work.localised_name
      m.graphics_set.animation.layers[1].tint={.65,.86,1}
      out[#out+1]=work
    end
    out[#out+1]=m
  end
  data:extend(out)
  tech.effects=tech.effects or {};tech.effects[#tech.effects+1]={type='unlock-recipe',recipe=recipe.name}
end

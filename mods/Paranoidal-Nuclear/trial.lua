-- Only loaded by the three supplied scenarios, never by freeplay.
local model=require('__Paranoidal-Nuclear__.controls.zone-model')
local fuels={{'uranium-fuel-cell'},{'angels-thorium-fuel-cell','bob-thorium-fuel-cell'},
             {'angels-deuterium-fuel-cell','bob-deuterium-fuel-cell'}}
return function(tier)
  local site='pnuc-mk'..tier..'-test-site'
  local radius=tier+1
  local function spawn() return {0.5,radius+4} end
  script.on_init(function()
    local f=game.forces.player
    local s=game.create_surface(site,{width=64,height=64,autoplace_settings={entity={treat_missing_as_default=false,settings={}},decorative={treat_missing_as_default=false,settings={}}}})
    s.request_to_generate_chunks({0,0},1);s.force_generate_chunk_requests();s.freeze_daytime=true;s.daytime=.04
    local tiles={}
    for y=-17,12 do for x=-14,18 do
      local edge=x==-14 or x==18 or y==-17 or y==12
      tiles[#tiles+1]={name=edge and 'refined-hazard-concrete-left' or 'refined-concrete',position={x,y}}
    end end
    s.set_tiles(tiles,true)
    local function build(name,x,y,raise)
      return assert(s.create_entity{name=name,position={x,y},direction=defines.direction.north,force=f,raise_built=raise or false},name)
    end
    local function reactor(x)
      local core=build(model.names[tier],x,.5,true)
      for _,name in ipairs(fuels[tier]) do
        if prototypes.item[name] and core.get_fuel_inventory().insert{name=name,count=3}>0 then return end
      end
      error('No compatible fuel for '..core.name)
    end
    reactor(.5)
    if tier==3 then reactor(2*radius+1.5);build('pnuc-art-tower',-9.5,-10.5).destructible=false end
    local x,y=.5-radius,-.5-radius
    build('heat-pipe',x,y)
    build(tier==3 and 'pnuc-art-exchanger' or 'heat-exchanger',x,y-1.5)
    build('steam-turbine',x,y-5)
    local water=build('infinity-pipe',x-2,y-1);water.set_infinity_pipe_filter{name='water',percentage=1};water.minable_flag=false
    build('small-electric-pole',x+2,y-6)
    local load=build('electric-energy-interface',x+3,y-6);load.power_production=0;load.energy=0;load.power_usage=100000;load.minable_flag=false
    f.set_spawn_position(spawn(),s)
  end)
  script.on_event(defines.events.on_player_created,function(e)
    local p=game.get_player(e.player_index);local s=game.surfaces[site]
    if p.teleport(spawn(),s) then p.print({'pnuc-trial.instructions'}) end
  end)
end

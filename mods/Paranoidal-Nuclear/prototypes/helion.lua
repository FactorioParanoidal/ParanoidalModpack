-- Helion uses Angel's casing and ports, not its fission behaviour. Never edit the donor.
local raw=data.raw
local source=raw.reactor['angels-burner-reactor']
local tech=raw.technology['angels-fusion-power-1']
local mk3=raw.reactor['bob-nuclear-reactor-3']
if not (source and tech and mk3 and raw.item['angels-burner-reactor'] and raw.item['bob-nuclear-reactor-3']
  and raw.item['angels-deuterium-fuel-cell'] and raw.item['bob-heat-pipe-4']
  and raw.item['bob-advanced-processing-unit'] and raw['fuel-category']['bob-deuterium']) then return end
local name='pnuc-helion'
local art='__angelspetrochemgraphics__/graphics/'
local icon={{icon=art..'icons/fast-reactor-icon.png',icon_size=64,tint={.53,.81,1}},
  {icon=art..'icons/deuterium-fuel-cell.png',icon_size=64,scale=.24,shift={8,8}}}
local e=table.deepcopy(source)
e.name=name;e.icon=nil;e.icons=table.deepcopy(icon);e.minable.result=name;e.placeable_by={item=name,count=1}
e.localised_name={'entity-name.'..name};e.localised_description={'entity-description.'..name}
e.flags[#e.flags+1]='not-rotatable'
e.fast_replaceable_group=nil;e.next_upgrade=nil;e.meltdown_action=nil
e.consumption='240MW';e.scale_energy_usage=false;e.neighbour_bonus=0;e.neighbour_connectable=nil
e.energy_source.fuel_categories={'bob-deuterium'};e.energy_source.effectivity=1
e.heat_buffer.max_temperature=1500;e.heat_buffer.max_transfer='80GW';e.heat_buffer.specific_heat='18MJ'
-- The exterior indicator follows plasma state.
e.working_sound=nil;e.working_light_picture=nil;e.use_fuel_glow_color=false
e.picture.layers[1].tint={.65,.86,1}
for _,side in ipairs({-1,1}) do
  e.picture.layers[#e.picture.layers+1]={filename='__Paranoidal-Nuclear__/graphics/gallery/gate-'..(side<0 and 'n' or 's')..'.png',
    width=144,height=96,scale=2/3,shift={0,side*4.44},tint={.7,1,1}}
end
local item={type='item',name=name,place_result=name,icons=icon,stack_size=5,
  subgroup=raw.item['bob-nuclear-reactor-3'].subgroup,order='z[helion]',localised_name=e.localised_name,localised_description=e.localised_description}
local recipe={type='recipe',name=name,enabled=false,energy_required=60,allow_productivity=false,
  ingredients={{type='item',name='angels-burner-reactor',amount=1},{type='item',name='bob-nuclear-reactor-3',amount=1},
    {type='item',name='bob-heat-pipe-4',amount=32},{type='item',name='bob-advanced-processing-unit',amount=160}},
  results={{type='item',name=name,amount=1}},main_product=name,localised_name=e.localised_name}
data:extend{e,item,recipe}
tech.effects=tech.effects or {};tech.effects[#tech.effects+1]={type='unlock-recipe',recipe=name}
local magnet=table.deepcopy(raw['simple-entity-with-owner']['pnuc-gallery-shaft'])
magnet.name='pnuc-gallery-magnet';magnet.max_health=10000
-- A real repair target, not a console hotspot. Constructor clouds filter by
-- player-creation and a nonempty mask. Neither players nor water block it.
magnet.hidden=false;magnet.selectable_in_game=true
magnet.flags[#magnet.flags+1]='player-creation'
magnet.collision_mask={layers={object=true}}
magnet.collision_box={{-.78,-.60},{.78,.60}}
magnet.selection_box={{-1.11,-.87},{1.11,.87}}
magnet.repair_speed_modifier=8
-- Impacts are settled by the host. Stray engine damage must not remove a
-- service target at zero logical health. Native repair still consumes a pack.
magnet.resistances={}
for kind in pairs(raw['damage-type']) do magnet.resistances[#magnet.resistances+1]={type=kind,percent=100} end
local shake={type='explosion',name='pnuc-helion-tremor',hidden=true,flags={'not-on-map'},
  animations=util.empty_sprite(),created_effect={type='direct',action_delivery={type='instant',target_effects={
    type='camera-effect',duration=30,ease_in_duration=3,ease_out_duration=5,strength=5.5,
    full_strength_max_distance=24,max_distance=32}}}}
-- Only a reduced visual, never the rocket's terrain, fire or damage actions.
local burst=table.deepcopy(raw.explosion['nuke-explosion'])
burst.name='pnuc-helion-burst';burst.created_effect=nil;burst.explosion_effect=nil
burst.scale=.48;burst.light={intensity=1,size=29,color={1,.72,.44}}
-- Keep the pool's impassable footprint, but not its surf or splash triggers.
local bed=table.deepcopy(raw.tile['pnuc-gallery-well'])
bed.name='pnuc-helion-bed';bed.ambient_sounds=nil;bed.walking_sound=nil;bed.trigger_effect=nil
bed.effect=nil;bed.effect_color=nil;bed.effect_color_secondary=nil
-- Leveler nanobots scan water_tile even when there is no fluid.
bed.collision_mask.layers.water_tile=nil;bed.collision_mask.layers.ground_tile=true
bed.default_cover_tile=nil;bed.transition_merges_with_tile=nil;bed.allowed_neighbors=nil
data:extend{magnet,shake,burst,bed}
for level=1,10 do
  local a=.07+.021*level
  data:extend{{type='sprite',name='pnuc-evacuate-'..level,filename='__core__/graphics/white-square.png',
    width=10,height=10,flags={'gui-icon'},tint={a,.018*a,.012*a,a}}}
end
local mix={ignite='breakdown',release='rundown',quench='extinction',siren='evacuation'}
for _,cue in ipairs({'lock','field','ignite','burn','lock-in','surge','release','arc','quench','alarm','siren'}) do
  data:extend{{type='sound',name=name..'-'..cue,category='environment',
    filename='__Paranoidal-Nuclear__/sound/helion/'..(mix[cue] or cue)..'.wav'}}
end

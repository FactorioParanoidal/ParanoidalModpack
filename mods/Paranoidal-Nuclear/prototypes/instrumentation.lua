-- The reactor is the only selectable endpoint. A script-owned green transmitter
-- publishes a separate namespace; it is not an item or a blueprint component.
local raw=data.raw
local base=raw.reactor['nuclear-reactor']
for _,name in ipairs({'nuclear-reactor','bob-nuclear-reactor-2','bob-nuclear-reactor-3','pnuc-helion'}) do
  local e=raw.reactor[name]
  if e then
    e.circuit_connector=e.circuit_connector or table.deepcopy(base.circuit_connector)
    e.circuit_wire_max_distance=math.max(e.circuit_wire_max_distance or 0,12)
    e.default_temperature_signal=e.default_temperature_signal or {type='virtual',name='signal-T'}
  end
end
local sender=table.deepcopy(raw['constant-combinator']['constant-combinator'])
sender.name='pnuc-meter';sender.hidden=true;sender.hidden_in_factoriopedia=true
sender.flags={'placeable-off-grid','not-on-map','not-blueprintable','not-deconstructable','not-rotatable','not-flammable','not-upgradable','not-in-kill-statistics'}
sender.minable=nil;sender.next_upgrade=nil;sender.fast_replaceable_group=nil;sender.placeable_by=nil
sender.collision_box={{-.01,-.01},{.01,.01}};sender.collision_mask={layers={}}
sender.selectable_in_game=false;sender.selection_box={{0,0},{0,0}};sender.draw_circuit_wires=false
sender.sprites={north=util.empty_sprite(),east=util.empty_sprite(),south=util.empty_sprite(),west=util.empty_sprite()}
sender.activity_led_sprites=nil;sender.activity_led_light=nil;sender.corpse=nil;sender.dying_explosion=nil
sender.working_sound=nil;sender.water_reflection=nil;sender.circuit_wire_max_distance=12
local out={sender,{type='item-subgroup',name='pnuc-instruments',group='signals',order='z[pnuc]'}}
local function glyph(letter,size,shift)
  local v=raw['virtual-signal']['signal-'..letter]
  return {icon=v.icon,icon_size=v.icon_size or 64,scale=size/(v.icon_size or 64),shift=shift}
end
local function signal(key,icon,n)
  local icons={glyph(icon,30,{0,0}),{icon='__Paranoidal-Nuclear__/graphics/i-console.png',icon_size=64,scale=.215,shift={-9,9}}}
  if n then
    icons={glyph(tostring(math.floor(n/10)),18,{-7,-2}),glyph(tostring(n%10),18,{7,-2}),icons[2]}
  end
  out[#out+1]={type='virtual-signal',name='pnuc-'..key,icons=icons,subgroup='pnuc-instruments',
    order=string.format('%02d',#out),localised_name=n and {'pnuc-wire.magnet',string.format('%02d',n)} or {'pnuc-wire.'..key}}
end
for _,pair in ipairs({{'state','S'},{'temperature','T'},{'heat','P'},{'fuel','F'},{'cell','J'},
    {'rate','C'},{'warning','W'},{'fault','E'},{'margin','U'},{'timer','X'},{'broken','B'}}) do
  signal(pair[1],pair[2])
end
for i=1,16 do signal('magnet-'..i,'M',i) end
local category='pnuc-automation'
out[#out+1]={type='tips-and-tricks-item-category',name=category,order='z[pnuc]'}
for i,key in ipairs({'automation','commands','meters','core','plasma','service','emergency','examples'}) do
  if raw.reactor['pnuc-helion'] or (key~='plasma' and key~='service' and key~='emergency') then
    out[#out+1]={type='tips-and-tricks-item',name='pnuc-'..key,category=category,order=tostring(i),
      is_title=i==1,indent=i==1 and 0 or 1,starting_status='unlocked',icon='__Paranoidal-Nuclear__/graphics/i-console.png',icon_size=64}
  end
end
data:extend(out)

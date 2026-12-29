local root='__Paranoidal-Nuclear__/graphics/gallery/'
local pit=table.deepcopy(data.raw.tile.deepwater)
pit.name='pnuc-gallery-well';pit.fluid=nil;pit.autoplace=nil
pit.effect_color={.045,.28,.49};pit.effect_color_secondary={12,30,64}
local out={pit,{type='sound',name='pnuc-cherenkov',filename='__Paranoidal-Nuclear__/sound/Cherenkov.ogg',
  category='environment',audible_distance_modifier=1.8},
  {type='sound',name='pnuc-fission-stop',filename='__Paranoidal-Nuclear__/sound/induction/fission-stop.wav',
    category='environment',audible_distance_modifier=1.8}}
-- A white falloff kernel, not an animation. Its moving colour, position,
-- orientation and spread are calculated in the occupied hall.
out[#out+1]={type='sprite',name='pnuc-helion-bloom',filename='__core__/graphics/light-medium.png',
  width=300,height=300,blend_mode='additive',draw_as_glow=true}
local function sprite(key,file,w,h,tint)
  out[#out+1]={type='sprite',name='pnuc-gallery-'..key,filename=root..file..'.png',width=w,height=h,
    flags={'gui-icon'},tint=tint,scale=.5}
end
for _,role in ipairs({'fuel','rod','cool','reflect','empty'}) do
  local file=role=='reflect' and 'cool' or role
  local tint=role=='reflect' and {1,.64,.15,1} or nil
  sprite('socket-'..role,'socket-'..file,96,96,tint)
end
-- PRS gantry-kit, 128 px/tile. Layer offsets are measured in source pixels
-- from the same mechanical datum, not from each trimmed PNG's centre.
local function gantry(key,base,shadow,glow)
  local function layer(s,suffix)
    return {filename='__Paranoidal-Nuclear__/graphics/gantry/'..key..suffix..'.png',
      width=s[1],height=s[2],scale=.25,shift={s[3]/128,s[4]/128}}
  end
  local shade=layer(shadow,'-shadow');shade.draw_as_shadow=true
  local layers={shade,layer(base,'')}
  if glow then
    local lamps=layer(glow,'-glow');lamps.draw_as_glow=true;lamps.blend_mode='additive'
    layers[3]=lamps
  end
  out[#out+1]={type='sprite',name='pnuc-gallery-'..key,layers=layers}
end
for t=1,3 do
  local extra=512*(t-1)
  gantry('bridge-mk'..t,{2990+extra,189,0,-18.5},{3004+extra,176,8,-6})
  -- Centre both rails near the pool rather than anchoring a tall sprite at its end.
  gantry('guide-mk'..t,{94,2131+extra,0,-9},{101,2117+extra,3.5,-2})
end
gantry('hoist',{272,207,0,-40.5},{288,169,10,-20.5},{172,15,0,24.5})
gantry('leaders',{56,130,0,-5},{58,126,4,-2})
gantry('grip',{102,98,0,-12},{113,86,9.5,-2},{22,14,0,-50})
for _,role in ipairs({'fuel','rod','cool','reflect'}) do
  gantry('rod-'..role,{86,279,0,111.5},{216,161,80,186.5})
  -- Racked rods are centred, without the long shadow of a suspended load.
  out[#out+1]={type='sprite',name='pnuc-gallery-stock-'..role,
    filename='__Paranoidal-Nuclear__/graphics/gantry/rod-'..role..'.png',width=86,height=279,scale=.25}
end
sprite('volume','volume',320,288)
sprite('wet-light','wet-light',144,144)
for _,side in ipairs({'n','s'}) do sprite('gate-'..side,'gate-'..side,144,96) end
-- Only hit targets. No inventories, copper poles, logistics networks or collision.
for _,id in ipairs({'shaft','rack'}) do
  local name='pnuc-gallery-'..id
  out[#out+1]={type='simple-entity-with-owner',name=name,hidden=true,hidden_in_factoriopedia=true,
    flags={'placeable-off-grid','not-on-map','not-blueprintable','not-deconstructable','not-rotatable','not-flammable'},
    icon='__Paranoidal-Nuclear__/graphics/i-console.png',icon_size=64,max_health=1,
    collision_mask={layers={}},collision_box={{-.1,-.1},{.1,.1}},selection_box={{-.88,-.82},{.88,.82}},
    picture={filename='__core__/graphics/empty.png',width=1,height=1}}
end
data:extend(out)

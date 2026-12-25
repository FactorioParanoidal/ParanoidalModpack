-- Local visual port only. Graphics attribution and exact source paths: ../DONOR-ART.md (project).
local util=require("util")
local root="__Paranoidal-Nuclear__/graphics/donor/"
local rrr,cyr=root.."rrr/",root.."cyr/"
local out={}

local function display(name, picture)
  out[#out+1]={type="simple-entity",name="pnuc-art-"..name,picture=picture,hidden=true,hidden_in_factoriopedia=true,
    localised_name={"pnuc-art."..name},flags={"placeable-off-grid","not-on-map","not-blueprintable","not-deconstructable"},
    selectable_in_game=false,collision_mask={layers={}}}
end
-- Original cooling tower animation has one frame. Its red rim dots are baked into the casing.
local function tower(shadow)
  return {filename=rrr.."entity/cooling-tower-hr"..(shadow and "-shadow" or "")..".png",
    width=308,height=310,scale=.505,shift={.695,-.66},draw_as_shadow=shadow}
end
local tower_picture={layers={tower(false),tower(true)}}
display("tower",tower_picture)

-- Control Your Rods: replace only layer 1, retain the 2.1 native shadow/fire/pipe covers.
local exchanger=table.deepcopy(data.raw.boiler["heat-exchanger"])
exchanger.name="pnuc-art-exchanger";exchanger.localised_name={"pnuc-art.exchanger"}
exchanger.hidden=true;exchanger.hidden_in_factoriopedia=true
exchanger.fast_replaceable_group=nil;exchanger.next_upgrade=nil
for _,d in ipairs({{"north","N",269,221,-1.25,5.25},{"east","E",211,301,-1.75,1.25},
                   {"south","S",260,201,4,10.75},{"west","W",196,273,1.5,7.75}}) do
  exchanger.pictures[d[1]].structure.layers[1]={filename=cyr.."other/hr-heatex-"..d[2].."-idle.png",
    width=d[3],height=d[4],shift=util.by_pixel(d[5],d[6]),scale=.5}
end
out[#out+1]=exchanger

data:extend(out)

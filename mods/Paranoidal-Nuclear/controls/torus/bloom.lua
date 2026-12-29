-- Soft light in daylight. A fixed number of additive kernels, allocated only
-- for the first alternative plasma in a hall, retired by the normal draw ledger.
local G=require('__Paranoidal-Nuclear__.controls.helion-geometry')
local B={}
local function bank(r)
  local o=r.optics
  if o.bloom then return o.bloom end
  local sprites={}
  for i=1,64 do
    local obj=rendering.draw_sprite{sprite='pnuc-helion-bloom',surface=r.surface,target=r.origin,
      render_layer='light-effect',render_mode='game',light_mode='glow',visible=false}
    sprites[i]=obj;r.draws[#r.draws+1]=obj
  end
  o.bloom=sprites
  return sprites
end
local function lamp(obj,origin,x,y,a,rx,ry,hue,luminosity)
  if luminosity<.003 or rx<.01 or ry<.01 then obj.visible=false;return end
  obj.target={origin[1]+x,origin[2]+y}
  obj.x_scale=rx*(64/300);obj.y_scale=ry*(64/300)
  -- Ellipses repeat every half turn. A full-turn modulo can round to
  -- exactly 1 at the south pole (atan2 of a tiny negative x).
  obj.orientation=(a/G.tau)%.5;obj.color=G.color(hue,luminosity)
  if not obj.visible then obj.visible=true end
end
-- Follow the silhouette of the first aura, not a second, undeformed orbit.
-- During ignition the lamps share a short arc: compensate for overlap.
function B.field(r,path,frame,brightness)
  local o=r.optics
  if o.litSprites then return end
  local sprites=bank(r);o.litSprites=32
  local exposure=brightness*math.max(.04,frame.span/G.tau)
  for i=1,32 do
    local h=path[(i-1)*frame.N/32]
    local a=math.atan2(-h.nx,h.ny)
    local glint=G.unit(math.cos(3*a-frame.flow))^5
    local level=(.039+.046*frame.lock+.038*glint)*exposure
    lamp(sprites[i],r.origin,h.x,h.y,a,3.37,math.min(4.3,3.1*h.w),frame.volume,level)
  end
end
function B.flare(r,dot,edge,core,power)
  local o=r.optics;local k=o.litSprites
  if k>=64 then return end
  local size=dot.r
  lamp(o.bloom[k+1],r.origin,dot.x,dot.y,0,size*2.54,size*2.28,edge,power*.36)
  lamp(o.bloom[k+2],r.origin,dot.x,dot.y,dot.angle or 0,size*3.27,size*.29,core,power*.48)
  o.litSprites=k+2
end
function B.finish(r)
  local o=r.optics
  local n=o.litSprites or 0
  for i=n+1,o.previous or 0 do o.bloom[i].visible=false end
  o.previous=n>0 and n or nil;o.litSprites=nil
end
return B

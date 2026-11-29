local atlas = require "scripts.quantum.atlas"
local path = "__paranoidal-deep-storage__/graphics/gui/"
-- Keep the original IDs for already-open saved GUI widgets, until their lazy rebuild.
local old = {}
for i=0,6160 do
	local original=i<=720
	local index=original and i or i-721
	old[#old+1]={type="sprite",name="pds-quantum-tile-"..i,flags={"gui-icon"},
		filename=path..(original and "pds-quantum-tiles.png" or "pds-quantum-spectrum.png"),
		x=index%32*8,y=math.floor(index/32)*8,width=8,height=8}
end
data:extend(old)
-- All hues share 511 grayscale microtiles. Tint is a prototype property, not a GUI write.
local function sprite(id,index,tint)
	return {type="sprite",name=atlas.sprite(id),flags={"gui-icon"},filename=path.."pds-quantum-hd.png",
		x=index%32*12,y=math.floor(index/32)*6,width=12,height=6,tint=tint}
end
data:extend{sprite(0,0,{1,1,1})}
-- Only these masks are produced by field.power, exhaustively checked over all
-- (teeth, lit) pairs. Keep the same IDs, and keep full coverage for other inks.
local rail_masks = {[0]={[16]=true,[17]=true,[64]=true,[68]=true},[1]={[48]=true,[128]=true,[224]=true}}
for ink,hex in ipairs(atlas.ink) do
	local tint={tonumber(hex:sub(1,2),16)/255,tonumber(hex:sub(3,4),16)/255,tonumber(hex:sub(5,6),16)/255}
	local sprites={}
	for exposure=0,1 do
		for mask=1,255 do
			if ink~=atlas.power or rail_masks[exposure][mask] then
				sprites[#sprites+1]=sprite(atlas.tile(ink,mask,exposure==1),exposure*255+mask,tint)
			end
		end
	end
	data:extend(sprites)
end

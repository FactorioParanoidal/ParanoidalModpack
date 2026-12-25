local atlas = require "scripts.quantum.atlas"
local path = "__paranoidal-deep-storage__/graphics/gui/"
local tiles_file = path .. "pds-quantum-tiles.png"
local spectrum_file = path .. "pds-quantum-spectrum.png"
local hd_file = path .. "pds-quantum-hd.png"
local floor = math.floor

-- Keep the original IDs for already-open saved GUI widgets, until their lazy rebuild.
local function legacy(sprites, first, last, filename)
	for id = first, last do
		local i = id - first
		sprites[id+1] = {type="sprite",name="pds-quantum-tile-"..id,flags={"gui-icon"},filename=filename,
			x=i%32*8,y=floor(i/32)*8,width=8,height=8}
	end
end
do
	local old = {}
	legacy(old,0,720,tiles_file)
	legacy(old,721,6160,spectrum_file)
	data:extend(old)
end

-- Precompute the same sheet positions once, not once per pigment. Keep explicit
-- width/height, separate flag tables and the original per-ink tint in data.raw.
local x,y = {},{}
for i=0,510 do x[i],y[i]=i%32*12,floor(i/32)*6 end
local function sprite(id,i,tint)
	return {type="sprite",name=atlas.sprite(id),flags={"gui-icon"},filename=hd_file,
		x=x[i],y=y[i],width=12,height=6,tint=tint}
end
data:extend{sprite(0,0,{1,1,1})}
-- Only these power masks occur, in the original registration order. The second
-- exposure occupies frames 256..510. Other inks retain the complete atlas.
local rail = {16,17,64,68,255+48,255+128,255+224}
for ink,hex in ipairs(atlas.ink) do
	local tint={tonumber(hex:sub(1,2),16)/255,tonumber(hex:sub(3,4),16)/255,tonumber(hex:sub(5,6),16)/255}
	local offset=atlas.tile(ink,1,false)-1
	local sprites={}
	if ink==atlas.power then
		for j,i in ipairs(rail) do sprites[j]=sprite(offset+i,i,tint) end
	else
		for i=1,510 do sprites[i]=sprite(offset+i,i,tint) end
	end
	data:extend(sprites)
end

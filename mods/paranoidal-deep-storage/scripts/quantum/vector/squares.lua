-- Each new pane magnifies just the previous remainder. The square in it
-- occupies r² / remainder of its area; its side is engraved in decimal.
local mesh=require 'scripts.quantum.vector.mesh'
local floor,sqrt=math.floor,math.sqrt
local cells={
	{-300,-150,300},{9,-150,159},{177,-150,123},{9,18,132},{150,18,81},
	{240,-18,60},{240,51,60},{150,108,42},{201,108,39},{249,120,30},
}
local digits={'abcedf','bc','abged','abgcd','fgbc','afgcd','afgecd','abc','abcdefg','abcdfg'}
local strokes={a={0,0,1,0},b={1,0,1,1},c={1,1,1,2},d={0,2,1,2},e={0,1,0,2},f={0,0,0,1},g={0,1,1,1}}
local palette={0x35ccbf,0x459be6,0x8c86eb,0xd66ab2,0xff8163,0xffc15c,0xa5df61,0x57cc93}
local function engrave(p,r,cx,cy,size)
	local text=string.format('%.0f',r)
	local s=math.min(size*.26,size*.55/#text)
	local left=cx-(#text-1)*s*.72-.5*s
	p.z=4
	p:rect(0x0d1523,left-.24*s,cy-1.28*s,1.44*s*#text+.04*s,2.56*s)
	p.z=5
	for i=1,#text do
		for k in digits[text:byte(i)-47]:gmatch('.') do
			local m=strokes[k]
			p:line(0xfff9df,left+m[1]*s,cy+(m[2]-1)*s,left+m[3]*s,cy+(m[4]-1)*s,.17*s)
		end
		left=left+1.44*s
	end
end
local function cascade(p,q)
	local n=q.n
	for i,box in ipairs(cells) do
		local r=floor(sqrt(n))
		-- A rounded square root just below a perfect square can round up.
		if r*r>n then r=r-1 end
		if (r+1)*(r+1)<=n then r=r+1 end
		local x,y,size=box[1],box[2],box[3]
		if i==1 and n==r*r then x=-size*.5 end
		local ink=palette[#string.format('%.0f',r)]
		local side=n>0 and size*r/sqrt(n) or 0
		p.z=0
		p:rect(0x233145,x,y,size,size)
		if side>0 then
			local top=y+size-side
			p.z=1
			p:rect(mesh.mix(0x0c1421,ink,.5),x,top,side,side)
			p.z=2
			p:tri(ink,x,top,x+side,top,x,y+size)
			p.z=3
			local step=side/10
			for j=1,9 do
				p:rect(0x192534,x+j*step,top,1,side)
				p:rect(0x192534,x,top+j*step,side,1)
			end
		end
		engrave(p,r,x+.5*size,y+.5*size,size)
		n=n-r*r
		if n==0 then break end
	end
end
return {id='squares',bg=0x060c16,paint=cascade}

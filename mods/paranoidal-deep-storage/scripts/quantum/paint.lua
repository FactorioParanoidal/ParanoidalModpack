-- Resolution-independent drawing in a 64x40 design space; rasterized at 128x80.
local atlas = require "scripts.quantum.atlas"
local floor, abs, min, max = math.floor, math.abs, math.min, math.max
local sin, cos, pi, bor, band = math.sin, math.cos, math.pi, bit32.bor, bit32.band
local Paint = {}; Paint.__index = Paint
local xkey, xbit, ykey = {}, {}, {}
for x=0,127 do xkey[x],xbit[x] = floor(x/4),2^(x%4) end
for y=0,79 do ykey[y] = floor(y/2)*32+1 end
function Paint.new(height)
	return setmetatable({patterns={}, height=min(80, floor((height or 40)*2))},Paint)
end
local function put(p,x,y,tone)
	local key = ykey[y] + xkey[x]
	local value = xbit[x] * (y%2==0 and 1 or 16)
	if tone==2 then value=value+256 end
	p.patterns[key] = bor(p.patterns[key] or 0,value)
end
function Paint:pixel(x,y,tone)
	x,y=floor(x*2+.5),floor(y*2+.5)
	if x>=0 and x<128 and y>=0 and y<self.height then put(self,x,y,tone) end
end
-- Liang-Barsky clips even very long crossing segments; no arbitrary length rejection.
local function edge(p,q,enter,leave)
	if p==0 then
		if q>=0 then return enter,leave end
		return nil
	end
	local r=q/p
	if p<0 then
		if r<=leave then return max(enter,r),leave end
	elseif r>=enter then return enter,min(leave,r) end
end
local function clip(x,y,dx,dy,height)
	local enter,leave=edge(-dx,x,0,1)
	if enter then enter,leave=edge(dx,127-x,enter,leave) end
	if enter then enter,leave=edge(-dy,y,enter,leave) end
	if enter then enter,leave=edge(dy,height-1-y,enter,leave) end
	if enter then return x+enter*dx,y+enter*dy,x+leave*dx,y+leave*dy end
end
function Paint:line(x0,y0,x1,y1,tone,dotted)
	x0,y0,x1,y1=x0*2,y0*2,x1*2,y1*2
	if x0<0 or y0<0 or x1<0 or y1<0 or x0>127 or x1>127 or y0>self.height-1 or y1>self.height-1 then
		if (x0<0 and x1<0) or (y0<0 and y1<0) or (x0>127 and x1>127)
			or (y0>self.height-1 and y1>self.height-1) then return end
		x0,y0,x1,y1=clip(x0,y0,x1-x0,y1-y0,self.height)
		if not x0 then return end
	end
	x0,y0,x1,y1=floor(x0+.5),floor(y0+.5),floor(x1+.5),floor(y1+.5)
	local dx,dy=abs(x1-x0),abs(y1-y0)
	local sx,sy=x0<x1 and 1 or -1,y0<y1 and 1 or -1
	local err=dx-dy
	for step=0,max(dx,dy) do
		if not dotted or step%6<2 then put(self,x0,y0,tone) end
		if x0==x1 and y0==y1 then break end
		local e=2*err
		if e>-dy then err,x0=err-dy,x0+sx end
		if e<dx then err,y0=err+dx,y0+sy end
	end
end
function Paint:arc(x,y,rx,ry,start,sweep,tone,dotted)
	local steps=max(8,min(256,floor(max(rx,ry)*abs(sweep)*1.4+.5)))
	local px,py=x+cos(start)*rx,y+sin(start)*ry
	for i=1,steps do
		local a=start+sweep*i/steps
		local nx,ny=x+cos(a)*rx,y+sin(a)*ry
		if not dotted or i%3~=0 then self:line(px,py,nx,ny,tone) end
		px,py=nx,ny
	end
end
function Paint:ring(x,y,rx,ry,tone,dotted) self:arc(x,y,rx,ry,0,2*pi,tone,dotted) end
function Paint:diamond(x,y,rx,ry,tone)
	self:line(x-rx,y,x,y-ry,tone);self:line(x,y-ry,x+rx,y,tone)
	self:line(x+rx,y,x,y+ry,tone);self:line(x,y+ry,x-rx,y,tone)
end
function Paint:star(x,y,r)
	self:line(x-r,y,x+r,y,1);self:line(x,y-r,x,y+r,1);self:pixel(x,y,2)
end
-- A scanline contributes one four-bit row per tile. Merge a whole run at once,
-- retaining the other row and the shared bright bit of previously painted pixels.
local function span(p,y,left,right,tone)
	if left>right then return end
	if left==right then put(p,left,y,tone);return end
	local first,last=xkey[left],xkey[right]
	local shift=y%2==0 and 1 or 16
	local bright=tone==2 and 256 or 0
	local row,patterns=ykey[y],p.patterns
	for col=first,last do
		local lo=col==first and xbit[left] or 1
		local hi=col==last and xbit[right]*2 or 16
		local key=row+col
		patterns[key]=bor(patterns[key] or 0,(hi-lo)*shift+bright)
	end
end
function Paint:polygon(points,tone,fill)
	if fill then
		local low,high=80,0
		for _,p in ipairs(points) do low,high=min(low,p[2]*2),max(high,p[2]*2) end
		local hits = self.scanline or {}
		self.scanline = hits
		for y=max(0,math.ceil(low)),min(self.height-1,floor(high)) do
			for i,a in ipairs(points) do
				local b=points[i%#points+1]
				local ay,by=a[2]*2,b[2]*2
				if (ay<=y and by>y) or (by<=y and ay>y) then hits[#hits+1]=(a[1]+(y-ay)/(by-ay)*(b[1]-a[1]))*2 end
			end
			if #hits == 2 then
				if hits[1] > hits[2] then hits[1],hits[2] = hits[2],hits[1] end
			elseif #hits > 2 then table.sort(hits) end
			for i=1,#hits-1,2 do
				span(self,y,max(0,math.ceil(hits[i])),min(127,floor(hits[i+1])),tone)
			end
			for i=#hits,1,-1 do hits[i]=nil end
		end
	else
		for i,a in ipairs(points) do local b=points[i%#points+1];self:line(a[1],a[2],b[1],b[2],tone) end
	end
end
function Paint:merge(patterns)
	for k,v in pairs(patterns) do self.patterns[k]=bor(self.patterns[k] or 0,v) end
end
function Paint:tiles(ink,into,under,fallback)
	into=into or {}
	for k,value in pairs(self.patterns) do
		local mask=band(value,255)
		local bright=value>=256
		local bottom=(under and under[k]) or (fallback and fallback[k])
		if bottom then
			mask=bor(mask,atlas.pattern(bottom));bright=bright or atlas.exposure(bottom)==1
		end
		into[k]=atlas.tile(ink,mask,bright)
	end
	return into
end
return Paint

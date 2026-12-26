-- Pure strip builder. Coordinates are centred on the 640 x 400 design plane.
-- A layer groups disjoint marks of like ink; put overlapping material on a later layer.
local M = {tau=2*math.pi}
M.__index = M
local sin, cos, sqrt, floor = math.sin, math.cos, math.sqrt, math.floor
local scale, rgb = 12/640, 16777216
local function clamp(x) return math.max(0, math.min(1, x)) end

-- The high byte is transparency so ordinary 0xRRGGBB literals remain opaque.
function M.alpha(color, opacity)
	return color % rgb + rgb * floor(255 * (1-clamp(opacity)) + .5)
end

local function channel(a,b,v,d)
	return floor((1-v)*(floor(a/d)%256) + v*(floor(b/d)%256) + .5)
end
function M.mix(a,b,t)
	local v = clamp(t)
	return channel(a,b,v,65536)*65536 + channel(a,b,v,256)*256 + channel(a,b,v,1)
end

function M.color(ink)
	local a = 1 - floor(ink/rgb)/255
	local k = a/255
	return {(floor(ink/65536)%256)*k, (floor(ink/256)%256)*k, (ink%256)*k, a}
end

function M.new()
	return setmetatable({z=0, layers={}, batches={}, spare={}, points={}}, M)
end

function M:reset()
	local spare, batches = self.spare, self.batches
	-- Return by construction order, not sorted painter order. The same strip
	-- usually needs the same number of positions on its next frame.
	for i=#batches,1,-1 do
		local b = batches[i]
		spare[b.seq], batches[i] = b, nil
	end
	self.layers, self.z = {}, 0
end

local function allocate(strip,i)
	local pool = strip.points
	local top = #pool
	local p = pool[top] or {}
	if top > 0 then pool[top] = nil end
	strip.v[i] = p
	return p
end
local function point(strip,i,x,y)
	local p = strip.v[i] or allocate(strip,i)
	p[1],p[2]=x*scale,y*scale
end

-- All strips have even length. Repeat both endpoints across a break to avoid
-- drawing a chord between independent shapes (including translucent ones).
local function begin(self,ink,n,x,y)
	local layer = self.layers[self.z]
	if not layer then layer={}; self.layers[self.z]=layer end
	local b = layer[ink]
	if not b or b.n+n+2 > 480 then
		local pool, seq = self.spare, #self.batches+1
		b = pool[seq] or {v={}, points=self.points}
		pool[seq] = nil
		b.ink,b.z,b.seq,b.n = ink,self.z,seq,0
		self.batches[b.seq], layer[ink] = b,b
	end
	local v,i = b.v,b.n
	if i>0 then
		local tail, last = v[i+1],v[i]
		if not tail then tail=allocate(b,i+1) end
		tail[1],tail[2] = last[1],last[2]
		point(b,i+2,x,y)
		i=i+2
	end
	point(b,i+1,x,y)
	b.n=i+n
	return b,i+2
end

local function order(a,b)
	if a.z==b.z then return a.seq<b.seq end
	return a.z<b.z
end
function M:finish()
	local list = self.batches
	table.sort(list,order)
	local pool = self.points
	for _,b in ipairs(list) do
		for i=#b.v,b.n+1,-1 do
			pool[#pool+1], b.v[i] = b.v[i], nil
		end
	end
	return list
end

function M:rect(ink,x,y,w,h)
	local v,k=begin(self,ink,4,x,y)
	point(v,k,x+w,y); point(v,k+1,x,y+h); point(v,k+2,x+w,y+h)
end

-- Clockwise or counter-clockwise perimeter, not strip order.
function M:quad(ink,x1,y1,x2,y2,x3,y3,x4,y4)
	local v,k=begin(self,ink,4,x1,y1)
	point(v,k,x2,y2); point(v,k+1,x4,y4); point(v,k+2,x3,y3)
end

function M:tri(ink,x1,y1,x2,y2,x3,y3)
	local v,k=begin(self,ink,4,x1,y1)
	point(v,k,x2,y2); point(v,k+1,x3,y3); point(v,k+2,x3,y3)
end

function M:line(ink,x,y,u,v,width,tip)
	local dx,dy=u-x,v-y
	local len=sqrt(dx*dx+dy*dy)
	if len<.00001 then return end
	local nx,ny=-.5*dy/len,.5*dx/len
	local a,b=width*nx,width*ny
	local d,e=(tip or width)*nx,(tip or width)*ny
	self:quad(ink,x-a,y-b,x+a,y+b,u+d,v+e,u-d,v-e)
end

function M:diamond(ink,x,y,w,h)
	self:quad(ink,x-w,y,x,y-h,x+w,y,x,y+h)
end

-- Two vertices per cross-section. sample(u,i) returns the two banks of the band.
function M:ribbon(ink,steps,sample)
	local x,y,u,w=sample(0,0)
	local v,k=begin(self,ink,2*steps+2,x,y)
	point(v,k,u,w)
	for i=1,steps do
		x,y,u,w=sample(i/steps,i)
		point(v,k+1,x,y); point(v,k+2,u,w); k=k+2
	end
end

function M:disc(ink,x,y,rx,ry,steps)
	ry,steps=ry or rx,steps or 10
	local v,k=begin(self,ink,2*steps+2,x+rx,y)
	point(v,k,x+rx,y)
	for i=1,steps do
		local a=i*math.pi/steps
		local u,h=x+rx*cos(a),ry*sin(a)
		point(v,k+1,u,y-h); point(v,k+2,u,y+h); k=k+2
	end
end

function M:arc(ink,x,y,rx,ry,width,a,span,steps)
	local w=width*.5
	self:ribbon(ink,steps,function(t)
		local s,c=sin(a+t*span),cos(a+t*span)
		return x+(rx-w)*c,y+(ry-w)*s,x+(rx+w)*c,y+(ry+w)*s
	end)
end

function M:spark(ink,x,y,r)
	local z=self.z
	self:disc(M.alpha(ink,.13),x,y,r*3.1,r*3.1,8)
	self.z=z+1
	self:diamond(M.alpha(ink,.63),x,y,r*4,r*.38)
	self:diamond(ink,x,y,r*.54,r*2.35)
	self.z=z+2
	self:diamond(0xfffcf1,x,y,r*.63,r*.63)
	self.z=z
end

return M

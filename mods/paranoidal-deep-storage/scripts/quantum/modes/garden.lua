-- A full-field phyllotactic bed. Stock feeds new seeds through its centre;
-- packing waves deform the whole bed, rather than only turning a finished rosette.
local E=require "scripts.quantum.evolution"
local model=require "scripts.quantum.model"
local M={id="garden",base=13,hue=3,accent_shift=1,shared_shape=true}
local sin,cos,pi,sqrt,min,floor=math.sin,math.cos,math.pi,math.sqrt,math.min,math.floor
local cycle,count=1597,210
local tau=2*pi
-- Consecutive Fibonacci numbers approximate the golden angle and make the seed
-- address wrap exactly. A seed keeps its shape when the visible age window advances.
-- The two phase residues are cheap to compute and need no permanent record per seed.
-- Paint:polygon consumes its points synchronously; no polygon escapes the call.
local quad={{},{},{},{}}
local function seed(p,x,y,size,a,width,tone,ca,sa)
	ca,sa=ca or cos(a),sa or sin(a)
	local dx,dy=ca*size,sa*size
	local nx,ny=-sa*size*width,ca*size*width
	quad[1][1],quad[1][2]=x+dx,y+dy
	quad[2][1],quad[2][2]=x+dx*.25+nx,y+dy*.25+ny
	quad[3][1],quad[3][2]=x-dx,y-dy
	quad[4][1],quad[4][2]=x+dx*.25-nx,y+dy*.25-ny
	p:polygon(quad,tone,true)
end
function M.prepare(amount,magnitude)
	return {feed=floor(math.fmod(amount,250*cycle)/31.25)%(cycle*8),
		packing=floor(math.fmod(amount,12000)/12000*128)%128,
		depth=floor((magnitude or model.magnitude(amount))*32)}
end
function M.shape_key(s)
	local d=s.detail
	return d.feed..":"..d.packing..":"..d.depth
end
function M.empty(p) seed(p,31.5,17.5,1.5,-pi/2,.55,1) end
function M.draw(p,s,detail)
	local d=s.detail
	local age=d.feed/8
	local head=floor(age)
	local fraction=age-head
	local depth=d.depth/32
	local material=s.signature.seed/65521*tau
	local wave=tau*d.packing/128+depth*.37+material
	local rotation=.19*sin(depth*.41+material)
	local split=.38+.34*sin(wave)
	-- Both the filled seed and its detail stroke fit within 3 design units of (x,y).
	-- Paint clips to doubled pixel centres: x=0..127 and y=0..height-1.
	local bottom=(math.max(p.height,detail.height)-1)*.5+3
	for j=count-1,0,-1 do
		local index=(head-j)%cycle
		local a=tau*((index*610)%cycle)/cycle+rotation
		local r=1.65*sqrt((j+fraction)/count)
		-- Relative angles and radii change: this is not rigid rotation of one bitmap.
		local ripple=sin(3*a+wave)
		local theta=a+.22*ripple*sin(r*1.7)+.06*cos(5*a-2*wave+depth*.11)
		local radius=r*(1+.14*ripple*sin(pi*r/1.65))
		local u,v=radius*cos(theta),radius*sin(theta)
		-- A bipolar (Cassini) map opens one bed into two growth centres.
		-- Unlike a rigid rotation, this changes the large-scale packing and its waist.
		local real,imag=u*u-v*v+split*split,2*u*v
		local modulus=sqrt(real*real+imag*imag)
		local side=u>=0 and 1 or -1
		local bx=side*sqrt(math.max(0,(modulus+real)*.5))
		local by=(v>=0 and 1 or -1)*sqrt(math.max(0,(modulus-real)*.5))
		local x,y=31.5+32*bx,17.5+17.5*by
		if x>=-3 and x<=66.5 and y>=-3 and y<=bottom then
			local variation=tau*((index*55)%cycle)/cycle
			local spread=sin(variation+wave)
			local size=(1.65+.45*spread)*min(1,(j+fraction)*1.8)
			local width=.72+.12*cos(variation-wave)
			local tilt=math.atan2(by,bx-side*split)+.32*spread
			local ca,sa=cos(tilt),sin(tilt)
			seed(p,x,y,size,tilt,width,index%4==0 and 1 or 2,ca,sa)
			if index%7==0 then
				detail:line(x-size*.45*ca,y-size*.45*sa,x+size*.3*ca,y+size*.3*sa,2)
			end
		end
	end
	s.centres={{31.5-32*split,17.5,wave},{31.5+32*split,17.5,wave}}
	s.opening=split
end
function M.mark(p,s,g)
	local phase=E.fine(s.amount,34)
	for _,v in ipairs(g.centres or {}) do seed(p,v[1],v[2],1.2+phase*1.2,v[3]+phase,.55,2) end
end
function M.route(t,lane)
	local a=t*2*pi*1.4+lane
	return 31+20*(1-t)*cos(a),18+13*(1-t)*sin(a)
end
return M

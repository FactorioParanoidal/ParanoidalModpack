-- Kaleidoscopic magnification through an addressed hierarchy, not a capped colony.
local E=require "scripts.quantum.evolution"
local M={id="fractal",base=4,hue=0,accent_shift=2,quantized=true}
local sin,cos,pi,floor=math.sin,math.cos,math.pi,math.floor
local function point(r,a) return 31.5+1.48*r*cos(a),17.5+.87*r*sin(a) end
function M.empty(p) p:diamond(31.5,17.5,3,1.8,1) end
function M.draw(p,s,detail)
	local zoom=s.magnitude/2
	local level=floor(zoom)
	local phase=zoom-level
	local seed=s.signature.seed/65521*2*pi
	-- A fourfold increase doubles the lens magnification. At a level boundary,
	-- j becomes j-1: radius and absolute address stay identical for every retained facet.
	for j=-2,4 do
		local address=level+j
		local radius=12*2^(phase-j)
		local bend=.24+.085*sin(address*1.41421356237+seed)
		local waist=.59+.075*cos(address*1.73205080757+seed)
		local next_bend=.24+.085*sin((address+1)*1.41421356237+seed)
		for sector=0,5 do
			local axis=sector*pi/3
			for mirror=-1,1,2 do
				local ax,ay=point(radius*.47,axis)
				local bx,by=point(radius*.95,axis+mirror*bend)
				local cx,cy=point(radius*.66,axis+mirror*pi/6)
				local dx,dy=point(radius*waist,axis+mirror*bend*.45)
				p:line(ax,ay,bx,by,1);p:line(bx,by,cx,cy,1)
				p:line(cx,cy,dx,dy,1);p:line(dx,dy,ax,ay,1)
				-- The fold exposes the next, half-sized mirrored facet as it expands.
				local ex,ey=point(radius*.475,axis+mirror*next_bend)
				p:line(ax,ay,ex,ey,1)
				if radius>=2 then detail:line(bx,by,dx,dy,2) end
			end
		end
	end
	s.buds={}
	for i=0,15 do
		local x,y=point(9*2^phase,i*pi/8)
		s.buds[i]={x,y}
	end
end
function M.mark(p,s,g)
	local fine=E.fine(s.amount,16)
	local bud=g.buds and g.buds[floor(fine*16)]
	if bud then p:diamond(bud[1],bud[2],.6+fine,.4,2) end
	p:line(28,33,28+6*fine,33,2)
end
function M.route(t,lane,s)
	local _,_,age=E.level(s.amount,4)
	return 31+(lane-2)*(1+16*t)*sin(age*.23),33-27*t
end
return M

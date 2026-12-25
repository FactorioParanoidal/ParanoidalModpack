-- A camera advances through an unbounded sequence of addressed cross-sections.
-- Only the bounded visible slab is drawn; no age-dependent compression or final lid.
local E=require "scripts.quantum.evolution"
local M={id="tomograph",base=8,hue=2,accent_shift=2,quantized=true}
local sin,cos,pi,floor=math.sin,math.cos,math.pi,math.floor
local channel_angles={0,pi*.5,pi}
function M.empty(p) p:ring(31,22,5,2,1);p:line(31,23,31,17,1,true) end
local function section(address,depth,seed)
	local x,y=29+1.9*depth,31-6.2*depth
	local rx,ry=18.5-1.2*depth,3.2-.18*depth
	local phase=address*.917+seed
	local chambers={}
	local count=2+address%3
	for i=1,count do
		local t=(i-.5)/count
		chambers[i]={x+rx*((t-.5)*1.45+.035*sin(phase+i)),y+.32*sin(phase+i*2),
			rx*(.115+.025*sin(address*1.41421356237+i)),ry*(.45+.10*cos(phase-i))}
	end
	return {x=x,y=y,rx=rx,ry=ry,phase=phase,chambers=chambers}
end
local function at(s,a)
	local fold=1+.10*cos(3*a+s.phase)+.055*sin(5*a-s.phase*.7)
	return s.x+s.rx*fold*cos(a),s.y+s.ry*fold*sin(a)
end
function M.draw(p,s,detail)
	local travel=s.magnitude/3
	local level=floor(travel)
	local phase=travel-level
	local seed=s.signature.seed/65521*2*pi
	-- Include the off-screen predecessor so its channels enter without a carry pop.
	local previous=section(level+7,7-phase,seed)
	-- level+j is the physical slice address. It survives j -> j-1 at the
	-- camera boundary, including chamber count/shape and the connecting channels.
	for j=6,-1,-1 do
		local address,depth=level+j,j-phase
		local slab=section(address,depth,seed)
		if previous then
			for _,a in ipairs(channel_angles) do
				local ax,ay=at(previous,a);local bx,by=at(slab,a)
				p:line(ax,ay,bx,by,1)
			end
			for i,cell in ipairs(slab.chambers) do
				local upper=previous.chambers[1+floor((i-.5)*#previous.chambers/#slab.chambers)]
				p:line(upper[1],upper[2],cell[1],cell[2],1,true)
			end
		end
		E.stroke(p,function(t) return at(slab,t*2*pi) end,40,1)
		for i,cell in ipairs(slab.chambers) do
			E.stroke(detail,function(t)
				local a=t*2*pi
				local fold=1+.15*cos(3*a+address*.63+i)
				return cell[1]+cell[3]*fold*cos(a),cell[2]+cell[4]*fold*sin(a)
			end,16,2)
		end
		previous=slab
	end
	s.cut_span=18.5
end
function M.mark(p,s,g)
	if not g.cut_span then return end
	local t=E.fine(s.amount,32)
	E.stroke(p,function(u)
		local a=pi*.12+u*pi*.78
		return 30+g.cut_span*cos(a),26+4.8*sin(a)-t*4
	end,28,2)
end
function M.route(t,lane) return 9+46*t,26-13*t+(lane-2)*1.6 end
return M

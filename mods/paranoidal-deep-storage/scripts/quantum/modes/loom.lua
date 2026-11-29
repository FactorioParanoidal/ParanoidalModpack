-- Torus-knot cloth. Crossing ribs become a braid; mature braids form a linked assembly.
local E=require "scripts.quantum.evolution"
local M={id="loom",base=3,hue=1,accent_shift=2,quantized=true}
local sin,cos,pi,min,floor,sqrt=math.sin,math.cos,math.pi,math.min,math.floor,math.sqrt
local function basis(t,age,winding,radius)
	local a=t*2*pi
	local lobe_angle=(winding+1)*a
	return radius*(.72+.28*cos(lobe_angle+age*.22)),cos(winding*a),sin(winding*a),radius*.12*sin(lobe_angle)
end
local function knot(t,age,offset,cx,cy,radius)
	local r,dx,dy,lift=basis(t,age,2+floor(floor(age)%12/3),radius)
	r=r+offset
	return cx+r*dx,cy+r*.70*dy+lift
end
function M.empty(p) p:line(19,21,43,15,1);p:line(19,20,43,14,1,true) end
function M.draw(p,s,detail)
	local k,f,age=E.level(s.amount,3)
	local part,ancestor=E.window(age/12,4)
	local assemblies=1+floor(part)
	local n=assemblies==1 and 1 or assemblies+1
	local radius=assemblies==1 and 22 or 12/sqrt(assemblies*.55)
	age=age+ancestor*.73
	s.knots={};s.knot_age=age
	-- All strands and assemblies use the same 201 angular samples in this draw.
	local start=E.clamp(age/2)
	local winding=2+floor(floor(age)%12/3)
	local radial,dx,dy,lift={},{},{},{}
	for i=0,200 do radial[i],dx[i],dy[i],lift[i]=basis(i/200*start,age,winding,radius) end
	for j=1,n do
		local a=j*2*pi/n+age*.04
		local cx=assemblies==1 and 31 or 31+14*cos(a)
		local cy=assemblies==1 and 18 or 18+8*sin(a)
		for line=-1,1 do
			local offset,tone=line*.6,line==0 and 2 or 1
			local r=radial[0]+offset
			local px,py=cx+r*dx[0],cy+r*.70*dy[0]+lift[0]
			for i=1,200 do
				r=radial[i]+offset
				local x,y=cx+r*dx[i],cy+r*.70*dy[i]+lift[i]
				p:line(px,py,x,y,tone)
				px,py=x,y
			end
		end
		local ribs=12+floor(f*8)+k%3*4
		for i=0,ribs-1 do
			local t=i/ribs*start
			local x,y=knot(t,age,-.9,cx,cy,radius)
			local nx,ny=knot(t,age,.9,cx,cy,radius)
			p:line(x,y,nx,ny,1)
		end
		s.knots[#s.knots+1]={cx,cy,radius}
	end
end
function M.mark(p,s,g)
	local fine=E.fine(s.amount,27)
	for _,v in ipairs(g.knots or {}) do
		E.stroke(p,function(t) return knot(fine+(t-.5)*.035,g.knot_age,0,v[1],v[2],v[3]) end,16,2)
	end
end
function M.route(t,lane,s)
	local _,_,age=E.level(s.amount,3)
	return knot(t,age,(lane-2)*.5,31,18,20)
end
return M

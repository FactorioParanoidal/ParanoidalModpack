-- A binary lens changes its critical-curve topology with stock. Caustics are
-- mapped from those same contours, not drawn as an unrelated decorative petal.
local E=require "scripts.quantum.evolution"
local model=require "scripts.quantum.model"
local M={id="gravity",base=16,hue=1,accent_shift=1}
local sin,cos,pi,floor=math.sin,math.cos,math.pi,math.floor
local tau=2*pi
local nx,ny=48,32
local left,top,dx,dy=-2.6,-1.55,5.2/nx,3.1/ny
local function project(x,y) return 31.5+11*x,17.5+10.5*y end
function M.prepare(amount)
	return {phase=floor(math.fmod(amount,8191)/8191*256)%256,
		modulation=floor(math.fmod(amount,32749)/32749*256)%256,
		depth=floor(model.magnitude(amount)*64)}
end
function M.shape_key(s)
	local d=s.detail
	return d.phase..":"..d.modulation..":"..d.depth
end
function M.empty(p) p:line(5,18,59,18,1);p:ring(32,18,1.5,1.5,1) end
local function configuration(s)
	local p=s.detail
	local depth=p.depth/64
	local phase=tau*p.phase/256+.35*sin(tau*p.modulation/256)+1.05*depth+.15*sin(depth*.071)
	local separation=1.6+.9*cos(phase)
	local mass=.5+.20*sin(phase)+.06*sin(tau*p.modulation/256+depth*1.31)
	local angle=s.signature.twist*.23
	local x,y=separation*.5*cos(angle),separation*.5*sin(angle)
	return {{-x,-y,mass},{x,y,1-mass}},separation,mass
end
local function determinant(x,y,wells)
	local a,b=0,0
	for _,w in ipairs(wells) do
		local rx,ry=x-w[1],y-w[2]
		local r2=rx*rx+ry*ry
		if r2<1e-10 then return -1 end -- negative limiting sign at a point mass
		local factor=w[3]/(r2*r2)
		a=a+factor*(rx*rx-ry*ry);b=b+factor*2*rx*ry
	end
	local shear=a*a+b*b
	-- Bounded, sign-preserving determinant avoids an infinite value at a mass.
	return (1-shear)/(1+shear)
end
local function mapped(x,y,wells)
	local a,b=x,y
	for _,w in ipairs(wells) do
		local rx,ry=x-w[1],y-w[2]
		local r2=rx*rx+ry*ry
		if r2<1e-8 then return end
		a=a-w[3]*rx/r2;b=b-w[3]*ry/r2
	end
	return a,b
end
function M.draw(p,s,detail)
	local wells,separation,mass=configuration(s)
	-- Images of six straight field lines; none passes through a mass singularity.
	for _,y in ipairs({-1.5,-1,-.5,.5,1,1.5}) do
		E.stroke(p,function(t)
			local x,y2=mapped(left+5.2*t,y,wells)
			return project(x,y2)
		end,40,1)
	end
	local values={}
	for j=0,ny do for i=0,nx do
		local v=determinant(left+dx*i,top+dy*j,wells)
		values[j*(nx+1)+i+1]=v==0 and 1e-12 or v
	end end
	local nodes,segments,adjacent={},{},{}
	local function crossing(id,x0,y0,v0,x1,y1,v1)
		if not nodes[id] then
			-- Eight fixed bisections, then a secant inside the bracket. A raw
			-- grid chord is inaccurate enough to turn small caustics into streaks.
			for _=1,8 do
				local x,y=(x0+x1)*.5,(y0+y1)*.5
				local v=determinant(x,y,wells)
				if (v>0)==(v0>0) then x0,y0,v0=x,y,v else x1,y1,v1=x,y,v end
			end
			local t=v0/(v0-v1)
			nodes[id]={x0+(x1-x0)*t,y0+(y1-y0)*t}
		end
		return id
	end
	local function join(a,b)
		segments[#segments+1]={a,b}
		adjacent[a]=adjacent[a] or {};adjacent[b]=adjacent[b] or {}
		adjacent[a][#adjacent[a]+1]=b;adjacent[b][#adjacent[b]+1]=a
	end
	local vertical=nx*(ny+1)
	for j=0,ny-1 do for i=0,nx-1 do
		local k=j*(nx+1)+i+1
		local a,b,c,d=values[k],values[k+1],values[k+nx+2],values[k+nx+1]
		local x,y=left+i*dx,top+j*dy
		local edges={}
		if (a>0)~=(b>0) then edges[#edges+1]=crossing(j*nx+i+1,x,y,a,x+dx,y,b) end
		if (b>0)~=(c>0) then edges[#edges+1]=crossing(vertical+j*(nx+1)+i+2,x+dx,y,b,x+dx,y+dy,c) end
		if (c>0)~=(d>0) then edges[#edges+1]=crossing((j+1)*nx+i+1,x,y+dy,d,x+dx,y+dy,c) end
		if (d>0)~=(a>0) then edges[#edges+1]=crossing(vertical+j*(nx+1)+i+1,x,y,a,x,y+dy,d) end
		if #edges==2 then join(edges[1],edges[2])
		elseif #edges==4 then
			-- Bilinear asymptotic decider; exact saddles use a deterministic tie.
			local q=a*c-b*d
			if q>0 or (q==0 and (i+j)%2==0) then join(edges[1],edges[2]);join(edges[3],edges[4])
			else join(edges[1],edges[4]);join(edges[2],edges[3]) end
		end
	end end
	local seen,components={},0
	for first in pairs(adjacent) do if not seen[first] then
		components=components+1
		local pending={first};seen[first]=true
		while #pending>0 do
			local id=table.remove(pending)
			for _,next_id in ipairs(adjacent[id]) do if not seen[next_id] then
				seen[next_id]=true;pending[#pending+1]=next_id
			end end
		end
	end end
	local suppressed=0
	for _,segment in ipairs(segments) do
		local a,b=nodes[segment[1]],nodes[segment[2]]
		local ax,ay=project(a[1],a[2]);local bx,by=project(b[1],b[2])
		p:line(ax,ay,bx,by,2)
		local u,v=mapped(a[1],a[2],wells);local w,z=mapped(b[1],b[2],wells)
		if u and w and (u-w)^2+(v-z)^2<=1 then
			-- Source-plane caustics enlarged for readability, not a second mass contour.
			ax,ay=project(u*1.65,v*1.65);bx,by=project(w*1.65,z*1.65)
			detail:line(ax,ay,bx,by,2)
		else suppressed=suppressed+1 end
	end
	s.centres={}
	for _,w in ipairs(wells) do
		local x,y=project(w[1],w[2]);s.centres[#s.centres+1]={x,y}
		p:star(x,y,.65)
	end
	s.topology={components=components,segments=#segments,suppressed=suppressed,separation=separation,mass=mass}
end
function M.mark(p,s,g)
	local phase=E.fine(s.amount,24)
	for _,v in ipairs(g.centres or {}) do p:diamond(v[1],v[2],.4+.6*phase,.4,2) end
end
function M.route(t,lane,s)
	local _,_,age=E.level(s.amount,16)
	local a=pi*2*t
	return 32+(10+lane)*cos(a+age*.27),18+(7+lane)*sin(a+age*.27)
end
return M

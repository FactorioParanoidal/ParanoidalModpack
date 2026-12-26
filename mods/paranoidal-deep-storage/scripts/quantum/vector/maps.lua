-- Digit addresses in a rectangular subdivision, a signed tree and the complex plane.
local mesh=require 'scripts.quantum.vector.mesh'
local number=require 'scripts.quantum.vector.number'
local floor=math.floor

-- A Morton prefix is at most seven completed rectangles plus the next cell.
-- Split alternating axes from the high bit down, exactly 128 positions per plate.
local levels={0xffea9f,0xffbb60,0xe77852,0xc45580,0x8954bc,0x5050a1,0x314379}
local function morton(p,q)
	local digits=number.digits(q.n,128,8)
	for i,d in ipairs(digits) do
		local left=-298+151*((8-i)%4)
		local top=i<=4 and 11 or -155
		local x,y,w,h=0,0,16,8
		local value=d
		p.z=0
		p:rect(0x1b253b,left,top,144,144)
		p.z=1
		for k=7,1,-1 do
			local horizontal=k%2==1
			if horizontal then w=w/2 else h=h/2 end
			local weight=2^(k-1)
			if value>=weight then
				p:rect(levels[k],left+9*x,top+18*y,9*w-1,18*h-1)
				value=value-weight
				if horizontal then x=x+w else y=y+h end
			end
		end
		p.z=2
		for j=1,7 do
			p:rect(0x151d34,left+18*j-1,top,1,144)
			p:rect(0x151d34,left,top+18*j-1,144,1)
		end
		p.z=3
		p:rect(d>0 and 0x7affea or 0x39536e,left+9*x+1,top+18*y+1,6,15)
	end
end

local function cedar(p,q)
	-- The heap index is one more than the exponent. The root is +1.
	local set,weight={},{}
	local n=q.n
	for i=1,55 do
		local r=n%2
		set[i]=r==1
		n=(r-n)/2
	end
	for i=55,1,-1 do weight[i]=(set[i] and 1 or 0)+(weight[i*2] or 0)+(weight[i*2+1] or 0) end
	local x,y={},{}
	for level=0,5 do
		local first=2^level
		for k=0,first-1 do
			local i=first+k
			if i>55 then break end
			x[i]=((k+.5)/first-.5)*586
			y[i]=133-level*55
			if i>1 then
				local j=floor(i/2)
				p.z=0
				local ink=weight[i]>0 and 0x479685 or 0x193b40
				local w=1.5+math.sqrt(weight[i])*2
				local u,v=.67*x[i]+.33*x[j],y[j]-21
				p:line(ink,x[j],y[j],u,v,w,w*.8)
				p:line(ink,u,v,x[i],y[i],w*.8,w*.5)
			end
			local r=16-level*1.72
			local ink=i%2==1 and 0x8eed8a or 0xfe817f
			p.z=1
			p:diamond(set[i] and ink or 0x275051,x[i],y[i],r,r*1.32)
			p.z=2
			if set[i] then
				p:rect(0x111f26,x[i]-.55*r,y[i]-1.2,1.1*r,2.4)
				if i%2==1 then p:rect(0x111f26,x[i]-1.2,y[i]-.55*r,2.4,1.1*r) end
			else p:diamond(0x071920,x[i],y[i],r*.72,r*.99) end
		end
	end
end

-- A paperfolding path orders the powers of -1+i. Mark edge centres, not the
-- self-touching corners. Four digits after every 2 input bits suffice, with
-- extra room for the sign of the final carry.
local folded={{0,0}}
local function fold()
	local x,y,dx,dy=0,0,1,0
	local l,r,t,b=0,0,0,0
	for i=1,112 do
		x,y=x+dx,y+dy
		folded[i+1]={x,y}
		l,r,t,b=math.min(l,x),math.max(r,x),math.min(t,y),math.max(b,y)
		local j=i
		while j%2==0 do j=j/2 end
		if j%4==1 then dx,dy=-dy,dx else dx,dy=dy,-dx end
	end
	for _,v in ipairs(folded) do
		local a=(v[1]-l)/(r-l)-.5
		local d=(v[2]-t)/(b-t)-.5
		if r-l>=b-t then v[1],v[2]=560*a,302*d else v[1],v[2]=560*d,302*a end
	end
end
fold()
local phases={0xffd571,0x7fedcc,0x76adff,0xd18dff,0xff8069,0xc8ee71,0x45dfea,0xee75c0}
local function dragon(p,q)
	local a,b=q.n,0
	for i=1,112 do
		local digit=(a+b)%2
		local x,y=folded[i][1],folded[i][2]
		local u,v=folded[i+1][1],folded[i+1][2]
		local ink=phases[(i-1)%8+1]
		p.z=0
		p:line(0x293d53,x,y,u,v,3)
		local cx,cy=(x+u)*.5,(y+v)*.5
		p.z=1
		if digit==1 then
			p:line(ink,x,y,u,v,6.8)
			p.z=2
			p:diamond(ink,cx,cy,9,9)
			p.z=3
			p:diamond(0xfff9db,cx,cy,4,4)
		elseif (i-1)%8==0 then p:diamond(0x8497a7,cx,cy,3,3) end
		-- Gaussian division by (-1+i) after subtracting the low digit.
		a,b=(b-(a-digit))*.5,(-(a-digit)-b)*.5
	end
end

return {
	{id='morton',bg=0x080c1a,paint=morton},
	{id='cedar',bg=0x06161a,paint=cedar},
	{id='dragon',bg=0x0b1020,paint=dragon},
}

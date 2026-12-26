-- Three transforms of the same stock: subset rank, finite differences and
-- signed Walsh coefficients. Work is bounded by the representation, not N.
local mesh=require 'scripts.quantum.vector.mesh'
local number=require 'scripts.quantum.vector.number'
local abs,sqrt,sin,cos=math.abs,math.sqrt,math.sin,math.cos

-- C(62,20)>2^53. Addition, not factorials: keep the exact predecessor of
-- every representable rank and saturate the entries that can never be taken.
local pascal={[0]={[0]=1}}
for i=1,61 do
	local a,b=pascal[i-1],{[0]=1}
	for k=1,math.min(i,20) do b[k]=math.min(2^53,(a[k] or 0)+a[k-1]) end
	pascal[i]=b
end
local function staircase(p,q)
	local n,j=q.n,61
	local rises={}
	for k=20,1,-1 do
		while (pascal[j][k] or 0)>n do j=j-1 end
		local term=pascal[j][k] or 0
		rises[j]=term
		n=n-term
		j=j-1
	end
	local y=147
	for i=0,61 do
		local x=i*9.6-298
		local term=rises[i]
		local next_y=term and y-15 or y
		local color=term and (term==0 and 0x4d6377 or 0xffc167) or 0x5be7c0
		p.z=0
		p:rect(0x122336,x,-153,8.5,next_y+153)
		p:rect(term and 0x73502d or 0x164042,x,next_y,8.5,148-next_y)
		p.z=1
		p:line(color,x,next_y,x+9.6,next_y,3)
		if term then
			p:line(color,x,y,x,next_y,3.8)
			p:diamond(color,x,next_y,5,5)
		end
		p:rect(term and color or 0x365060,x,153,8.5,7)
		y=next_y
	end
end

local pigments={0x25354b,0x346ab0,0x4dacf7,0x60ece1,0x87dc81,0xf5eb7b,0xffac5c,0xff645d,0xc164ed,0xe9a1f9}
local function differences(p,q)
	local row=number.digits(q.n,10,16)
	for depth=0,15 do
		local length=16-depth
		local y=-151+depth*20
		for i=1,length do
			local n=row[i]
			local x=(.5*(length+1)-i)*37
			local color=pigments[n+1]
			p.z=0
			p:diamond(color,x,y,17,9.25)
			p.z=1
			p:tri(mesh.alpha(0x060b1e,.32),x-17,y,x,y+9.25,x+17,y)
			p.z=2
			if n>0 then p:rect(0xfff9df,x-n*1.35,y-1.2,n*2.7,2.4) end
			-- Reading from right to left leaves row[i+1] untouched.
			if i<length then row[i]=(n-row[i+1])%10 end
		end
	end
end

-- A unit bit adds one whole Walsh basis vector, never a cosmetic hash.
local function spectrum(p,q)
	local a=number.digits(q.n,2,64)
	local half=1
	while half<64 do
		for start=1,64,2*half do
			for i=start,start+half-1 do
				local x,y=a[i],a[i+half]
				a[i],a[i+half]=x+y,x-y
			end
		end
		half=half*2
	end
	local tau=mesh.tau
	p:arc(0x435475,0,0,171,103,2,0,tau,96)
	for i,v in ipairs(a) do
		local u=(i-1)*tau/64-math.pi/2
		local m=abs(v)
		local sign=v>=0 and 1 or -1
		local len=m==0 and 0 or sign*(.085+.49*sqrt(m/53))
		local color=mesh.mix(v>0 and 0x1ec9ba or 0x9d58ed,v>0 and 0xd1ff81 or 0xff7897,(m%8)/7)
		local function rim(angle,t) return 171*cos(angle)*t,103*sin(angle)*t end
		local x,y=rim(u,1)
		local x1,y1=rim(u-.043,1)
		local x2,y2=rim(u+.043,1)
		local x3,y3=rim(u+.025,1+len)
		local x4,y4=rim(u-.025,1+len)
		p.z=1
		if m>0 then
			p:quad(color,x1,y1,x2,y2,x3,y3,x4,y4)
			p.z=2
			p:tri(mesh.alpha(0x000715,.3),x,y,x2,y2,x3,y3)
			p:line(0xffffff,x3,y3,x4,y4,1.6)
		else p:diamond(0x657894,x,y,2,2) end
	end
	-- The DC coefficient is the number of set bits, repeated on a 53-stop dial.
	for i=1,53 do
		local angle=tau*(i-1)/53-math.pi/2
		p:line(i<=a[1] and 0xe7fb9a or 0x263552,42*cos(angle),25*sin(angle),58*cos(angle),35*sin(angle),2.6)
	end
end

return {
	{id='pascal',bg=0x080f1c,paint=staircase},
	{id='differences',bg=0x090c1c,paint=differences},
	{id='walsh',bg=0x080a21,paint=spectrum},
}

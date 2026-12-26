-- Three positional notations. A guide is a vacant position, never a tick effect.
local number=require 'scripts.quantum.vector.number'
local mesh=require 'scripts.quantum.vector.mesh'
local floor=math.floor

-- Decimal soroban. One upper bead of five, four lower beads of one.
local function soroban(p,q)
	local digits=number.digits(q.n,10,16)
	local high=16
	while high>1 and digits[high]==0 do high=high-1 end
	local group={0xffae51,0x32cdcf,0xae83f9,0x78cd73,0xff7985,0xf3db76}
	p:rect(0x87644a,-300,-58,600,9)
	p:rect(0x524034,-300,-164,600,5)
	p:rect(0x524034,-300,150,600,5)
	local function bead(x,y,ink,on)
		p.z=2
		p:diamond(on and ink or 0x343448,x,y,16,13)
		p.z=3
		p:tri(on and mesh.mix(ink,0xffffff,.48) or 0x484658,x-16,y,x,y-13,x+16,y)
		p:rect(on and 0x71443a or 0x171929,x-5,y-2,10,4)
	end
	for i,d in ipairs(digits) do
		local g=floor((i-1)/3)
		local x=282-(i-1)*36-g*5
		p.z=1
		p:rect(i<=high and 0xb59168 or 0x433941,x-1.6,-162,3.2,313)
		if i%3==1 then p:disc(0xffebbe,x,-53.5,3.5) end
		bead(x,d>=5 and -73 or -140,group[g+1],d>=5)
		for k=1,4 do
			local on=k<=d%5
			bead(x,on and -34+28*(k-1) or 134-28*(4-k),group[g+1],on)
		end
	end
end

-- Cistercian units, tens, hundreds and thousands share a stave. The four
-- staves use successive factors of ten thousand (most significant at left).
local function scriptorium(p,q)
	local digits=number.digits(q.n,10,16)
	local ink={0xffc167,0xfc797a,0x8be4c6,0xa59bfd}
	for col=0,3 do
		local x=219-col*146
		p.z=1
		p:rect(0xb9a892,x-3,-139,6,278)
		for j=1,4 do
			local n=digits[4*col+j]
			local side=j%2==1 and 1 or -1
			local sign=j<3 and -1 or 1
			local u,y,v=x+56*side,136*sign,55*sign
			local color=ink[j]
			local function stroke(a,b,c,d)
				p.z=2
				p:line(mesh.alpha(color,.14),a,b,c,d,18)
				p.z=3
				p:line(color,a,b,c,d,8)
				p.z=4
				p:line(0xfff0d4,a,b,c,d,1.8)
			end
			-- A blank quadrant is a guide, never a tally from the previous one.
			if n==0 then p.z=1; p:diamond(0x453944,u,y,4,4) end
			if n==1 or n==5 or n==7 or n==9 then stroke(x,y,u,y) end
			if n==2 or n==8 or n==9 then stroke(x,v,u,v) end
			if n==3 then stroke(x,y,u,v) end
			if n==4 or n==5 then stroke(x,v,u,y) end
			if n>=6 then stroke(u,y,u,v) end
			if n>0 then
				p.z=5
				for k=1,n do p:diamond(color,x+side*(6*k+3),sign*27,2.1,4.4) end
			end
		end
	end
end

-- Primorial place values. Product through 43 = 13 082 761 331 670 030 > 2^53.
-- Each bridge divides the string into the number of intervals of that radix.
local radices={2,3,5,7,11,13,17,19,23,29,31,37,41,43}
local function harp(p,q)
	local n=q.n
	for i,base in ipairs(radices) do
		local d=math.fmod(n,base)
		n=(n-d)/base
		local x=282-(i-1)*43.4
		local u=160-(i-1)*24.6
		-- The highest stop, including its diamond, stays inside the camera.
		local top=-134+40*math.sin((i-1)*.43)
		local h=149-top
		local a=d/(base-1)
		local color=mesh.mix(0x46dce3,0xff9870,a)
		local function place(t) return x+t*(u-x),top+h*t end
		local px,py=place(1-a)
		p.z=0
		p:line(0x293d54,x,top,u,149,2)
		if d>0 then
			p:line(mesh.alpha(color,.15),u,149,px,py,12,23)
			p:line(color,u,149,px,py,3,5)
		end
		p.z=1
		for j=0,base-1 do
			local tx,ty=place(1-j/(base-1))
			local w=j%5==0 and 7 or 3
			p:rect(j<=d and color or 0x476177,tx-w,ty-1,2*w,2)
		end
		p.z=2
		p:diamond(d>0 and color or 0x4c6886,px,py,11,8)
		p.z=3
		p:diamond(d>0 and 0xfff6dc or 0x0d1523,px,py,4,3)
	end
end

return {
	{id='soroban',bg=0x130f1b,paint=soroban},
	{id='scriptorium',bg=0x150f1a,paint=scriptorium},
	{id='harp',bg=0x060f20,paint=harp},
}

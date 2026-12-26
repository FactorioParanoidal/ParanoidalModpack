-- The floating city and the press use two different forms of carry: balanced
-- ternary swaps whole districts, factoradic order permutes mechanical parts.
local mesh=require 'scripts.quantum.vector.mesh'
local sin,cos,floor,min,max=math.sin,math.cos,math.floor,math.min,math.max
local tau,pi,alpha,mix=mesh.tau,math.pi,mesh.alpha,mesh.mix

local district={20,14,15,21,8,9,13,16,19,22,26,27,7,10,25,28,2,3,12,17,18,23,32,33,1,4,6,11,24,29,31,34,0,5,30,35}
local blocks={}
for i,tile in ipairs(district) do
	local x,y=(tile%6-floor(tile/6))*43,(tile%6+floor(tile/6)-5)*11
	local mid=1-math.abs(x)/260
	blocks[i]={x=x,y=y,w=22+(17*i)%13,h=32+mid*(37+(13*i)%65)}
end
local function ternary(q)
	local n=q.n
	q.trits={}
	for i=1,36 do
		local digit=math.fmod(n,3)
		if digit==2 then digit=-1 end
		q.trits[i]=digit
		n=(n-digit)/3
	end
end
local function sunset(p)
	for i=0,20 do
		p:rect(mix(0x291937,0xf79655,i/20),-321,-210+i*10,642,11)
		p:rect(mix(0x081629,0x346799,i/20),-321,200-i*10,642,11)
	end
	p.z=2
	p:disc(0xffdf99,59,-54,87,87,35)
	for i=1,3 do
		p.z=3+i
		for k=0,68 do
			local h=(14+(k*k*7+19*i)%69)*(4-i)*.32
			p:rect(mix(0xb8674b,0x372239,i/3),-330+k*10,-h,11,h)
			p:rect(mix(0x356394,0x0b2548,i/3),-330+k*10,0,11,h*.76)
		end
	end
end

local function tower(p,a,side,i)
	local x,y,w=a.x,a.y,a.w
	local h=min(156+y*side,a.h-.23*side*y)
	local cold=side<0
	local beam=cold and 0x7ceeff or 0xffe7a5
	local lamp=cold and 0x22a2ef or 0xf58644
	local z=(cold and 0 or 100)+(y/11+5)*6
	local roof=y-side*h
	local d=side*w*.26
	p.z=z
	p:quad(cold and 0x113964 or 0x703335,x-w,y,x-w,roof,x,roof+d,x,y+d)
	p:quad(cold and 0x071831 or 0x271b32,x+w,y,x+w,roof,x,roof+d,x,y+d)
	p.z=z+1
	for col=-4,4 do
		local u=x+col*w*.205
		local v=roof+d*(1-math.abs(col)*.205)
		p:line(0x101528,u,v,u,v+h*side,2)
		if col~=0 then
			for row=5,h-3,7 do
				local lit=(row*17+col*13+i*5)%11<4
				p:rect(lit and beam or lamp,u-w*.064,v+row*side,w*.128,lit and 2.8 or 1.3)
			end
		end
	end
	p.z=z+2
	for k=18,h-2,26 do
		p:line(0x141629,x-w,y-k*side,x,y-k*side+d,3.8)
		p:line(0x0e1126,x,y-k*side+d,x+w,y-k*side,3.8)
	end
	p:line(lamp,x,roof+d,x,y+d,1.3)
	p:diamond(cold and 0x3889b2 or 0xda8346,x,roof,w,math.abs(d))
	p.z=z+3
	p:diamond(0x171b31,x,roof,w*.74,math.abs(d)*.74)
	p.z=z+4
	p:diamond(beam,x,roof-side*3,w*.52,math.abs(d)*.52)
	if i%3~=2 then
		local end_y=roof-side*(18+i*19%14)
		p:line(beam,x,roof,x,end_y,1.8)
		p:diamond(beam,x,end_y,3,4.5)
	end
end

local function skyline(p,q)
	for i,a in ipairs(blocks) do if q.trits[i]==-1 then tower(p,a,-1,i) end end
	p.z=80
	p:diamond(0x080f21,0,6,258,67)
	p.z=81
	p:diamond(0x513842,0,0,258,67)
	for i,a in ipairs(blocks) do
		p.z=82
		p:diamond(0x202335,a.x,a.y,40,10.3)
		p.z=83
		p:diamond(q.trits[i]<0 and 0x2d99ca or 0x675052,a.x,a.y,28,7.1)
		p.z=84
		p:diamond(0x182338,a.x,a.y,23,5.9)
		p.z=85
		p:diamond(q.trits[i]<0 and 0x84f5fe or 0xc98d5c,a.x,a.y,5,1.7)
	end
	for i,a in ipairs(blocks) do if q.trits[i]==1 then tower(p,a,1,i) end end
end
local function city(p,q,t)
	-- The exposed edge mirrors twelve low digits, even when a tower is occluded.
	for i=1,12 do
		local side=i%2==1 and -1 or 1
		local d=q.trits[i]
		local color=d>0 and 0xffcb74 or d<0 and 0x50ceff or 0x667182
		local x=floor((i-1)/2)*43+2
		local y=71-.26*x
		p.z=1
		p:line(color,x*side,y,(x+39)*side,y-10.14,d==0 and 1.7 or 5)
		if d~=0 then
			local f=(d*t*.37+i*.43)%1
			p.z=2
			p:spark(color,(x+39*f)*side,y-10.14*f,3.1)
		end
	end
	for i=1,13 do
		local side=i%2==0 and 1 or -1
		local x=(((.025+.009*(i%3))*t+.72*i)%1)*700-350
		local y=side*(89+83*(i*.618%1))
		p.z=6
		p:line(side<0 and 0xffd284 or 0x58aaf4,x-26,y,x,y,0,2)
		p:diamond(0xfffefa,x,y,2,1.8)
	end
end

local enamel={0xff6441,0xffcb49,0x52e6ce,0xed586c,0xa599ff,0x8dd9ff,0xffedde,0xbada58}
local factorial={5040,720,120,24,6,2,1,1}
local function permutations(q)
	local n=q.n
	q.wheels={}
	for w=1,3 do
		local ids={1,2,3,4,5,6,7,8}
		local r=math.fmod(n,40320)
		n=(n-r)/40320
		local order={}
		for k,radix in ipairs(factorial) do
			local i=floor(r/radix)
			order[k]=table.remove(ids,i+1)
			r=r-i*radix
		end
		q.wheels[w]=order
	end
	q.core=n
end
local function housing(p)
	for side=-1,1,2 do
		for j=-7,7 do
			local y=j*29
			p:rect(0x262b30,side*137,y-12,side*190,24)
			p:rect(0x414951,side*139,y-12,side*188,2)
			p:rect(0x090d11,side*152,y-4,side*160,8)
			p:rect(0xb84d21,side*159,y-3,side*118,3)
		end
		p.z=2
		p:quad(0x353c44,142*side,-161,245*side,-94,245*side,94,142*side,161)
		p:rect(0x0b1016,side*182,-70,side*137,140)
		p.z=3
		p:rect(0x383538,side*192,-62,side*114,124)
		p.z=4
		for i=-2,2 do p:rect(0x09090d,side*198,i*22-8,side*101,16) end
		p.z=1
	end
	p.z=5
	p:disc(0x0b1016,0,0,201,201,56)
	p.z=6
	for _,r in ipairs({{198,2,0x67767b},{192,6,0x394149},{184,4,0xa74e26},{179,1,0xffce87},{156,9,0x354048},{149,2,0xa0adb1}}) do
		p:arc(r[3],0,0,r[1],r[1],r[2],0,tau,104)
	end
	p.z=7
	for i=0,95 do
		local a=tau*i/96
		p:line(i%4==0 and 0xfff2bb or 0xc06a39,183*cos(a),183*sin(a),190*cos(a),190*sin(a),2.6)
		if i%4==0 then p:disc(0x10161a,193*cos(a),193*sin(a),3.1,3.1,5) end
	end
	for j=1,4 do
		p.z=8+j
		p:disc(alpha(0xf64b0d,.31),0,0,145-21*j,145-21*j,32)
	end
end
local function forge(p,q,t)
	for side=-1,1,2 do
		for i=-2,2 do
			local w=77+14*sin(t*1.4+i)
			p:rect(0xf5672d,side*202,i*22-5,side*w,10)
			p:rect(0xffdc7e,side*202,i*22-1,side*(w-8),2)
		end
	end
	for w=2,3 do
		local r=172-(w-2)*13
		for j,id in ipairs(q.wheels[w]) do
			local a=(j-1)*pi/4+(w==2 and .04 or -.08)*t
			for k=1,8 do
				local u=a+k*pi/40
				p:line(k<=id and enamel[id] or 0x31373b,(r-4)*cos(u),(r-4)*sin(u),(r+4)*cos(u),(r+4)*sin(u),8)
			end
		end
	end
	for j,id in ipairs(q.wheels[1]) do
		local a=(j-.5)*pi/4+.09*sin(t*.44)
		local c,s=cos(a),sin(a)
		local function xy(x,y) return x*c-y*s,x*s+y*c end
		local function part(ink,x,y,u,v,h,k,m,n)
			local a1,b1=xy(x,y)
			local a2,b2=xy(u,v)
			local a3,b3=xy(h,k)
			p:quad(ink,a1,b1,a2,b2,a3,b3,xy(m,n))
		end
		local r=62+4*sin(t*1.47+.5*j)+id*.82
		p.z=1
		part(0x06090d,r,-23,136,-53,142,43,r,24)
		p.z=2
		part(0x536370,r,-17,130,-43,139,34,r,18)
		p.z=3
		part(0x242b37,r,-12,128,-32,130,27,r,14)
		p.z=4
		part(enamel[id],r+6,-9,119,-25,123,-11,r+11,6)
		part(0xffe091,r-3,-18,r+1,-18,r+1,17,r-3,17)
		p.z=5
		for k=1,id do
			local x=85+4.25*k
			part(enamel[id],x,9,x+2.6,9,x+5,18,x+2.4,18)
		end
		local x,y=xy(130,3)
		p:disc(0x889297,x,y,5,5,6)
		p.z=6
		p:disc(0x11161d,x,y,3,3,5)
	end
	p.z=7
	p:arc(0xffdf80,0,0,55,55,2,0,tau,64)
	p:arc(0xfa662b,0,0,49,49,2,0,tau,64)
	for i=1,73 do
		local a=i*2.39996
		local u=(i*.382+t*(.28+.07*(i%6)))%1
		local r=45+u*u*134
		p:line(i%3==0 and 0xff7c38 or 0xffed91,r*cos(a),r*sin(a),(r+10*u)*cos(a+.018),(r+10*u)*sin(a+.018),2,0)
	end
	local height,n=41+3*sin(t*1.42),6+q.core%3
	local color=mix(0xfc661c,0x50eac5,q.core/138)
	p.z=8
	for j=-1,n do
		local a=(t*.53)%(tau/n)+tau*j/n
		local b=a+tau/n
		if b>0 and a<pi then
			a,b=max(0,a),min(b,pi)
			local x,y=33*cos(a),10*sin(a)-7
			local u,v=33*cos(b),10*sin(b)-7
			local k=math.abs(cos(a+.64))
			p:tri(mix(color,0xfffbe0,k),x,y,u,v,0,-height)
			p:tri(mix(color,0xffbd3f,.6*k),x,y,u,v,0,height)
			p.z=9
			p:line(0xfff3c7,x,y,0,-height,1.3); p:line(0xffce82,x,y,0,height,1.25)
			p.z=8
		end
	end
	p.z=10
	p:spark(0xffda73,0,-height,5)
end
return {
	{id='city',bg=0x141728,live=true,backdrop=sunset,prepare=ternary,structure=skyline,paint=city},
	{id='forge',bg=0x14161b,live=true,backdrop=housing,prepare=permutations,paint=forge},
}

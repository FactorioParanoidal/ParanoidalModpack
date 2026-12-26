-- Monochrome triangle strips carry the optics; no lights, sprites or particle entities.
local mesh=require 'scripts.quantum.vector.mesh'
local number=require 'scripts.quantum.vector.number'
local alpha,tau=mesh.alpha,mesh.tau
local sin,cos,abs,sqrt=math.sin,math.cos,math.abs,math.sqrt
local function stars(p)
	for i=1,97 do
		local x,y=(i*173)%635-317,(i*i*31+71*i)%383-191
		local r=.65+(i%7)*.12
		p:diamond(i%6==0 and 0x7d94b3 or 0x35435e,x,y,r,r)
	end
end

local edges,faces={},{}
for i=0,15 do
	for d=0,3 do
		if math.floor(i/2^d)%2==0 then
			edges[#edges+1]={i,i+2^d}
			for e=d+1,3 do
				if math.floor(i/2^e)%2==0 then faces[#faces+1]={i,i+2^d,i+2^d+2^e,i+2^e} end
			end
		end
	end
end
local function gray(q)
	local b=number.digits(q.n,2,54)
	q.switches={}
	for i=1,53 do q.switches[i]=b[i]~=b[i+1] end
end
local function cube(p,q,t)
	local vertices={}
	local sx,sy=0,0
	local turns={}
	local function turn(a,b,phase) turns[#turns+1]={a,b,cos(phase),sin(phase)} end
	turn(1,4,.18+.64*sin(.181*t))
	turn(2,4,.21*sin(.23*t+.31))
	turn(3,4,.16*cos(.194*t))
	turn(1,3,.71+t*.128)
	turn(3,2,.43+.19*sin(.27*t))
	turn(1,2,-.15+.18*sin(.18*t))
	for i=0,15 do
		local v={}
		for j=1,4 do v[j]=(math.floor(i/2^(j-1))%2)*2-1 end
		for _,r in ipairs(turns) do
			local a,b,c,s=r[1],r[2],r[3],r[4]
			v[a],v[b]=v[a]*c-v[b]*s,v[a]*s+v[b]*c
		end
		local h=1/(2.48-.94*v[4]-.144*v[3])
		v[1],v[2],v[3]=v[1]*h*1.22,v[2]*h,h
		sx,sy=sx+v[1]/16,sy+v[2]/16
		vertices[i]=v
	end
	local scale=1000
	for i=0,15 do
		local v=vertices[i]
		scale=math.min(scale,166/(abs(v[2]-sy)+.001),275/(abs(v[1]-sx)+.001))
	end
	for i=0,15 do
		local v=vertices[i]
		v[1],v[2]=(v[1]-sx)*scale,(v[2]-sy)*scale
	end
	for i,f in ipairs(faces) do
		local a,b,c,d=vertices[f[1]],vertices[f[2]],vertices[f[3]],vertices[f[4]]
		local lit=q.switches[32+i]
		p.z=1
		p:quad(lit and alpha(0xf18138,.32) or alpha(0x4857db,.055),a[1],a[2],b[1],b[2],c[1],c[2],d[1],d[2])
		if lit then
			p.z=2
			local x,y=(a[1]+b[1]+c[1]+d[1])*.25,(a[2]+b[2]+c[2]+d[2])*.25
			p:spark(0xffbf6d,x,y,6)
		end
	end
	for i,edge in ipairs(edges) do
		local a,b=vertices[edge[1]],vertices[edge[2]]
		local x,y,u,v=a[1],a[2],b[1],b[2]
		local dx,dy=u-x,v-y
		local lit=q.switches[i]
		local ink=lit and 0x2adfff or 0xa060ff
		p.z=5
		p:line(alpha(ink,.11),x,y,u,v,lit and 16 or 7)
		p.z=6
		p:line(alpha(ink,.36),x,y,u,v,lit and 7 or 3)
		p.z=7
		p:line(ink,x,y,u,v,lit and 3.2 or 1.5)
		p.z=8
		if lit then
			local at=.5+.36*sin(i*19+.65*t)
			p:line(0xc3ffff,x+(at-.09)*dx,y+(at-.09)*dy,x+(at+.09)*dx,y+(at+.09)*dy,3.8)
			p:spark(0x32daff,x+at*dx,y+at*dy,3.2)
		else
			local len=math.max(1,sqrt(dx*dx+dy*dy))
			for j=-1,1 do
				local h=.5+j*6/len
				p:line(0xcb9bff,x+h*dx-3*dy/len,y+h*dy+3*dx/len,x+h*dx+3*dy/len,y+h*dy-3*dx/len,1.6)
			end
		end
	end
	p.z=11
	for i=0,15 do
		local v=vertices[i]
		p:spark(i<8 and 0xb085ff or 0x80eaff,v[1],v[2],3.3+4*v[3])
	end
end

local function inverse(q)
	q.knots={}
	for i,base in ipairs({2,3,5}) do
		local n,f,r,second=q.n,1,0,0
		local pos=0
		while n>0 do
			local d=math.fmod(n,base)
			n=(n-d)/base
			f=f/base
			r=r+d*f
			if pos==1 then second=d end
			pos=pos+1
		end
		q.knots[i]={r,second}
	end
end

local function curve(i,x,d,t)
	if i==2 then return (41+d)*(1-.000006*x*x)+.0001*d*x+5*sin(x*.016+t*.24) end
	local r=(i==1 and 107 or 98)+d
	local v=r*r-x*x
	return (i==1 and -1 or 1)*sqrt(.5*(v+sqrt(v*v+13500000)))+d*.14
end
local function rotate(x,y) return .984*x+.178*y,.984*y-.178*x end
local widths={80,50,31,20,11,4}
local heat={alpha(0x932253,.11),alpha(0xf13216,.19),alpha(0xff6327,.35),alpha(0xff822c,.62),0xffb358,0xfff0cf}
local knot_colors={0x49efff,0xff47ab,0xffe445,0xa679ff,0xa8ff8d}
-- The rear arcs are stationary lenses. Reuse their entire field and move
-- the hot filaments on top; the foreground gas continues to undulate.
local function gas(p,i,z,t)
	local factor=i==3 and .43 or 1
	local xs,ys={},{}
	for k=0,84 do
		local x=-345+690*(k/84)
		local y=curve(i,x,0,t)+1.55*sin(x*.026+t*.48)+.8*sin(x*.06-t*.48)
		xs[k],ys[k]=rotate(x,y)
	end
	for j,w in ipairs(widths) do
		local dx,dy=.089*w*factor,.492*w*factor
		p.z=z+j
		p:ribbon(heat[j],84,function(_,k)
			return xs[k]-dx,ys[k]-dy,xs[k]+dx,ys[k]+dy
		end)
	end
	p.z=z+7
	for j=1,14 do
		local d,phase,w=(j-7.5)*3.9*factor,j*4+t*.6,(.62+.29*(j%3))*factor
		p:ribbon(j%3==0 and 0xff9b54 or alpha(0xffe9b5,.64),67,function(u)
			local x=-345+690*u
			local y=curve(i,x,d,t)+1.55*sin(x*.026+phase)+.8*sin(x*.06-phase)
			local a,b=rotate(x,y-w)
			return a,b,rotate(x,y+w)
		end)
	end
end
local function orbit(p)
	stars(p)
	gas(p,3,1,0); gas(p,1,11,0)
end
local function streaks(p,i,z,t)
	local factor=i==3 and .43 or 1
	p.z=z
	for j=1,43 do
		local speed=(.049+.011*(j%7))*(i==2 and 1 or -1)
		local start=((j*.61803+t*speed)%1)*810-405
		local length,d,phase=24+14*(j%6),((j*37)%57-28)*factor,j+t*.43
		if start<363 and start+length>-363 then
			p:ribbon(j%4==0 and 0xff7425 or 0xffeed9,8,function(u)
				local x=start+length*u
				local y=curve(i,x,d,t)+1.55*sin(x*.026+phase)+.8*sin(x*.06-phase)
				local w=1.4*factor*sin(u*math.pi)
				local a,b=rotate(x,y-w)
				return a,b,rotate(x,y+w)
			end)
		end
	end
end
local function disc(p,q,t)
	streaks(p,3,8,t); streaks(p,1,18,t)
	p.z=20
	p:disc(0x03010a,0,0,92,92,48)
	p:arc(0xffdf8d,0,0,92,92,2.7,0,tau,96)
	p.z=21
	for i=1,8 do p:arc(0xff8c5a,0,0,95+i%4,95+i%4,1.2,.3*t+i*2.7,.73,14) end
	gas(p,2,22,t); streaks(p,2,30,t)
	for i,k in ipairs(q.knots) do
		local x=(k[1]-.5)*(i==1 and 366 or i==2 and 490 or 295)
		local y=curve(i,x,0,t)
		local u,v=rotate(x,y)
		local ink=knot_colors[k[2]+1]
		p.z=34
		for j=1,4 do p:disc(alpha(ink,.24),u,v,12*j,5*j,12) end
		p.z=35
		p:spark(ink,u,v,13)
		p.z=38
		for j=0,k[2] do p:diamond(0xfff8c5,u+(j-.5*k[2])*7,v+(i==1 and -20 or 20),2.3,2.3) end
	end
end

return {
	{id='hypercube',bg=0x090927,live=true,backdrop=stars,prepare=gray,paint=cube},
	{id='accretion',bg=0x090512,live=true,backdrop=orbit,prepare=inverse,paint=disc},
}

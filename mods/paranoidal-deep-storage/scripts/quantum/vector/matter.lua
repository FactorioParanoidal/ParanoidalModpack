-- Soft liquid surfaces and interference curtains, built entirely from bands.
local mesh=require 'scripts.quantum.vector.mesh'
local number=require 'scripts.quantum.vector.number'
local sin,cos,floor,ceil=math.sin,math.cos,math.floor,math.ceil
local min,max,abs=math.min,math.max,math.abs
local alpha,mix,tau=mesh.alpha,mesh.mix,mesh.tau

local fib={1,2}
while fib[#fib]<2^53 do fib[#fib+1]=fib[#fib]+fib[#fib-1] end
local function zeckendorf(q)
	local n=q.n
	local terms={}
	for i=#fib,1,-1 do
		if n>=fib[i] then n=n-fib[i]; terms[#terms+1]=i-1 end
	end
	q.terms=terms
end

-- A compact cubic density kernel. Visit each drop's bounding box only, not
-- every drop at every sample. Rows and columns live for one projection.
local step,rows,cols=5,72,120
local function deposit(grid,x,y,r,tone)
	local radius=r*1.48
	local inv=1/(radius*radius)
	local l,h=max(0,ceil((x-radius+300)/step)),min(cols,floor((x+radius+300)/step))
	local top,bottom=max(0,ceil((y-radius+180)/step)),min(rows,floor((y+radius+180)/step))
	for j=l,h do
		local col=grid[j]
		if not col then col={}; grid[j]=col end
		col.used=true
		local dx=j*step-300-x
		local v=1-dx*dx*inv
		for k=top,bottom do
			local dy=k*step-180-y
			local d=v-dy*dy*inv
			if d>0 then
				local w=d*d*d
				col[k]=(col[k] or 0)+w
				col[k+rows+1]=(col[k+rows+1] or 0)+tone*w
			end
		end
	end
end

local function sections(grid,t)
	local paths,last,now={},{},{}
	for j=0,cols do
		local col=grid[j]
		if col and col.used then
			local top,peak,hue,prior=nil,0,0,0
			local x=j*step-300
			for k=0,rows+1 do
				local d=k>rows and 0 or col[k] or 0
				if d>=.125 then
					if not top then top=(k-(d-.125)/(d-prior))*step-180 end
					if d>peak then peak,hue=d,col[k+rows+1]/d end
				elseif top then
					local bottom=(k-(.125-d)/(prior-d))*step-180
					local y,r=(top+bottom)*.5,(bottom-top)*.5
					-- Track the greatest overlap. New lobes enter at a point and
					-- separate branches never get a strip across empty space.
					local path,best=nil,0
					for _,v in ipairs(last) do
						local tip=v[#v]
						local overlap=min(bottom,tip.y+tip.r)-max(top,tip.y-tip.r)
						if tip.x<x and overlap>best then path,best=v,overlap end
					end
					if not path then
						path={{x=x-step*.63,y=y,r=0,w=0},hue=hue,peak=0}
						paths[#paths+1]=path
					end
					if peak>path.peak then path.peak,path.hue=peak,hue end
					local bend=.13*sin(x*.047+t*.83)+.11*(1-peak)+.07*sin(x*.097-t*.41)
					path[#path+1]={x=x,y=y,r=r,w=bend}
					now[#now+1]=path
					top,peak=nil,0
				end
				prior=d
				-- Release both channels after the last read at this row. The next
				-- frame can reuse the column's storage, not its previous values.
				if k<=rows then col[k],col[k+rows+1]=nil,nil end
			end
			col.used=false
		end
		last,now=now,last
		for i=#now,1,-1 do now[i]=nil end
	end
	return paths
end

local limits={-1,-.93,-.79,-.545,-.47,-.26,-.12,-.06,.02,.15,.46,.72,.92,1}
local reflections={0xd8ffff,0x598999,0xd7f4ff,0xffffff,0x8db0bd,0x405e71,0xf5ffff,0x172b38,0x05111f,0,0x243b4a,0x071624,0xc0e2e4}
local function mercury(p,q,t)
	local grid=p.liquid or {}
	p.liquid=grid
	for index,id in ipairs(q.terms) do
		local j=index-1
		local x,y,r
		if j==0 then x,y,r=(#q.terms==1 and 0 or -41+14*sin(.42*t)),10*cos(.62*t),83
		elseif j==1 then x,y,r=86+31*sin(.49*t),-18-29*sin(.53*t+.5),58
		else
			local a=2.4*j-.27+.16*sin(.7*t+j)+t*.092
			local d=min(1,(j-1)/7)
			x=cos(a)*(123+125*d+18*cos(t*.51+j))
			y=sin(a)*(80+55*d+16*sin(t*.4+j))
			r=max(10,44*.841^(j-2))
		end
		deposit(grid,x,y,r*(.96+.06*cos(.61*t+id)),(id*7%11)/10)
	end
	if #q.terms==0 then
		p:arc(0x456479,0,0,93,33+4*sin(t),2,0,tau,52)
		return
	end
	local low=q.terms[#q.terms]
	local reflex=low==0 and -1 or low==1 and 1 or 0
	for _,path in ipairs(sections(grid,t)) do
		local tip=path[#path]
		path[#path+1]={x=tip.x+step*.63,y=tip.y,r=0,w=0}
		local tint=mix(0x28cbea,0xe37277,floor(path.hue*6+.5)/6)
		if reflex~=0 then tint=mix(tint,reflex<0 and 0x55ffff or 0xffc248,.8) end
		for j,ink in ipairs(reflections) do
			local a,b=limits[j],limits[j+1]
			p:ribbon(ink==0 and tint or ink,#path-1,function(_,k)
				local s=path[k+1]
				local bend=s.w+reflex*.12
				return s.x,s.y+s.r*(a+bend*(1-a*a)),s.x,s.y+s.r*(b+bend*(1-b*b))
			end)
		end
	end
end

local sky={0x16f7bd,0x39e9ff,0x5193ff,0xb16aff,0xff64b1,0xffba39,0xa2ed5c,0x63ffe1}
local function octal(q) q.phases=number.digits(q.n,8,18) end
local function night(p)
	for i=0,15 do p:rect(mix(0x040a20,0x1b4255,i/15),-330,-205+25*i,660,26) end
	p.z=2
	for i=1,117 do
		local r=.8+(i%11)*.08
		p:diamond(i%13==0 and 0xe9efff or 0x576b94,i*179%640-320,i*i*59%318-197,r,r*1.3)
	end
end
local function aurora(p,q,t)
	local steps=120
	for l=0,2 do
		local edge=sky[q.phases[3-l]+1]
		local top=l==2 and 0x8c52fe or l==1 and 0xea6ad4 or 0x47c5ff
		local xs,ys,hs={},{},{}
		for j=0,steps do
			local u=j/steps
			local x=u*720-360
			local y=-59+61*l+(l-1)*.08*x
			for k=0,5 do
				local d=q.phases[3*k+3-l]
				y=y+(k==0 and 53 or 21/k)*sin(u*tau*(1.12+k*k*.53)+d*math.pi/4+(l+1)*.68+t*(k%2==1 and -.21 or .23)*(k+1))
			end
			xs[j],ys[j]=x,y+4*sin(79*u+2.2*sin(17*u-t)+t*.6)
			hs[j]=(113+29*sin(14*u+l+t*.3)+53*l)*(1-.4*u)
		end
		local z=l*20
		for band=1,10 do
			local h=(11-band)/10
			p.z=z+band
			p:ribbon(alpha(mix(edge,top,h),.055+.16*(1-h)),steps,function(_,j)
				return xs[j],ys[j],xs[j]-h*34,ys[j]-h*hs[j]
			end)
		end
		p.z=z+11
		for j=1,steps do
			local h=.45+.21*sin(j*9-t)+.3*sin(j*37+t*.57)
			p:line(alpha(edge,.26),xs[j],ys[j],xs[j]-34*h,ys[j]-hs[j]*h,3.8,0)
		end
		for j,width in ipairs({10,4,1.8}) do
			p.z=z+11+j
			local color=j==1 and alpha(edge,.31) or j==2 and edge or 0xf1fffe
			p:ribbon(color,steps,function(_,k) return xs[k],ys[k]-.5*width,xs[k],ys[k]+.5*width end)
		end
	end
	for layer=1,2 do
		p.z=62+layer
		p:ribbon(layer==1 and 0x143050 or 0x090f21,110,function(u,j)
			local x=u*640-320
			local y=144+layer*11-(15+55*(abs(x)/320)^1.8)*(.49+.36*cos(j*.22+layer*2)+.12*sin(j*.69)+.15*sin(23*j))
			return x,y,x,204
		end)
	end
	p.z=65
	p:rect(0x0d1e32,-320,167,640,35)
	p.z=66
	for j=1,81 do p:rect(alpha(sky[q.phases[1]+1],.32),j*191%640-320,167+j*19%32,7+5*cos(t+j),1.3) end
end

return {
	{id='mercury',bg=0x071923,live=true,prepare=zeckendorf,paint=mercury},
	{id='aurora',bg=0x060b20,live=true,backdrop=night,prepare=octal,paint=aurora},
}

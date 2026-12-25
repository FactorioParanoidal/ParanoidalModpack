-- Prime facets. A bounded, exact-range bank replaces the old fixed 17239 ceiling.
local primes=require "scripts.quantum.primes"
local Paint=require "scripts.quantum.paint"
local M={id="mosaic",base=4,hue=2,accent_shift=2,mark_material=true}
local floor,sqrt,sin,cos,pi=math.floor,math.sqrt,math.sin,math.cos,math.pi
function M.prepare(amount)
	local whole=floor(amount)
	local approximate=amount>=2^53
	local exponent=0
	if approximate then
		local mantissa,e=math.frexp(amount)
		whole=floor(mantissa*2^41);exponent=e-41
	end
	local counts,left,active={},whole,1
	for i=#primes,1,-1 do
		local prime=primes[i]
		if whole>=prime and active==1 then active=i end
		local copies=0
		while left>=prime and copies<6 do left=left-prime;copies=copies+1 end
		assert(left<prime,"prime bank ratio bound")
		if left==1 and copies>0 and prime>2 then copies,left=copies-1,prime+1 end
		counts[i]=copies
	end
	return {counts=counts,unit=left,fraction=approximate and 0 or amount-floor(amount),
		approximate=approximate,exponent=exponent,active=active,whole=whole}
end
local function clip(poly,nx,ny,d)
	local out={}
	for i,a in ipairs(poly) do
		local b=poly[i%#poly+1]
		local da,db=a[1]*nx+a[2]*ny-d,b[1]*nx+b[2]*ny-d
		if da<=0 then out[#out+1]=a end
		if (da<0 and db>0) or (da>0 and db<0) then
			local t=da/(da-db);out[#out+1]={a[1]+t*(b[1]-a[1]),a[2]+t*(b[2]-a[2])}
		end
	end
	return out
end
local function layout(n)
	local points,shards={},{}
	for i=1,n do
		local angle=i*pi*(3-sqrt(5))
		local radius=n==1 and 0 or sqrt((i-.7)/n)*24
		points[i]={radius*cos(angle),radius*sin(angle)}
	end
	for i,a in ipairs(points) do
		local poly={}
		for k=0,5 do poly[#poly+1]={27*cos(pi*k/3),27*sin(pi*k/3)} end
		for j,b in ipairs(points) do
			if j~=i then
				local nx,ny=b[1]-a[1],b[2]-a[2]
				poly=clip(poly,nx,ny,(b[1]^2+b[2]^2-a[1]^2-a[2]^2)/2)
			end
		end
		local x,y=0,0
		for _,v in ipairs(poly) do x,y=x+v[1]/#poly,y+v[2]/#poly end
		local cell={centre={32+x,18+y*.59},rim={},fills={}}
		for _,v in ipairs(poly) do cell.rim[#cell.rim+1]={32+x+(v[1]-x)*.91,18+(y+(v[2]-y)*.91)*.59} end
		shards[i]=cell
	end
	return shards
end
-- Only raster fills are reused. Do not retain clipped polygon vertices after painting them.
local function sector(cell,j)
	local a,b=(j-1)*pi/3,j*pi/3
	local nx,ny=sin(a),-cos(a)
	local centre=cell.centre
	local wedge=clip(cell.rim,nx,ny,nx*centre[1]+ny*centre[2])
	nx,ny=-sin(b),cos(b)
	return clip(wedge,nx,ny,nx*centre[1]+ny*centre[2])
end
function M.empty(p) p:diamond(32,18,5,3,1) end
function M.shape_key(s) return s.detail.active end
function M.draw(p,s,_,pass,previous)
	-- A visible Mosaic retains its visited tiers: crossing a prime boundary back and
	-- forth must not recompute the Voronoi diagram. No module global roots the bank.
	local levels=previous and previous.levels or {}
	local n=s.detail.active
	local shards=levels[n] or (pass and pass[M])
	if not shards or #shards~=n then shards=layout(n) end
	levels[n]=shards
	if pass then pass[M]=shards end
	s.levels,s.shards=levels,shards
	for _,cell in ipairs(shards) do p:polygon(cell.rim,1) end
end
function M.mark(detail,s,g,p)
	local sum=s.detail
	for i,cell in ipairs(g.shards) do
		local centre,count=cell.centre,sum.counts[i]
		if count>0 then
			if not cell.fills[count] then
				local shape=Paint.new(36)
				for j=1,count do shape:polygon(sector(cell,j),j%2==0 and 2 or 1,true) end
				cell.fills[count]=shape.patterns
			end
			p:merge(cell.fills[count])
			detail:diamond(centre[1],centre[2],.6,.5,2)
		end
	end
	-- Parity is an explicit fine-reading datum, not an invented prime term.
	local odd=sum.whole%2==1
	detail:diamond(5+(odd and 2 or 0),33,1,.65,2)
	if sum.unit>0 then detail:line(10,33,12,33,2) end
	if sum.fraction>0 then detail:line(15,33,15+18*sum.fraction,33,2) end
	if sum.approximate then
		p:line(44,32,58,32,1,true)
		detail:line(44,33,44+14*(sum.exponent/1024),33,2)
	end
end
local function safe_text(text)
	-- LocalisedString primitive elements are bounded to 200 characters.
	local result={""}
	local i=1
	while i<=#text do
		local finish=math.min(i+179,#text)
		while text:byte(finish+1) and text:byte(finish+1)>=128 and text:byte(finish+1)<192 do finish=finish-1 end
		result[#result+1]=text:sub(i,finish);i=finish+1
	end
	return result
end
function M.scale_tooltip(s)
	if s.amount==0 then return {"pds-quantum.mosaic-zero"} end
	local sum,terms=s.detail,{}
	for i=#primes,1,-1 do
		local n=sum.counts[i]
		if n>0 then terms[#terms+1]=(n>1 and n.." × " or "")..string.format("%.0f",primes[i]) end
	end
	if #terms==0 then return {"pds-quantum.mosaic-no-primes",string.format("%.6g",s.amount)} end
	local equation=safe_text(table.concat(terms," + "))
	if sum.approximate then return {"pds-quantum.mosaic-approximate",equation,sum.exponent} end
	if sum.unit+sum.fraction>0 then return {"pds-quantum.mosaic-remainder",equation,string.format("%.6g",sum.unit+sum.fraction)} end
	return {"pds-quantum.mosaic-sum",equation}
end
function M.route(t,lane) return 7+50*t,18+8*sin(t*pi*2+(lane-1)*.4) end
return M

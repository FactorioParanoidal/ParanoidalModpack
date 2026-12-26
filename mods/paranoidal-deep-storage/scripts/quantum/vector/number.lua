-- Every figure takes an integer in [0,2^53). The optional rail carries only
-- the part of the reading that does not fit in the figure, never time or rate.
local M = {}
local floor, fmod, frexp = math.floor, math.fmod, math.frexp
local boundary = require('scripts.amount').boundary

function M.digits(n,base,count)
	local digits={}
	for i=1,count do
		-- Dividing first can round a quotient up at an odd radix boundary.
		local digit=fmod(n,base)
		digits[i]=digit
		n=(n-digit)/base
	end
	return digits
end

function M.read(value,low)
	local n,frac,shift,high=floor(value),value-floor(value),0,false
	if value>=boundary*2 or (value>0 and value<1) then
		local f,e=frexp(value)
		n,shift,frac=f*boundary,e-53,0
	elseif value>=boundary then
		-- Subtract 2^53 *before* adding an odd native item, including
		-- the case where the rounded high word was one item too large.
		n,high=value-boundary,true
		if low and low%1==0 then n,low=n+low,nil end
	end
	return {n=n,frac=frac,shift=shift,high=high,low=low}
end

local function bits(p,n,count,x,pitch,on,y)
	for i=1,count do
		local lit=n%2==1
		local h=lit and 12 or 3
		p:rect(lit and on or 0x4b556a,x+(count-i)*pitch,y-h,pitch-2,h)
		n=floor(n/2)
	end
end

-- The significand is an exact 53-bit integer. Even a subnormal exponent
-- fits in eleven bits. A negative low word subtracts rather than adds.
local function component(p,value,y)
	local f,e=frexp(math.abs(value))
	bits(p,f*boundary,53,-298,9,value<0 and 0xff7c96 or 0x83efda,y)
	bits(p,math.abs(53-e),11,190,10,e>53 and 0x77deff or 0xffbd73,y)
end

function M.loupe(p,q)
	local extra=q.high or q.shift~=0 or q.frac~=0
	if not extra and not q.low then return end
	p.z=1000
	p:rect(0x080d18,-320,167,640,33)
	p.z=1001
	local y=q.low and 181 or 190
	if q.high then
		p:diamond(0xffcc79,0,y-6,18,6)
		p:line(0xffcc79,-288,y-6,-25,y-6,2); p:line(0xffcc79,25,y-6,288,y-6,2)
	elseif q.shift~=0 then
		bits(p,math.abs(q.shift),11,-164,30,q.shift>0 and 0xffc15e or 0x77deff,y)
	elseif q.frac~=0 then
		component(p,q.frac,y)
	end
	if q.low then component(p,q.low,extra and 197 or 190) end
end

return M

-- Scale is an address in a hierarchy, not a gain that asymptotically stops changing.
local M={}
local log,floor,max,min=math.log,math.floor,math.max,math.min
function M.level(amount,base)
	local q=log(1+amount)/log(base)
	local k=floor(q)
	return k,q-k,q
end
function M.stroke(p,fn,steps,tone,dotted)
	local x,y=fn(0)
	for i=1,steps do local a,b=fn(i/steps);p:line(x,y,a,b,tone,dotted);x,y=a,b end
end
function M.clamp(x) return max(0,min(1,x)) end
-- Hierarchical camera: a full assembly becomes a component, rather than reaching a stock ceiling.
function M.window(value,capacity)
	local level=0
	while value>capacity do value=value/2;level=level+1 end
	return value,level
end
-- Small stock differences are growing seams/buds on the object, not transport pulses.
function M.fine(amount,span) return math.fmod(amount,span)/span end
function M.point(x,y,rx,ry,a) return x+rx*math.cos(a),y+ry*math.sin(a) end
return M

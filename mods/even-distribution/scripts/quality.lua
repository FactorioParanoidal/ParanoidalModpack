-- Paranoidal: quality helpers for logistic filters and inventory contents.
-- Rank: positive tiers by their level, normal 0, the defect qualities of ic-more-qualities below normal
-- (ic-defect-1 = -1 ... ic-defect-5 = -5; their prototype level is 0 like normal, so the name decides).
local this = {}

local GE = "\226\137\165" -- U+2265, returned by the API for ">="
local LE = "\226\137\164" -- U+2264, returned by the API for "<="
local NE = "\226\137\160" -- U+2260, returned by the API for "!="

local ranks = {}
local filter_order = {}
do
	local index = 0
	for name in pairs(prototypes.quality) do
		index = index + 1
		filter_order[name] = index
	end
end

-- Distribution preference, separate from the engine's filter ordering.
function this.rank(quality)
	quality = quality or "normal"
	local rank = ranks[quality]
	if rank == nil then
		local grade = string.match(quality, "^ic%-defect%-(%d+)$")
		if grade then
			rank = -tonumber(grade)
		else
			local prototype = prototypes.quality[quality]
			rank = prototype and prototype.level or 0
		end
		ranks[quality] = rank
	end
	return rank
end

-- Does a logistic filter (CompiledLogisticFilter: quality/comparator nil = any quality) take `quality`?
function this.matches(filter, quality)
	local wanted = filter.quality
	if wanted == nil then return true end
	quality = quality or "normal"
	local comparator = filter.comparator or "="
	if comparator == "=" then return quality == wanted end
	if comparator == "!=" or comparator == NE then return quality ~= wanted end
	local a, b = filter_order[quality], filter_order[wanted]
	if not (a and b) then return false end
	if comparator == ">" then return a > b end
	if comparator == "<" then return a < b end
	if comparator == ">=" or comparator == GE then return a >= b end
	if comparator == "<=" or comparator == LE then return a <= b end
	return quality == wanted
end

-- A wildcard/range request is one target shared by all matching qualities,
-- not one full target for every quality being cleaned up. Preserve the largest
-- applicable shortfall rather than summing overlapping filters.
function this.remaining(filters, inventory, item, quality)
	if not (inventory and inventory.valid) then return 0 end
	local remaining, contents, exact = 0
	for _, filter in pairs(filters or {}) do
		if filter.name == item and (not filter.type or filter.type == "item") and filter.count > remaining
			and this.matches(filter, quality) then
			local supplied = 0
			if filter.quality and (not filter.comparator or filter.comparator == "=") then
				exact = exact or inventory.get_item_count{name=item, quality=quality or "normal"}
				supplied = exact
			else
				contents = contents or inventory.get_contents()
				for _, entry in pairs(contents) do
					if entry.name == item and this.matches(filter, entry.quality) then supplied = supplied + entry.count end
				end
			end
			remaining = math.max(remaining, filter.count - supplied)
		end
	end
	return remaining
end

function this.key(name, quality)
	return name .. "|" .. (quality or "normal")
end

return this

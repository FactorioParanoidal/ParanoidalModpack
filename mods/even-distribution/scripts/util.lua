local util = {}

-- escape string for use with regex
local quotepattern = '(['..("%^$().[]*+-?"):gsub("(.)", "%%%1")..'])'
function util.escape(str)
    return str:gsub(quotepattern, "%%%1")
end

function util.isValid(object)
	return object and object.valid
end

function util.destroyIfValid(object)
	if util.isValid(object) then object.destroy() end
end

function util.isValidStack(stack)
	return util.isValid(stack) and stack.valid_for_read
end

function util.isValidPlayer(player) -- valid, connected and alive player
	return util.isValid(player) and 
		   player.connected and (
		       player.controller_type == defines.controllers.character or
		       player.controller_type == defines.controllers.god or
		       player.controller_type == defines.controllers.editor
		   )
end

function util.isCraftingMachine(entity)
	return entity.type == "furnace" or entity.type == "assembling-machine" or entity.type == "rocket-silo"
end

-- Maximum possible count for one row, not expected yield. A recycler may return only the extra unit.
function util.itemProductCount(product)
	if product.type ~= "item" or product.independent_probability == 0 then return 0 end
	local shared = product.shared_probability
	if shared and shared.min >= shared.max then return 0 end
	local count = product.amount or product.amount_max
	if (product.extra_count_fraction or 0) > 0 then return count + 1 end
	return count
end

function util.hasInventory(prototype)
	for __,index in pairs(defines.inventory) do
		if prototype.get_inventory_size(index) then return true end
	end
	return false
end

function util.isEmpty(tbl) -- empty table
	return type(tbl) == "table" and next(tbl) == nil
end

function util.isFilled(tbl) -- filled table
	return type(tbl) == "table" and next(tbl) ~= nil
end

function util.distribute(entities, totalItems, func)
	if #entities == 0 then return end
	local insertAmount = math.floor(totalItems / #entities)
	local remainder = totalItems % #entities
	
	for entity in util.epairs(entities) do
		if util.isValid(entity) then
			local amount = insertAmount
			if remainder > 0 then
				amount = amount + 1
				remainder = remainder - 1
			end

			func(entity, amount)
		end
	end
end

-- Divide a pool across an ordered array. Existing stock which could not be
-- removed is already part of a target's share. Each pass either exhausts
-- the pool or retires at least one full/overstocked target; a large locked
-- balance cannot consume thousands of identical one-item iterations.
function util.allocate(targets, pool, insert)
	local active = targets
	while pool > 0 and #active > 0 do
		local total, highest = pool, 0
		for _, row in ipairs(active) do
			total = total + row.assigned
			if row.assigned > highest then highest = row.assigned end
		end
		local share, extra = math.floor(total / #active), total % #active
		local nextActive = {}
		-- Only build a filtered list if a locked balance exceeds this share.
		if highest > share then
			for _, row in ipairs(active) do
				if row.assigned <= share then nextActive[#nextActive+1] = row end
			end
		else
			for i, row in ipairs(active) do
				local wanted = share + (i <= extra and 1 or 0) - row.assigned
				local put = wanted > 0 and insert(row, wanted) or 0
				pool = pool - put
				row.assigned, row.current = row.assigned + put, row.current + put
				if put == wanted then nextActive[#nextActive+1] = row else row.full = true end
			end
		end
		active = nextActive
	end
	return pool
end

-- A drag only needs the first target to check vehicle compatibility. Preserve epairs order.
function util.firstEntity(tbl)
	local ids = rawget(tbl, "id")
	if ids then
		for _, entity in pairs(ids) do return entity end
	end
	return util.epairs(tbl)() -- position-only targets, including sparse legacy tables
end

function util.epairs(tbl) -- iterator for tables with entity based indices
	-- Paranoidal: iterate a snapshot. The old hand-written walker reused the x key of the previous
	-- surface and failed on the empty sub-tables that removals leave behind.
	local values, n = {}, 0
	local tblId = rawget(tbl, "id")
	if tblId then
		for __, value in pairs(tblId) do
			n = n + 1
			values[n] = value
		end
	end
	local tblPos = rawget(tbl, "pos")
	if tblPos then
		for __, bySurface in pairs(tblPos) do
			for __, byX in pairs(bySurface) do
				for __, value in pairs(byX) do
					n = n + 1
					values[n] = value
				end
			end
		end
	end

	local i = 0
	return function()
		i = i + 1
		return values[i]
	end
end

return util
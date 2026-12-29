-- Paranoidal: keeps the per-item state of tools (durability: science packs, repair packs) and ammo (rounds)
-- through the name/count transfers of this mod.
--
-- LuaInventory.remove{name, count} takes the partly used top item of a stack first, and insert{name, count}
-- creates whole items (checked in Factorio 2.0.77), so moving a used pack or magazine through the mod made it
-- whole again (endless science, free rounds). A transfer is wrapped instead: the state total of the item over
-- every inventory involved is taken before, and whatever the transfer created is drained afterwards, first
-- from the targets (where the new items went), then from the player.
local this = {}

local EPSILON = 1e-6
local instanceTypes = {
	["item-with-tags"] = true, ["item-with-label"] = true, ["item-with-inventory"] = true,
	["item-with-entity-data"] = true, ["armor"] = true, ["blueprint"] = true, ["blueprint-book"] = true,
	["deconstruction-item"] = true, ["upgrade-item"] = true, ["selection-tool"] = true,
}

-- Do not run count-based automation on items whose instance cannot be reconstructed.
local eligible = {}
function this.canRedistribute(item, quality)
	if not item or (quality and not prototypes.quality[quality]) then return false end
	local allowed = eligible[item]
	if allowed == nil then
		local prototype = prototypes.item[item]
		-- A name/count insertion would reset the spoil clock.
		allowed = prototype ~= nil and not instanceTypes[prototype.type] and prototype.get_spoil_ticks() == 0
		eligible[item] = allowed
	end
	return allowed
end

local function plain(object)
	if type(object) == "table" and object.toPlain then return object:toPlain() end
	return object
end

-- "durability" (tools, repair tools) or "ammo"; nil for items without a per-item state.
function this.field(item)
	local prototype = prototypes.item[item]
	if not prototype then return nil end
	if prototype.type == "ammo" then return "ammo" end
	if (prototype.type == "tool" or prototype.type == "repair-tool") and not prototype.infinite then return "durability" end
	return nil
end

local function unitOf(prototype, field, quality)
	if field == "ammo" then return prototype.magazine_size end
	return prototype.get_durability(quality)
end

local function matches(stack, item, quality)
	return stack and stack.valid_for_read and stack.name == item and stack.quality.name == quality
end

-- Every inventory of a LuaControl (player: its character inventories; entity: all of them), the cursor
-- of a player and the trunk of the vehicle the player drives.
local function collect(controls)
	local inventories, stacks, seen = {}, {}, {}
	-- Skip the extra index for a single destination and for refund reconciliation.
	local byUnit = #controls > 2 and {} or nil
	local function addControl(control)
		control = plain(control)
		if not (control and control.valid) then return end
		-- A driven vehicle can also be a target. Visit it once, in first-seen order.
		local isPlayer = control.object_name == "LuaPlayer"
		local unit = byUnit and not isPlayer and control.unit_number
		if unit then
			if byUnit[unit] then return end
			byUnit[unit] = true
		else
			for __, other in ipairs(seen) do
				if other == control then return end
			end
			seen[#seen + 1] = control
		end
		local ok, last = pcall(function() return control.get_max_inventory_index() end)
		if not ok then last = 0 end
		for index = 1, last do
			local got, inventory = pcall(control.get_inventory, index)
			if got and inventory and inventory.valid then
				inventories[#inventories + 1] = inventory
			end
		end
		if isPlayer then
			local cursor = control.cursor_stack
			if cursor then stacks[#stacks + 1] = cursor end
			local vehicle = control.driving and control.vehicle
			if vehicle and vehicle.valid then addControl(vehicle) end
		end
	end
	for __, control in ipairs(controls) do addControl(control) end
	return inventories, stacks
end

-- Unlike durability or ammo, health cannot be allocated across the newly
-- created stacks by count. Leave a damaged lot to the native inventory UI.
function this.canPool(item, quality, controls)
	if not this.canRedistribute(item, quality) then return false end
	if not prototypes.item[item].place_result then return true end
	quality = quality or "normal"
	local inventories, stacks = collect(controls)
	for _, stack in ipairs(stacks) do
		if stack.valid and matches(stack, item, quality) and (stack.health < 1 or stack.item_number or stack.item) then return false end
	end
	local id = {name=item, quality=quality}
	for _, inv in ipairs(inventories) do
		if inv.valid and inv.get_item_count(id) > 0 then
			for i = 1, #inv do
				local stack = inv[i]
				if matches(stack, item, quality) and (stack.health < 1 or stack.item_number or stack.item) then return false end
			end
		end
	end
	return true
end

local function total(item, quality, field, unit, inventories, stacks)
	local sum, lowest = 0, unit
	local function addMatching(stack)
		local head = stack[field]
		sum = sum + (stack.count - 1) * unit + head
		if head > 0 and head < lowest then lowest = head end
	end
	for __, inventory in ipairs(inventories) do
		if inventory.valid then
			for slot = 1, #inventory do
				local stack = inventory[slot]
				if matches(stack, item, quality) then addMatching(stack) end
			end
		end
	end
	for __, stack in ipairs(stacks) do
		if stack.valid and matches(stack, item, quality) then addMatching(stack) end
	end
	return sum, lowest
end

-- Takes `amount` of state from one stack, partly used items first. Returns what is left to take.
local function drainStack(stack, field, unit, amount, reserve)
	if reserve then
		-- Two one-round magazines can stay two magazines when there are two
		-- stack heads. Try those heads before consuming a whole item.
		local current = stack[field]
		local left = math.max(reserve, current - amount)
		if left < current then
			stack[field] = left
			amount = amount - (current - stack[field])
		end
		return amount
	end
	while amount > EPSILON and stack.valid_for_read do
		local current = stack[field]
		if current - amount > EPSILON then
			stack[field] = current - amount
			return 0
		end
		amount = amount - current
		if stack.count > 1 then
			stack.count = stack.count - 1
			stack[field] = unit
		else
			stack.clear()
		end
	end
	return amount
end

local function drain(item, quality, field, unit, amount, inventories, stacks, reserve)
	for __, stack in ipairs(stacks) do
		if amount <= EPSILON then return 0 end
		if stack.valid and matches(stack, item, quality) then amount = drainStack(stack, field, unit, amount, reserve) end
	end
	for __, inventory in ipairs(inventories) do
		if amount <= EPSILON then return 0 end
		if inventory.valid then
			for slot = 1, #inventory do
				local stack = inventory[slot]
				if matches(stack, item, quality) then
					amount = drainStack(stack, field, unit, amount, reserve)
					if amount <= EPSILON then return 0 end
				end
			end
		end
	end
	return amount
end

-- Starts a transfer of `item` at `quality` among `controls` (players and entities). Nil when the item has no
-- per-item state: then the transfer needs no fix.
function this.begin(item, quality, controls)
	local field = this.field(item)
	if not field then return nil end
	quality = quality or "normal"
	local unit = unitOf(prototypes.item[item], field, quality)
	if not unit or unit <= 0 then return nil end
	local inventories, stacks = collect(controls)
	local before, lowest = total(item, quality, field, unit, inventories, stacks)
	return {item = item, quality = quality, field = field, unit = unit, controls = controls,
		before = before, lowest = lowest}
end

-- Ends a transfer, counting any new ground stacks from the refund. Correct those first
-- rather than leaving a full magazine on the ground and draining unrelated player stock.
function this.finish(transfer, drainOrder, spills)
	if not transfer then return end
	local inventories, stacks = collect(transfer.controls)
	local ground
	if spills then
		for __, entity in ipairs(spills) do
			if entity.valid then
				ground = ground or {}
				ground[#ground + 1] = entity.stack
			end
		end
	end
	local after = total(transfer.item, transfer.quality, transfer.field, transfer.unit, inventories, stacks)
	if ground then after = after + total(transfer.item, transfer.quality, transfer.field, transfer.unit, {}, ground) end
	local gain = after - transfer.before
	if transfer.field == "ammo" then gain = math.floor(gain + EPSILON) end
	if gain <= EPSILON then return end
	local function reconcile(reserve)
		if ground then gain = drain(transfer.item, transfer.quality, transfer.field, transfer.unit, gain, {}, ground, reserve) end
		for __, control in ipairs(drainOrder) do
			if gain <= EPSILON then return end
			local targetInventories, targetStacks
			if type(control) == "table" and rawget(control, "inventories") then
				targetInventories, targetStacks = control.inventories, {}
			else
				targetInventories, targetStacks = collect({control})
			end
			gain = drain(transfer.item, transfer.quality, transfer.field, transfer.unit, gain, targetInventories, targetStacks, reserve)
		end
	end
	if transfer.lowest < transfer.unit then reconcile(transfer.lowest) end
	-- Fewer stacks than before may make the original number of partly used
	-- items unrepresentable. Never turn the remaining wear into free charges.
	if gain > EPSILON then reconcile(nil) end
end

return this

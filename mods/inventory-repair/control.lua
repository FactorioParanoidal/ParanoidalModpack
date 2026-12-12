local MATH_CEIL = math.ceil

local function reverse_table(t)
	local len = #t
	for i = 1,len/2 do
		t[i], t[len-i+1] = t[len-i+1], t[i]
	end
end


-- Rebuilt from the saved repair order, never by sorting tools again after a load.
local tool_ranks

local function index_tools()
	tool_ranks = nil
	local direction = settings.global["inventory-repair-order"].value
	local qualities = {}
	if direction == "ignore" then
		qualities = {"normal"}
	else
		for name in pairs(prototypes.quality) do
			if name ~= "quality-unknown" then
				table.insert(qualities, name)
			end
		end
	end
	local function quality_rank(name)
		local defect = tonumber(name:match("^ic%-defect%-(%d+)$"))
		return defect and -defect or prototypes.quality[name].level
	end
	table.sort(qualities, function(q1, q2)
		local rank1, rank2 = quality_rank(q1), quality_rank(q2)
		if rank1 ~= rank2 then return rank1 > rank2 end
		return q1 < q2
	end)


	local tools, inf_tools = {}, {}
	for name, proto in pairs(prototypes.get_item_filtered({{filter="type", type="repair-tool"}})) do
		if proto.infinite then
			table.insert(inf_tools, name)
		else
			table.insert(tools, name)
		end
	end
	table.sort(tools, function(tool1, tool2) return prototypes.item[tool1].speed > prototypes.item[tool2].speed end)
	table.sort(inf_tools, function(tool1, tool2) return prototypes.item[tool1].speed > prototypes.item[tool2].speed end)


	storage.repair_tools = {}
	for _,name in pairs(inf_tools) do
		for _,quality in pairs(qualities) do
			table.insert(storage.repair_tools, {name=name, quality=quality})
		end
	end

	if direction == "low-first" then
		reverse_table(tools)
		reverse_table(qualities)
	end

	for _,name in pairs(tools) do
		for _,quality in pairs(qualities) do
			table.insert(storage.repair_tools, {name=name, quality=quality})
		end
	end

end

-- Performs a repair on an item with a repair pack, simulating the given number of ticks
-- @param repairPack the repair pack to use in the repair
-- @param damagedItem the item to be repaired
-- @param time the number of ticks to simulate
-- @return whether a repair was actually carried out
local function repair_item(repairPack, damagedItem, place_result, time)
	local maxHealth = place_result.get_max_health(damagedItem.quality)
	local currHealth = damagedItem.health * maxHealth
	local speed = repairPack.prototype.speed * place_result.repair_speed_modifier / damagedItem.count
	if speed == 0 then return false end -- if the entity can't actually be repaired, return
	local repairAmount = time -- change in durability to the repair pack. Actual repair amount is this * speed
	
	-- if performing the repair would heal it to above full health, clamp the repairs to full health
	if maxHealth - currHealth < repairAmount * speed then
		repairAmount  = (maxHealth-currHealth) / speed
	end
	repairAmount = MATH_CEIL(repairAmount) -- use up the entire durability point for verismilitude
	
	-- if the repairs require more durability than the tool has, clamp the repairs to the tool's durability
	local remaining_durability = repairPack.prototype.infinite and 1/0 or repairPack.durability
	if remaining_durability < repairAmount then
		repairAmount = remaining_durability
	end
	repairPack.drain_durability(repairAmount)
	damagedItem.health = math.min(1, (currHealth + repairAmount*speed) / maxHealth)
	return true
end

-- Searches the inventory to find the first damaged item
-- @param inventory the Inventory to find the item in
-- @return the damaged ItemStack or nil if none are found
local function find_damaged_item(inventory)
	for i=1,#inventory do
		local stack = inventory[i]
		if stack.valid_for_read and stack.health < 1.0 then
			local place_result = stack.prototype.place_result
			if place_result and (place_result.repair_speed_modifier or 0) > 0 then
				return stack, place_result
			end
		end
	end
	return nil
end

-- Parses through the given player's inventory, finding a repair pack and a damaged item and repairing it.
-- @param player the player to check
-- @param infinite whether the item should be repaired to full health
-- @return whether or not repairs were performed
local function check_inventory_for_repairs(player, time)
	local performedRepairs = false
	local playerInventory = player.get_main_inventory()
	if playerInventory then -- spectators and ghosts don't have inventories
		if not tool_ranks then
			if not storage.repair_tools then index_tools() end
			tool_ranks = {}
			for rank, tool in ipairs(storage.repair_tools) do
				local by_quality = tool_ranks[tool.name]
				if not by_quality then by_quality = {}; tool_ranks[tool.name] = by_quality end
				by_quality[tool.quality] = rank
			end
		end
		local contents = playerInventory.get_contents()
		local first
		for _, entry in pairs(contents) do
			local by_quality = tool_ranks[entry.name]
			local rank = by_quality and by_quality[entry.quality]
			if rank and (not first or rank < first) then
				first = rank
				if first == 1 then break end
			end
		end
		if not first then return false end
		local damagedItem, place_result = find_damaged_item(playerInventory)
		if not damagedItem then return false end
		local repairPack = playerInventory.find_item_stack(storage.repair_tools[first])
		if not repairPack then
			-- Build the fallback set only on a miss, from the same contents snapshot.
			local present = {}
			for _, entry in pairs(contents) do
				local by_quality = tool_ranks[entry.name]
				local rank = by_quality and by_quality[entry.quality]
				if rank then present[rank] = true end
			end
			for rank = first + 1, #storage.repair_tools do
				if present[rank] then
					repairPack = playerInventory.find_item_stack(storage.repair_tools[rank])
					if repairPack then break end
				end
			end
		end
		if repairPack then
			if repair_item(repairPack, damagedItem, place_result, time) then
				if damagedItem.health == 1 and player.auto_sort_main_inventory then -- inventory doesn't automatically re-sort, so sort it for them
					playerInventory.sort_and_merge()
				end
				player.play_sound({path="repair-pack",position=player.position})
				performedRepairs = true
			end
		end
	end
	return performedRepairs
end

local function instant_repair(player)
	local inventory = player.get_main_inventory()
	if inventory then
		for i = 1,#inventory do
			local item_stack = inventory[i]
			if item_stack.valid_for_read then
				item_stack.health = 1
			end
		end
	end
end

local sync_tick
local function register_player(pid)
	storage.players[pid] = game.get_player(pid)
	sync_tick()
end

local function deregister_player(pid)
	storage.players[pid] = nil
end

local repair_interval
local function read_interval()
	repair_interval = settings.global["inventory-repair-interval"].value
end

local function check_all_players(event)
	if not repair_interval then read_interval() end
	local interval = repair_interval
	-- Registered with on_nth_tick(interval): every call is a due tick.
	for pid,player in pairs(storage.players) do
		if not player.valid then
			deregister_player(pid)
		elseif player.cheat_mode or player.controller_type == defines.controllers.editor then -- is the player in cheat mode or editor?
			instant_repair(player)
			deregister_player(pid)
		else
			-- attempt to repair an item and deregister the player if no repairs were performed
			if not check_inventory_for_repairs(player, interval) then
				deregister_player(pid)
			end
		end
	end
	sync_tick()
end

-- No idle callbacks. On load restore the subscription from saved work and the current interval.
local registered_interval
sync_tick = function()
	if not repair_interval then read_interval() end
	local wanted = storage.players and next(storage.players) and repair_interval or nil
	if registered_interval == wanted then return end
	if registered_interval then script.on_nth_tick(registered_interval, nil) end
	registered_interval = wanted
	if wanted then script.on_nth_tick(wanted, check_all_players) end
end

script.on_event({defines.events.on_player_joined_game,defines.events.on_player_main_inventory_changed}, function(event)
	register_player(event.player_index)
end)
script.on_event({defines.events.on_player_left_game, defines.events.on_player_removed}, function(event)
	deregister_player(event.player_index)
	sync_tick()
end)

script.on_init(function()
	index_tools()
	storage.players = {}
	sync_tick()
end)

script.on_load(sync_tick)

script.on_configuration_changed(function()
	index_tools()
	storage.players = storage.players or {}
	read_interval()
	sync_tick()
end)

script.on_event(defines.events.on_runtime_mod_setting_changed, function(event)
	if event.setting == "inventory-repair-interval" then
		read_interval()
		sync_tick()
	end
	if event.setting == "inventory-repair-order" then
		index_tools()
	end
end)
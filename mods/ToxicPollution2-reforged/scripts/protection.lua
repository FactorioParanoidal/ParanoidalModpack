-- Protection layers of a character: vehicle cabin → grid module → armor-slot item.
-- Cabin and module filter a share of the air; any worn armor-slot item then takes the rest of the harm
-- on its filter resource (toxicPollution2 behaviour): the body is not poisoned while it lasts.
-- Spends module energy and the resource, refills it with air filters, replaces a worn-out item without
-- a grid by the longest-lasting protection from the inventory.
local C = require("shared.config")
local V = require("shared.vehicles")
local M = require("scripts.model")

local P = {}

local EXHAUSTED = C.MODEL.exhausted
local GRID_FLOOR = EXHAUSTED / 2 -- items with a grid are never destroyed: the resource stops here
local REFILL_RETRY = 600 -- ticks before looking for filters again after none were found

local MODULES = {}
for _, spec in ipairs(C.MODULES) do
	MODULES[spec.name] = spec
end

-- Derived from prototypes only (identical on every peer); rebuilt after each load.
local share_cache, durability_cache = {}, {}
local refill_ready

function P.reset_caches()
	share_cache, durability_cache, refill_ready = {}, {}, nil
end

function P.armor_share(name)
	local share = share_cache[name]
	if share == nil then
		local prototype = prototypes.item[name]
		local resistance = prototype and prototype.type == "armor" and prototype.resistances
			and prototype.resistances[C.RESIST_TYPE]
		share = resistance and M.clamp(resistance.percent, 0, 1) or 0
		share_cache[name] = share
	end
	return share
end

function P.max_resource(stack)
	local quality = stack.quality
	local key = stack.name .. "/" .. quality.name
	local value = durability_cache[key]
	if value == nil then
		value = prototypes.item[stack.name].get_durability(quality) or 0
		durability_cache[key] = value
	end
	return value
end

function P.refill_available()
	if refill_ready == nil then
		refill_ready = prototypes.item[C.REFILL_ITEM] ~= nil and prototypes.item[C.REFILL_RETURN] ~= nil
	end
	return refill_ready
end

-- A table without a quality matches every quality; a string would count only normal.
local REFILL_FILTER = { name = C.REFILL_ITEM }
function P.count_filters(inventory)
	if not (inventory and P.refill_available()) then return 0 end
	return inventory.get_item_count_filtered(REFILL_FILTER)
end

local function armor_stack(character)
	local inventory = character.get_inventory(defines.inventory.character_armor)
	local stack = inventory and inventory[1]
	if stack and stack.valid_for_read then
		return stack, inventory
	end
	return nil, inventory
end

local function play(player, path)
	if player.mod_settings["tpr-sounds"].value then
		player.play_sound({ path = path })
	end
end

local function item_name(name)
	local prototype = prototypes.item[name]
	return prototype and prototype.localised_name or name
end

-- Takes one air filter of any quality and returns a used one (spilled if there is no room).
local function take_filter(character)
	local inventory = character.get_main_inventory()
	if not inventory then return false end
	for _, entry in pairs(inventory.get_contents()) do
		if entry.name == C.REFILL_ITEM and inventory.remove({ name = entry.name, quality = entry.quality, count = 1 }) > 0 then
			local used = { name = C.REFILL_RETURN, quality = entry.quality, count = 1 }
			if inventory.insert(used) == 0 then
				character.surface.spill_item_stack({ position = character.position, stack = used, force = character.force,
					allow_belts = false })
			end
			return true
		end
	end
	return false
end

-- Refill when a whole filter fits or less than a quarter is left. Disposable items are never refilled.
local function try_refill(player, character, stack, data)
	if C.DISPOSABLE[stack.name] or not P.refill_available() then return false end
	if (data.refill_retry or 0) > game.tick then return false end
	local max = P.max_resource(stack)
	local missing = max - stack.durability
	if missing < C.REFILL_AMOUNT and stack.durability > max / 4 then return false end
	if not take_filter(character) then
		data.refill_retry = game.tick + REFILL_RETRY
		return false
	end
	local added = math.min(missing, C.REFILL_AMOUNT)
	stack.durability = math.min(max, stack.durability + C.REFILL_AMOUNT)
	data.exhausted_notice = nil
	player.create_local_flying_text({ text = { "tpr-message.refill", C.REFILL_ITEM, tostring(added) },
		position = character.position, surface = character.surface, color = { 0.6, 1, 0.6 } })
	play(player, "utility/armor_insert")
	return true
end

-- Wear divisor of an item: masks wear at the base rate, everything else ARMOR_ENDURANCE times slower.
function P.endurance_factor(name)
	return C.POISON_FILTERS[name] and 1 or C.ARMOR_ENDURANCE
end

-- How long a stack protects, in "resource at zero toxin share" (comparable between items).
function P.endurance(stack)
	local share = P.armor_share(stack.name)
	local max = P.max_resource(stack)
	if max <= 0 or share >= 1 then return math.huge end
	if stack.grid and stack.durability < EXHAUSTED then return 0 end
	return (stack.durability + (stack.count - 1) * max) * P.endurance_factor(stack.name) / (1 - share)
end

-- Will something take over when the worn stack is spent (more items in the stack or a spare)?
function P.has_successor(player, character, stack)
	if stack.count > 1 then return true end
	if stack.grid then return false end
	return player.mod_settings["tpr-auto-equip"].value and P.best_protection(character) ~= nil
end

-- Best protection in the main and trash inventories: the one that lasts longest.
function P.best_protection(character)
	local best, best_score
	for _, id in ipairs({ defines.inventory.character_main, defines.inventory.character_trash }) do
		local inventory = character.get_inventory(id)
		if inventory then
			for index = 1, #inventory do
				local stack = inventory[index]
				if stack.valid_for_read and stack.type == "armor" then
					local score = P.endurance(stack)
					if score > 0 and (not best_score or score > best_score) then
						best, best_score = stack, score
					end
				end
			end
		end
	end
	return best
end

-- A spent item: the next one of the stack, else the best spare (quietly: no damage follows), else
-- a message that the protection is gone.
local function worn_out(player, character, stack, slot, left)
	local name = stack.name
	if stack.count > 1 then
		-- A single poison hit can exhaust several identical filters. Consume
		-- the remainder in constant time, including an exact item boundary.
		local maximum = P.max_resource(stack)
		if maximum > 0 then
			local spent = 1 + math.floor(-left / maximum)
			if spent < stack.count then
				stack.count = stack.count - spent
				stack.durability = math.min(maximum, maximum * spent + left)
				play(player, "utility/armor_insert")
				return
			end
		end
	end
	stack.clear()
	local spare = player.mod_settings["tpr-auto-equip"].value and P.best_protection(character)
	if spare and slot and slot[1].transfer_stack(spare) and slot[1].valid_for_read then
		play(player, "utility/armor_insert")
		return
	end
	player.print({ "tpr-message.worn-out", name, item_name(name) })
	play(player, "utility/armor_remove")
end

-- Spends `amount` of the filter resource of the worn item (smog or poison gas).
function P.spend(player, character, stack, amount, data, slot, serviced)
	if amount <= 0 or not (stack and stack.valid_for_read) then return end
	if not serviced then try_refill(player, character, stack, data) end
	local left = stack.durability - amount
	if stack.grid then
		if left < EXHAUSTED then
			left = math.max(left, GRID_FLOOR)
			if not data.exhausted_notice then
				data.exhausted_notice = true
				player.print({ "tpr-message.exhausted", stack.name, item_name(stack.name) })
				play(player, "utility/armor_remove")
			end
		end
		stack.durability = left
		return
	end
	if left > 0 then
		stack.durability = left
		return
	end
	worn_out(player, character, stack, slot, left)
end

function P.armor_slot(character)
	return armor_stack(character)
end

-- The grid charges equipment from generation, but does not transfer charge between
-- batteries. Only ordinary batteries may supply breathing; each module keeps its reserve.
local function draw_batteries(items, seconds, demand, apply)
	local supplied = 0
	for _, battery in pairs(items) do
		if battery.type == "battery-equipment" and not MODULES[battery.name] and battery.energy > 0 then
			local source = battery.prototype.electric_energy_source_prototype
			if source then
				-- The quality-specific output limit is in joules per tick.
				local limit = source.get_output_flow_limit(battery.quality) * 60 * seconds
				local draw = math.min(demand - supplied, battery.energy, limit)
				if apply and draw > 0 then battery.energy = battery.energy - draw end
				supplied = supplied + draw
				if supplied >= demand then break end
			end
		end
	end
	return supplied
end

-- Evaluates the layers for `pollution` and, when `apply`, spends module energy and resource.
-- Returns a state table for the model, the HUD and the alerts.
function P.evaluate(player, character, data, pollution, tolerance, level, seconds, apply, detail)
	local state = { pollution = pollution, tolerance = tolerance, level = level }

	local vehicle = character.vehicle
	local vehicle_share = vehicle and V.filtration(vehicle.type, vehicle.name) or 0
	if vehicle_share > 0 then
		state.vehicle = { name = vehicle.name, share = vehicle_share }
	end
	local reaching = pollution * (1 - vehicle_share)

	local stack, slot = armor_stack(character)
	-- Exhausted grid armor has no wear, so it cannot reach spend's ordinary refill path.
	-- Service once in the mutating update, even in clean air; observation never refills.
	local serviced = false
	if apply and stack and stack.grid and P.max_resource(stack) > 0 and stack.durability < EXHAUSTED then
		serviced = true
		try_refill(player, character, stack, data)
	end
	local module_share = 0
	local grid = stack and stack.grid
	if grid then
		local items = grid.equipment
		local best, spec, effectiveness, shared
		for _, equipment in pairs(items) do
			local candidate = MODULES[equipment.name]
			if candidate then
				local share = candidate.filtration
				if reaching > tolerance then
					local need = candidate.power * seconds
					if equipment.energy < need then
						-- Compare candidates against the same unspent battery budget.
						shared = shared or draw_batteries(items, seconds, math.huge, false)
						share = share * math.min(1, (equipment.energy + shared) / need)
					end
				end
				if not spec or share > effectiveness or
					(share == effectiveness and candidate.filtration > spec.filtration) then
					best, spec, effectiveness = equipment, candidate, share
				end
			end
		end
		if best then
			local module = { name = spec.name, share = spec.filtration, status = "standby" }
			if reaching > tolerance then
				local need = spec.power * seconds
				local part = effectiveness / spec.filtration
				if apply then
					local supplied = draw_batteries(items, seconds, need, true)
					if supplied < need then best.energy = math.max(0, best.energy - (need - supplied)) end
				end
				module.share = effectiveness
				module.status = part >= 1 and "working" or (part > 0 and "low" or "empty")
			end
			module_share = module.share
			state.module = module
		end
	end
	reaching = reaching * (1 - module_share)

	state.reaching = reaching
	local protecting = false
	if stack then
		local share = P.armor_share(stack.name)
		local max = P.max_resource(stack)
		if max <= 0 then
			-- Without a resource (an infinite armor added after data-final-fixes): protects, never wears.
			protecting = true
			state.armor = { name = stack.name, quality = stack.quality.name, share = share, exhausted = false, infinite = true, wear = 0,
				resource = 1, max = 1, disposable = true }
		else
			local exhausted = stack.grid ~= nil and stack.durability < EXHAUSTED
			protecting = not exhausted
			local wear = protecting and M.wear(reaching, tolerance, share, level) / P.endurance_factor(stack.name) or 0
			state.armor = {
				name = stack.name, quality = stack.quality.name, share = share, exhausted = exhausted, wear = wear,
				resource = stack.durability, max = max, disposable = C.DISPOSABLE[stack.name] or false,
			}
			if apply and wear > 0 then
				P.spend(player, character, stack, wear * seconds, data, slot, serviced)
				local now = stack.valid_for_read and stack or nil
				local armor = state.armor
				if not now then
					armor.resource, armor.lost = 0, true
					protecting = false
				elseif now.name ~= armor.name or now.quality.name ~= armor.quality then
					-- Worn out and replaced by a spare (possibly the same name, another quality).
					armor.name, armor.share, armor.replaced = now.name, P.armor_share(now.name), true
					armor.quality = now.quality.name
					armor.wear = 0 -- the old item's wear is not an estimate for its replacement
					armor.max = P.max_resource(now)
					armor.infinite = armor.max <= 0
					armor.resource = armor.max > 0 and now.durability or 1
					armor.disposable = C.DISPOSABLE[now.name] or armor.max <= 0
					armor.exhausted = now.grid ~= nil and armor.max > 0 and now.durability < EXHAUSTED
					protecting = not armor.exhausted
				else
					armor.resource = now.durability
					armor.exhausted = now.grid ~= nil and now.durability < EXHAUSTED
					protecting = not armor.exhausted
				end
			end
			-- The last protection running out: checked only near the end (inventory scan).
			local armor = state.armor
			if detail ~= "compact" and protecting and armor.max > 0 and stack.valid_for_read and armor.wear > 0 then
				local lasts = armor.resource / armor.wear
				if armor.resource / armor.max <= C.LAST_SHARE or lasts < C.LAST_SECONDS * 3 then
					armor.successor = P.has_successor(player, character, stack)
				end
			end
		end
	end

	state.protected = protecting
	-- While protected the body breathes nothing harmful: intoxication falls as in clean air.
	state.inhaled = protecting and 0 or reaching
	state.filtration = M.total_filtration({ vehicle_share, module_share })
	-- The compact API never reports spares. In harmless air only an existing
	-- alert can need a description (see Alerts.detect / lasting / update).
	if detail ~= "compact" and (detail ~= "tick" or data.alert or reaching > tolerance)
		and state.armor and not state.armor.disposable then
		state.filters = P.count_filters(character.get_main_inventory())
	end
	return state
end

return P

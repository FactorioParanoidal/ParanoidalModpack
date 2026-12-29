-- Once per second per connected player with a character: protection → intoxication → damage → alert.
-- Players are spread over 6 slots of 10 ticks.
local C = require("shared.config")
local M = require("scripts.model")
local Protection = require("scripts.protection")
local Zones = require("scripts.zones")
local Research = require("scripts.research")
local Alerts = require("scripts.alerts")

local U = {}

U.INTERVAL = 10
U.SLOTS = 6 -- INTERVAL × SLOTS = 60 ticks: every player once per second
local SECONDS = U.INTERVAL * U.SLOTS / 60

local base_tolerance = settings.startup["tpr-tolerance"].value

function U.inventory_changed(index)
	local data = storage.players[index]
	if data then data.refill_retry = nil end
end

-- Read current protection without advancing intoxication, wearing armor or spending module energy.
function U.report(player, index)
	local character = player and player.character
	if not (character and character.valid) then return nil end
	local data = storage.players[index or player.index] or { x = 0 }
	local state, _, surface, position, pollutant = U.evaluate(player, data, false)
	state.damage = M.damage(data.x, character.max_health, state.inhaled, state.tolerance)
	-- Only the remote reader requests the sample metadata; /toxic prints the same description.
	if index then
		position = position or character.position
		local vehicle = character.vehicle
		state.schema_version, state.availability = 1, "ok"
		state.sample_tick, state.interval_ticks = game.tick, U.INTERVAL * U.SLOTS
		state.player_index, state.character_unit_number = index, character.unit_number
		state.surface_index, state.pollutant = surface.index, pollutant and pollutant.name
		state.chunk_x, state.chunk_y = math.floor(position.x / 32), math.floor(position.y / 32)
		state.force_index = player.force.index
		state.vehicle_unit_number = vehicle and vehicle.unit_number
		state.intoxication = data.x
	end
	state.description = Alerts.describe(state, data.x)
	return state
end

function U.get_status(index)
	return U.report(game.get_player(index), index)
		or { schema_version = 1, availability = "no_character", player_index = index }
end

function U.data(index)
	local data = storage.players[index]
	if not data then
		data = { x = 0 }
		storage.players[index] = data
	end
	return data
end

local function killed(player, data)
	storage.kills[player.index] = (storage.kills[player.index] or 0) + 1
	data.x = 0
	Alerts.reset(player, data)
	local name = player.name
	player.force.print(name ~= "" and { "tpr-message.killed", name } or { "tpr-message.killed-anonymous" })
end

-- Full evaluation; `apply` = false only reads (status command, remote).
function U.evaluate(player, data, apply, detail)
	local character = player.character
	local surface = character.surface
	local pollutant = surface.pollutant_type
	local position = pollutant and character.position
	local pollution = pollutant and surface.get_pollution(position) or 0
	local level = Research.level(player.force)
	local tolerance = M.tolerance(base_tolerance, level)
	local state = Protection.evaluate(player, character, data, pollution, tolerance, level, SECONDS, apply, detail)
	state.zone = false
	if state.inhaled <= tolerance and data.x > 0 then
		-- A consuming update can trigger inventory callbacks. Never reuse a pre-write location there.
		if apply then
			state.zone = Zones.near_clean_air(character.surface, character.position)
		elseif pollutant then
			state.zone = Zones.near_clean_air(surface, position, pollutant)
		end
	end
	state.rate = M.rate(state.inhaled, tolerance, state.zone)
	state.damage = 0
	return state, character, surface, position, pollutant
end

function U.update(player)
	local data = U.data(player.index)
	local character = player.character
	-- The dose is player state (including the public setter); alerts, sounds
	-- and inventory backoff belong to the body which actually wore protection.
	if data.body ~= character then
		if data.body or data.alert then Alerts.reset(player, data) end
		data.body, data.refill_retry, data.exhausted_notice = character, nil, nil
	end
	if not (character and character.valid) then return end
	local state = U.evaluate(player, data, true, "tick")
	if not (character.valid and player.valid and player.character == character) then return end
	data.x = M.step(data.x, state.rate, SECONDS)
	state.damage = M.damage(data.x, character.max_health, state.inhaled, state.tolerance)
	if state.damage > 0 then
		character.damage(state.damage * SECONDS, "neutral", C.DAMAGE_TYPE)
		if not player.valid then return end
		if not character.valid then
			if not player.character then killed(player, data) end
			return
		end
		if player.character ~= character then return end
	end
	Alerts.update(player, character, data, state, data.x)
end

function U.tick(tick)
	local slot = math.floor(tick / U.INTERVAL) % U.SLOTS
	for _, player in pairs(game.connected_players) do
		if player.index % U.SLOTS == slot then
			U.update(player)
		end
	end
end

function U.on_died(player)
	local data = U.data(player.index)
	data.x = 0
	Alerts.reset(player, data)
	data.body, data.refill_retry, data.exhausted_notice = nil, nil, nil
end

function U.on_respawned(player)
	if not player.mod_settings["tpr-respawn-respirator"].value then return end
	local character = player.character
	if not (character and character.valid) then return end
	local stack, slot = Protection.armor_slot(character)
	if not stack and slot and slot.insert({ name = C.RESPIRATOR, count = 1 }) > 0 then return end
	local main = character.get_main_inventory()
	if main then main.insert({ name = C.RESPIRATOR, count = 1 }) end
end

-- Poison clouds: a mask resists 90 % and pays for it with its filter resource.
function U.on_poison(event)
	local character = event.entity
	if not (character and character.valid) then return end
	local player = character.player
	if not player then return end
	local stack, slot = Protection.armor_slot(character)
	if not (stack and C.POISON_FILTERS[stack.name]) then return end
	local absorbed = event.original_damage_amount * C.POISON_SHARE
	if absorbed > 0 then
		Protection.spend(player, character, stack, absorbed, U.data(player.index), slot)
	end
end

return U

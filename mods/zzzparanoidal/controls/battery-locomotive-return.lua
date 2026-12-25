-- Возврат аккумулятора BatteryElectricTrain при разборке локомотивов, которые сам BET не знает.
-- BET (control.lua) возвращает недоразряженный аккумулятор только для "bet-locomotive". У других
-- локомотивов на топливе "bet-fuel-battery" (bet-locomotive-mu от MultipleUnitTrainControl-reforged,
-- hiend_loco и его MU-копия) горящий аккумулятор исчезал целиком. Здесь вместо него
-- возвращается пустой аккумулятор (остаток заряда не сохраняется — как в BET).
-- Подробности — tweaks/entity/BATTERY-ELECTRIC-TRAIN-FIXES.md.
local M = {}
local recover

local OWN_LOCOMOTIVE = "bet-locomotive" -- обрабатывает сам BET
local RETURN_SETTING = "bet-return-partial-batteries" -- runtime-настройка BET

-- Владельца события определяет имя локомотива. Решение о возврате принимает
-- BET по горящему предмету, без повторного обхода прототипов и категорий.

local function return_enabled()
	local setting = settings.global[RETURN_SETTING]
	return setting == nil or setting.value == true
end

local function return_battery(event)
	local entity = event.entity
	if not (entity and entity.valid and entity.type == "locomotive") or entity.name == OWN_LOCOMOTIVE then return end
	if not return_enabled() then return end
	-- Общий обработчик BET сам отличает другое топливо от повреждённой пары.
	local issue, fuel = recover(event)
	if not issue then return end
	log("zzzparanoidal: battery return " .. issue .. ": " .. fuel .. " from " .. entity.name)
	local recipient = event.player_index and game.get_player(event.player_index) or entity.force
	recipient.print({"bet-notice." .. issue})
end

-- Сохраняем возможные ранние обработчики zzz, как остальные модули controls/.
local function on(event, callback)
	local previous = script.get_event_handler(event)
	script.on_event(event, function(e)
		if previous then previous(e) end
		callback(e)
	end)
	if not previous then
		script.set_event_filter(event, { { filter = "type", type = "locomotive" } })
	end
end

function M.install()
	if not script.active_mods["BatteryElectricTrain"] then return end
	recover = require("__BatteryElectricTrain__.battery-return")
	on(defines.events.on_player_mined_entity, return_battery)
	on(defines.events.on_robot_mined_entity, return_battery)
	on(defines.events.on_space_platform_mined_entity, return_battery)
end

return M

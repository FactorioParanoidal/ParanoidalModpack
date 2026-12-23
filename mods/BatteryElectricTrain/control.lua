require("names")

local return_battery = require("battery-return")

local function on_loc_remove(event)
	local issue, fuel = return_battery(event)
	if not issue then return end
	log("BatteryElectricTrain: " .. issue .. ": " .. fuel)
	local recipient = event.player_index and game.get_player(event.player_index) or event.entity.force
	recipient.print({"bet-notice." .. issue})
end


local function maybe_install_locomotive_handler()
	local function install_handler(event_id, h)
		if h then
			script.on_event(event_id, h, {{filter = "name", name = name_locomotive}})
		else
			script.on_event(event_id, nil, nil)
		end
	end

	local handler = settings.global[setting_return_partial_batteries].value and on_loc_remove

	install_handler(defines.events.on_player_mined_entity, handler)
	install_handler(defines.events.on_robot_mined_entity, handler)
	install_handler(defines.events.on_space_platform_mined_entity, handler)
end


local function on_initload()
	script.on_event(defines.events.on_runtime_mod_setting_changed, function(event)
		if event.setting == setting_return_partial_batteries then
			maybe_install_locomotive_handler()
		end
	end)

	maybe_install_locomotive_handler()
end

script.on_init(on_initload)
script.on_load(on_initload)
script.on_configuration_changed(maybe_install_locomotive_handler)



------------------------------------------------------------------------------------
--                    FIND LOCAL VARIABLES THAT ARE USED GLOBALLY                 --
--                              (Thanks to eradicator!)                           --
------------------------------------------------------------------------------------
setmetatable(_ENV,{
  __newindex=function (self,key,value) --locked_global_write
    error('\n\n[ER Global Lock] Запрещена *запись* глобальной переменной:\n'
      .. serpent.line{key=key or '<nil>',value=value or '<nil>'}..'\n')
    end,
  __index   =function (self,key) --locked_global_read
    error('\n\n[ER Global Lock] Запрещено *чтение* глобальной переменной:\n'
      .. serpent.line{key=key or '<nil>'}..'\n')
    end ,
  })

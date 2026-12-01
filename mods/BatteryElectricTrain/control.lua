require("names")

local function player_print(player_index, msg)
	local printer = (player_index and game.get_player(player_index)) or game
	printer.print(msg)
end


local function on_loc_remove(event)
	-- Only successful mining has a result buffer. A mark or a failed mining
	-- attempt must not consume the active battery.
	local entity = event.entity
	local burner = entity.valid and entity.burner
	local burning = burner and burner.currently_burning

	if not burning then
		return
	end

	local fuel = burning.name.name:match("^(.+)-full$")

	if not fuel then
		log("BatteryElectricTrain: неожиданный тип топлива: " .. burning.name.name)
		player_print(event.player_index, {"bet-notice.unknown-fuel"})
		return
	end

	if event.buffer.insert({name=fuel.."-empty", quality=burning.quality}) == 1 then
		burner.currently_burning = nil
	else
		player_print(event.player_index, {"bet-notice.full"})
	end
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

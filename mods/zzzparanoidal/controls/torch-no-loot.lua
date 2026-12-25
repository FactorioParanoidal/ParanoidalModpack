-- Разобранный факел пропадает целиком: ни дерева, ни оставшегося в нём угля.
-- Иначе бракованный факел (ручной крафт) в 2.0 отдавал бракованное дерево.
local on = require("controls.entity-events").on

local function clear(event)
	local entity, buffer = event.entity, event.buffer
	if entity and entity.valid and entity.name == "torch" and buffer and buffer.valid then buffer.clear() end
end

if prototypes.entity.torch then
	local filters = {{filter = "name", name = "torch"}}
	on(defines.events.on_player_mined_entity, clear, filters)
	on(defines.events.on_robot_mined_entity, clear, filters)
end

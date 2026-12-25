-- All writers only change tags, never the blueprint layout. Resolve the same
-- writable target and materialise the lazy entity mapping once per selection.
local writers = {}

local function stack_blueprint(stack)
	if stack and stack.valid and stack.valid_for_read and stack.is_blueprint and stack.is_blueprint_setup() then
		return stack
	end
end

local function target(event)
	local record = event.record
	if record and record.valid and record.type == "blueprint" and record.is_blueprint_setup() then return record end
	local stack = stack_blueprint(event.stack)
	if stack then return stack end
	-- Ctrl+C/X may expose only the temporary blueprint in the player's cursor.
	local player = event.player_index and game.get_player(event.player_index)
	if player then return stack_blueprint(player.blueprint_to_setup) or stack_blueprint(player.cursor_stack) end
end

local function setup(event)
	local blueprint = target(event)
	if not blueprint then return end
	for index, entity in pairs(event.mapping.get()) do
		if entity.valid then
			for _, write in ipairs(writers) do write(blueprint, index, entity) end
		end
	end
end

return function(on, write)
	if not writers[1] then on(defines.events.on_player_setup_blueprint, setup) end
	writers[#writers + 1] = write
end

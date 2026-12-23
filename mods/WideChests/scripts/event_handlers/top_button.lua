-- Paranoidal: кнопка объединителя на верхней панели. Саму кнопку создаёт и оформляет GUI_Unifyer
-- (mod_gui, имя MergingChests.top_button_name), здесь только нажатие: как ярлык, но не нужно
-- включать его на панели быстрого доступа. Повторное нажатие с объединителем в руке убирает его.

--- @param event EventData.on_gui_click
local function on_gui_click(event)
	local element = event.element
	if not (element and element.valid and element.name == MergingChests.top_button_name
		and element.get_mod() == 'GUI_Unifyer') then
		return
	end

	local player = game.get_player(event.player_index)
	if not player then
		return
	end

	local cursor = player.cursor_stack
	if cursor and cursor.valid_for_read and cursor.name == MergingChests.merge_selection_tool_name then
		player.clear_cursor()
		return
	end

	if not MergingChests.can_use_tool(player) or not player.clear_cursor() or not player.valid then return end
	-- Clearing can change the controller or let another mod supply a different cursor.
	cursor = player.cursor_stack
	if not cursor or cursor.valid_for_read or player.cursor_record or player.cursor_ghost then return end
	if not cursor.set_stack({ name = MergingChests.merge_selection_tool_name, count = 1 }) then
		MergingChests.notify(player, 'cursor-unavailable')
	end
end

script.on_event(defines.events.on_gui_click, on_gui_click)

-- Shared anatomy only: no storage operations or game-time observations.
local M = {revision=5, width=384, action_height=40, action_gap=8}
M.action_width = (M.width-M.action_gap)/2
local L = "pds-interface."

function M.body(root)
	return root.content.details.pds_dock.body
end

function M.current(root)
	return root.tags.layout == M.revision and root.content ~= nil
end

local function label(parent, name, caption, width)
	local out = parent.add{type="label", name=name, caption=caption}
	out.style.width, out.style.single_line = width or M.width, false
	return out
end
M.label = label

local function bounds(player)
	return math.floor(player.display_resolution.width/player.display_scale),
		math.max(160, math.min(760, math.floor(player.display_resolution.height/player.display_scale)-100))
end

local function geometry(player, tags, inventory)
	local available = bounds(player)
	local wide = available >= 820
	local show = inventory and inventory.valid and (tags.inventory_open == true or tags.inventory_open == nil and wide)
	return wide, show, show and wide and 800 or math.max(160,math.min(436,available-16))
end

function M.needs_reflow(player, root)
	if not M.current(root) then return true end
	local tags = root.tags
	local inv = tags.screen and not tags.fluid and player.get_main_inventory() or nil
	local wide, _, width = geometry(player,tags,inv)
	return tags.width ~= width or tags.stacked ~= not wide or root.header.pds_inventory_toggle.visible ~= (inv ~= nil and inv.valid)
end

function M.fit(player, root)
	local _, height = bounds(player)
	local bag = root.content.player_bag
	local inventory_height = root.tags.stacked and math.min(160,math.floor(height/3)) or math.min(480,height-40)
	if bag then bag.slots.style.maximal_height = inventory_height end
	root.content.details.pds_dock.style.maximal_height = height - (bag and root.tags.stacked and inventory_height+48 or 0)
	-- GUI locations are pixels; style sizes are layout units. Never recenter a live view.
	if root.tags.screen and root.location then
		local scale, resolution = player.display_scale, player.display_resolution
		local p = root.location
		local width = root.tags.width
		root.location = {math.max(0, math.min(p.x, resolution.width-width*scale)),
			math.max(0, math.min(p.y, resolution.height-(height+80)*scale))}
	end
end

function M.build(player, root, entity, fluid)
	local tags = root.tags
	local inventory = not fluid and tags.screen and player.get_main_inventory() or nil
	local wide, show_inventory, width = geometry(player,tags,inventory)
	if tags.inventory_open == nil then tags.inventory_open = wide end
	tags.layout, tags.width, tags.stacked = M.revision, width, not wide
	local details_width = math.min(412,width-24)
	local dock_width = details_width-16
	local horizontal_scroll = dock_width < 396 and "auto" or "never"
	root.tags = tags
	root.clear()
	root.caption = ""
	root.style = "frame"
	root.style.width = tags.width
	root.style.vertically_stretchable = false

	local header = root.add{type="flow", name="header", direction="horizontal"}
	header.style.vertical_align, header.style.horizontal_spacing = "center", 8
	local title = label(header, "title", entity.localised_name, tags.width-132)
	title.style.font = "heading-2"
	local drag = header.add{type="empty-widget", style=tags.screen and "draggable_space_header" or "empty_widget"}
	drag.style.horizontally_stretchable, drag.style.height, drag.style.minimal_width = true, 24, 4
	if tags.screen then title.drag_target, drag.drag_target = root, root end
	local bag = header.add{type="sprite-button", name="pds_inventory_toggle", style="frame_action_button",
		sprite="utility/character_inventory_slots_bonus_modifier_icon", tooltip={L.."inventory"}, toggled=show_inventory == true,
		mouse_button_filter={"left"}}
	bag.visible = inventory ~= nil and inventory.valid
	header.add{type="sprite-button", name="pds_quantum_toggle", style="frame_action_button",
		sprite="utility/side_menu_production_icon", mouse_button_filter={"left"}}
	header.add{type="sprite-button", name="pds_close", style="frame_action_button", sprite="utility/close",
		tooltip={L.."close"}, mouse_button_filter={"left"}}

	local content = root.add{type="flow", name="content", direction=wide and "horizontal" or "vertical"}
	if wide then content.style.horizontal_spacing=12 else content.style.vertical_spacing=8 end
	if show_inventory then
		local pane = content.add{type="frame", name="player_bag", direction="vertical", style="inside_shallow_frame_with_padding"}
		pane.style.width, pane.style.padding = wide and 352 or details_width, 8
		pane.add{type="label", caption={L.."inventory"}, style="heading_2_label"}
		local scroll = pane.add{type="scroll-pane", name="slots", style="naked_scroll_pane", horizontal_scroll_policy="never", vertical_scroll_policy="auto"}
		scroll.style.padding = 0
		local columns = wide and 8 or math.max(1,math.min(9,math.floor((dock_width-12)/42)))
		local grid = scroll.add{type="inventory", name="player_inventory", slots_per_row=columns,
			handle_cursor_transfer=true, handle_cursor_split=true, handle_open_item=true, handle_open_mod_item=true,
			handle_send_stack_to_trash=true, handle_send_stacks_to_trash=true}
		grid.inventory = inventory
	end
	local details = content.add{type="frame", name="details", direction="vertical", style="inside_shallow_frame_with_padding"}
	details.style.width, details.style.padding = details_width, 8
	local dock = details.add{type="scroll-pane", name="pds_dock", style="naked_scroll_pane", horizontal_scroll_policy=horizontal_scroll, vertical_scroll_policy="auto"}
	dock.style.width, dock.style.padding = dock_width, 0
	local body = dock.add{type="flow", name="body", direction="vertical"}
	body.style.width, body.style.vertical_spacing = M.width, 8

	local stock = body.add{type="flow", name="storage_flow", direction="horizontal"}
	stock.style.vertical_align, stock.style.horizontal_spacing = "center", 8
	stock.add{type="sprite-button", name="content_sprite", style="transparent_slot"}.style.size = 40
	label(stock,"current_storage",nil,M.width-48)
	local status = body.add{type="flow", name="status_flow", direction="horizontal"}
	status.style.vertical_align, status.style.horizontal_spacing = "center", 4
	status.add{type="sprite", name="status_sprite", resize_to_sprite=false}.style.size = 16
	label(status,"status_text",nil,M.width-20)
	local power = body.add{type="flow", name="electric_flow", direction="vertical"}
	power.style.vertical_spacing = 2
	label(power,"consumption").style.font = "default-small"
	power.add{type="progressbar", name="electricity", style="electric_satisfaction_progressbar"}.style.width = M.width
	M.fit(player,root)
	return body
end

return M

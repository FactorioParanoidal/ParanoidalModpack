


--[[ Título e Botão Fechar
    local title_bar = frame.add{type = "flow", direction = "horizontal"}
    title_bar.add{type = "label", caption = "Mission Cargo Log", style = "frame_title"}
    local spacer = title_bar.add{type = "empty-widget"}
    spacer.style.horizontally_stretchable = true
    title_bar.add{type = "sprite-button", name = "close_mule_central", sprite = "utility/close", style = "frame_action_button"}
]]
function add_gui_frame_title_and_close_bt(frame,caption,trd_but,search_text)
  if not (frame and frame.valid and frame.get_mod() == script.mod_name) then return end
  local title_table = frame.title_table
  if title_table then
    if title_table.get_mod() ~= script.mod_name then return end
    if title_table.title_frame then
      title_table.title_frame.caption = caption
      return title_table
    end
    title_table.destroy()
  end
  do
    local c=2
    if trd_but then c=c+1 end
    if search_text then c=c+1 end

    title_table = frame.add{type="table", name="title_table", column_count=c, draw_horizontal_lines=false}
    title_table.style.horizontally_stretchable = true
    title_table.style.column_alignments[1] = "left"
    for x=2,c do title_table.style.column_alignments[x] = "right" end
    local title_frame = title_table.add{type="frame", name="title_frame",  caption = caption, style="ic_title_frame"}
    title_frame.ignored_by_interaction = true
    if search_text then 
      local tf = title_table.add(search_text) 
      tf.style.width = 100
      end
    if trd_but then title_table.add(trd_but) end
    title_table.add{type = "sprite-button", name='bt_destroy_my_2parent', style = "frame_action_button", sprite = "utility/close", tooltip={"gui.close"}}
    if frame.parent==game.players[frame.player_index].gui.screen then
      frame.auto_center = true 
      title_table.drag_target = frame
      title_frame.drag_target = frame
      end
    end
  return title_table
  end

function add_gui(parent,element,destroy,style)
    if not (parent and parent.valid) then return end
    local E = element.name and parent[element.name]
    if E and E.get_mod() ~= script.mod_name then return end
    if destroy and E then E.destroy() E=nil end
    if not E then E=parent.add(element) end
    if style then for s=1,#style do E.style[style[s][1]]=style[s][2] end end
    return E
    end


-- Message Board
function create_message_board_gui_for_player(player,title,sprite,subtitle,message_table,tab_size)
  if not (player and player.valid) then return end
  local gui = player.gui.center
  local frame = add_gui (gui,{type = "frame", name = "tc_frame_message_board", caption =title, direction = "vertical"},true)
  if not frame then return end
  local scale, resolution = player.display_scale, player.display_resolution
  local width = math.max(260, math.floor(resolution.width / scale) - 96)
  if sprite or subtitle then
    local tab_0 = frame.add{type = "table", column_count = 2} 
    if sprite then tab_0.add{type="sprite", sprite = sprite} end
    if subtitle then add_gui (tab_0, {type = "label", name='subtitle' , caption =subtitle},nil,{{'font',"default-large-bold"},{'font_color', colors.yellow}}) end
    end
    
  local columns = math.max(1, math.floor(tab_size or 1))
  local pane = frame.add{type = "scroll-pane", horizontal_scroll_policy = "auto", vertical_scroll_policy = "auto"}
  pane.style.maximal_width = width
  pane.style.maximal_height = math.max(96, math.floor(resolution.height / scale) - 250)
  local rows = pane.add{type = "table", column_count = columns}
  local cell_width = math.max(132, math.floor((width - 32) / columns) - 8)
  for t = 1, #message_table do
    local label = rows.add{type = "label", caption = message_table[t]}
    label.style.single_line = false
    label.style.maximal_width = cell_width
  end
  -- Keep the button directly under the frame: callers resolve its parent.
  frame.add{name="bt_destroy_my_parent", type="button", style = "back_button", caption={"gui.close"}}
  end

  function create_message_board_gui_for_force(force,title,sprite,subtitle,message_table,tab_size)
  for _,player in pairs (force.connected_players) do
    create_message_board_gui_for_player(player,title,sprite,subtitle,message_table,tab_size)
    end
  end




function find_gui_element_recursive(element, name)
    if not (element and element.valid) then return end
    if element.name == name then return element end
    for _, child in pairs(element.children) do
        local found = find_gui_element_recursive(child, name)
        if found then return found end
    end
    return nil
end

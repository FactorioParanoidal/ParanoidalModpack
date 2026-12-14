require "util"
require "__mferrari_lib__/mf_lib"
require "__mferrari_lib__/speech-bubbles"
local format_number = util.format_number


local inputs = 
	{
	"hs_hologram_image",
	"hs_signal",
	"hs_logistic",
	"hs_production_m",
	"hs_consumption_m",
	"hs_research",
	"hs_rockets",
	"hs_players",
	"hs_enemy_evolution",
	"hs_kill_count",
--	"hs_wind_speed",
	"hs_timers",
	"hs_pollution",
	"hs_charge"	
	}

local sub_inputs =  {
 ['hs_research'] = 		{'hs_research_progress','hs_research_time_remaining'},
 ['hs_timers']   =		{'hs_total_time','hs_day_time','hs_time_from_last_death'},
 ['hs_rockets'] = 		{"hs_rockets_launched","hs_item_launched", "hs_item_launched_here"},
 ['hs_production_m'] =  {"hs_production","hs_production_f","hs_production_p","hs_production_ratio","hs_production_ratio_f"},  --hs_production_p= power
 ['hs_consumption_m'] = {"hs_consumption","hs_consumption_f","hs_consumption_p"}, 
 ['hs_players'] =		{"hs_player_casualties","hs_connected_players"}, 
 ['hs_warpdrive'] = 	{"hs_wdm_warping_in","hs_wdm_time_on_planet", "hs_native_evolution", "hs_planet_image"},
 }

local cb_opts = {'[img=utility/time_editor_icon]05 s','[img=utility/time_editor_icon]01 m','[img=utility/time_editor_icon]10 m','[img=utility/time_editor_icon]01 h','[img=utility/time_editor_icon]15 h','[img=infinity]'}
 
local sub_options = {
 ['hs_production_ratio'] = {type = "drop-down", options=cb_opts }, 
 ['hs_production_ratio_f'] = {type = "drop-down", options=cb_opts}, 
 }

	

local pk_item_list =   {"hs_logistic","hs_production","hs_consumption","hs_item_launched","hs_item_launched_here","hs_production_ratio"}
local pk_fluid_list =  {"hs_production_f","hs_consumption_f","hs_production_ratio_f"}
local pk_entity_list = {"hs_kill_count"}
local pk_signal_list = {"hs_hologram_image","hs_signal"}



function setup_mod_vars() 
storage.entity_speech = storage.entity_speech or {}
storage.signs = storage.signs or {}
storage.players = storage.players or {} -- to control opened guis
storage.last_death_tick = storage.last_death_tick or 0
storage.force_research = storage.force_research or {}

storage.inputs = table.deepcopy(inputs)
storage.sub_inputs = table.deepcopy(sub_inputs)
--[[storage.signs[1] = {entity =
                   text=
				   icon = 
				   add_tag=
				   maptag=}]]
--[[if script.active_mods['shield-projector'] then 
	storage.animation = 'hs_hologram_animated'
	else]]
storage.animation = 'hs_hologram'
	--end
if script.active_mods['WindSpeedChanging']  or script.active_mods['nullius'] or script.active_mods['windturbines-redux']  then add_list(storage.inputs, "hs_wind_speed") end
if script.active_mods['Warp-Drive-Machine'] then add_list(storage.inputs, "hs_warpdrive") add_list(storage.inputs, "hs_wind_speed") end


storage.item_elem_type="item"
if script.active_mods['quality'] then storage.item_elem_type="item-with-quality" end

storage.SA_items_launched = storage.SA_items_launched or {}

--[[
storage.quality_opts = {}
if script.active_mods['quality'] then
for name, proto in pairs (prototypes.quality) do
	storage.quality_opts[name] = {"quality-name."..name}
	end
	end
]]
end




function on_init()
setup_mod_vars()
if game and game.forces.player.technologies['optics'] and game.forces.player.technologies['optics'].researched and (not game.forces.player.recipes['hs_holo_sign'].enabled) then 
	game.forces.player.recipes['hs_holo_sign'].enabled=true
	end
end

function on_configuration_changed()
setup_mod_vars()
ValidateAllSigns()
end
script.on_init(on_init)
script.on_configuration_changed(on_configuration_changed)



--[[
function ReadRunTimeSettings(event)
storage.opt_animation = settings.global["hs-opt-animation"].value
ValidateAnimations()
end
script.on_event(defines.events.on_runtime_mod_setting_changed, ReadRunTimeSettings)
]]
--

function translate_element_icon(element_icon, make_it_a_tag)
	if element_icon then
		local icon
		local name 
		local typ   
	if element_icon.type and element_icon.type=='virtual' then 
			name=element_icon.name
			typ="virtual"
			icon ='virtual-signal/'..element_icon.name 
		elseif element_icon.type then 
			name=element_icon.name
			typ=element_icon.type
			icon =element_icon.type..'/'..element_icon.name 
		elseif element_icon.name then
			name=element_icon.name
			typ="item"			
			icon ='item/'..element_icon.name
		else
			name=element_icon
			typ="item"				
			icon ='item/'..element_icon
		end
	if make_it_a_tag then 
		return {type=typ,name=name, quality=element_icon.quality}
		else return icon
		end
	end
	end




function ValidateAnimations()
for UN, Sign_Data in pairs (storage.signs) do
	local animation = Sign_Data.animation
	local entity    = Sign_Data.entity
	--if animation and animation.valid and (not storage.opt_animation) then animation.destroy() Sign_Data.animation=nil end
	if not (animation and animation.valid) then --storage.opt_animation
		--[[if storage.animation == 'hs_hologram_animated' then
			animation = rendering.draw_animation {
					animation = 'hs_hologram_animated',
					x_scale=0.07,y_scale=0.35,
					target = {entity=entity,offset = {0, -1.1}},
					surface = entity.surface,
					animation_offset = 0}
			else ]]
			animation = rendering.draw_sprite {  
					sprite = 'hs_hologram',
					x_scale=0.4,y_scale=0.5,
					target = {entity=entity,offset = {0, -1.1}},
					surface = entity.surface}
			--end
		Sign_Data.animation = animation
		end
	end
end




function is_valid_input(input)
local valid = false
if in_list(storage.inputs, input) then valid=true 
else
for g,tab in pairs (storage.sub_inputs) do 
	if in_list(tab, input) then valid=true break end 
	end
end
return valid
end


-- avoid crash if removed mod icons
function ValidateAllSigns()
	local function validate_quality(icon)
		if icon and icon.quality then 
			if not prototypes.quality[icon.quality] then icon.quality=nil end
			end		
		end
for UN, Sign_Data in pairs (storage.signs) do
	local entity = Sign_Data.entity
	local icon = Sign_Data.icon
	local input = Sign_Data.input
	validate_quality(icon)
	-- Manage INPUTS
	if input then 
		if  in_list(pk_signal_list, input) then  --'hs_signal'
			local signal = Sign_Data.input_signal
			if signal then 
				validate_quality(signal)
				if signal.type=='item' then if not prototypes.item[signal.name] then Sign_Data.input=nil end
					elseif signal.type=='fluid' then if not prototypes.fluid[signal.name] then Sign_Data.input=nil  end
					elseif signal.type=='virtual' then if not prototypes.virtual_signal[signal.name] then Sign_Data.input=nil  end
					elseif signal.type=='recipe' then if not prototypes.recipe[signal.name] then Sign_Data.input=nil  end
					end
				end
		elseif in_list(pk_item_list, input) then 
			local item = Sign_Data.input_item
			validate_quality(item)
			if item then 
				if type(item)=="table" and (not (prototypes.item[item.name])) then Sign_Data.input=nil 
				elseif type(item)=="string" and (not (prototypes.item[item])) then Sign_Data.input=nil end
				end
		elseif in_list(pk_fluid_list, input) then 
			local fluid = Sign_Data.input_fluid
			if not (fluid and prototypes.fluid[fluid]) then Sign_Data.input=nil end
		elseif input=='hs_kill_count' then 
			local killed = Sign_Data.input_entity
			if not (killed and prototypes.entity[killed]) then Sign_Data.input=nil end

        elseif not is_valid_input(input) then Sign_Data.input=nil    
		
		elseif in_list(sub_inputs['hs_warpdrive'], input) then
			if not remote.interfaces["WDM"] then Sign_Data.input=nil  end
		end
	
	end
	-- MAP TAG
	if icon and icon.type and icon.name then 
			if icon.type=='item' then if not prototypes.item[icon.name] then Sign_Data.icon=nil end
			elseif icon.type=='fluid' then if not prototypes.fluid[icon.name] then Sign_Data.icon=nil end
			elseif icon.type=='virtual' then if not prototypes.virtual_signal[icon.name] then Sign_Data.icon=nil end		
			end
		end
	end
end










local function open_gui (player, entity)
if not (entity and entity.valid) then return end

local gui = player.gui.screen
--player.opened = nil

local UN = entity.unit_number
local Sign_Data = storage.signs[UN] or {}

if not Sign_Data.entity then Sign_Data.entity=entity end

storage.players[player.name] = Sign_Data

--gui.clear()
if gui.frame_holo_sign then gui.frame_holo_sign.destroy() end

local frame = add_gui(player.gui.screen,{type = "frame", name = "frame_holo_sign", direction = "vertical"})
add_gui_frame_title_and_close_bt(frame,{'','[img=item/hs_holo_sign]',{'holographic_sign'}})


player.opened = frame
frame.style.minimal_width = 100
frame.auto_center = true
local tab = add_gui(frame, {type="table", name='tab1',  column_count = 3})

tab.add{type = "label", caption = {'hs_icon'}}.style.font = "default-bold"
tab.add{type = "label", caption = {'hs_text'}}.style.font = "default-bold"
tab.add{type="switch",name='hs_sw_onoff', tooltip={'hs_on_off'}, allow_none_state = false, switch_state=Sign_Data.state or 'right'}


local ico = add_gui(tab, {type="choose-elem-button", name='hs_icon_bt', elem_type="signal"} )  --elem_type ='item' item='steel-plate'    elem_value
ico.elem_value= Sign_Data.icon
local txt = add_gui(tab, {type="textfield", name='hs_text_field' , text =Sign_Data.text, icon_selector=true} )
local ico = add_gui(tab, {type="choose-elem-button", name='hs_icon_bt', elem_type="signal"} )  --elem_type ='item' item='steel-plate'    elem_value

local btc = add_gui(tab, {type="sprite-button", name='bt_hs_text_color', tooltip={'hs_color'}, style = "tool_button", sprite = "utility/brush_icon"})


local tab = add_gui(frame, {type="table", name='tab_cb',  column_count = 2})
tab.add{type="checkbox",name='hs_cb_add_map', caption={'hs_add_tag'}, state=Sign_Data.add_tag or false}.style.font = "default-bold"
tab.add{type="checkbox",name='hs_cb_plain_text', caption={'hs_plain_text'}, state=Sign_Data.plain_text or false}.style.font = "default-bold"

local tab = add_gui(frame, {type="table", name='tab3',  column_count = 4})
add_gui(tab, {type="sprite-button", sprite = "utility/close", name='bt_destroy_my_2parent', style = "back_button" }) --style='rounded_button'style="tool_button"
add_gui(tab, {type="sprite-button", name='bt_holo_sign_textbox', tooltip={'bt_holo_sign_textbox'}, style = "tool_button", sprite = "utility/custom_tag_icon"}) --rename_icon_normal
add_gui(tab, {type="sprite-button", name='bt_holo_sign_inputs', tooltip={'bt_holo_sign_inputs'},style = "tool_button", sprite = "utility/logistic_network_panel_black" }) --"item/red-wire"
add_gui(tab, {type="button", caption ='ОК', name='bt_holo_sign_ok', tooltip={'bt_holo_sign_confirm'},  style = "confirm_button"})

if Sign_Data.input then add_inputs(frame,player) end
if Sign_Data.show_textbox then add_textbox(frame,player)	end

--frame.force_auto_center()
end





-- RGB Color editor
function show_team_color_gui(gui,player)

local Sign_Data = storage.players[player.name]
local color = Sign_Data.text_color or {r = 1, g = 1, b = 1}
local frame = gui.hs_color_frame
    if frame then frame.destroy()
    else
		frame = gui.add{type="frame", name="hs_color_frame", direction = "vertical", caption={"hs_color"}} --style=mod_gui.frame_style, 
		
		local tabBars = frame.add{type = "table", name='hs_tab_rgb',  column_count = 2}
		      tabBars.add{type = "label", caption='R'}.style.font_color={r = 1, g = 0.5, b = 0.5}
		local sliderR = tabBars.add{type = "slider", name='hs_slider_color_R', value = color.r,minimum_value=0,maximum_value=1}
	
		      tabBars.add{type = "label", caption='G'}.style.font_color={r = 0.5, g = 1, b = 0.5}
		local sliderG = tabBars.add{type = "slider",  name='hs_slider_color_G', value = color.g,minimum_value=0,maximum_value=1}
		
		      tabBars.add{type = "label", caption='B'}.style.font_color={r = 0.5, g = 0.5, b = 1}
		local sliderB = tabBars.add{type = "slider",  name='hs_slider_color_B', value = color.b,minimum_value=0,maximum_value=1}

		local tabBarsBt = frame.add{type = "table", name='hs_color_bt_tab', column_count = 3}
		
		local btCancel= tabBarsBt.add{name="bt_destroy_my_2parent", type="sprite-button", style = "slot_button", sprite = "utility/deconstruction_mark"} --rounded_button  --back_button
		local btApply = tabBarsBt.add{name="bt_hs_color_apply",  type="sprite-button", style = "slot_button", sprite = "utility/check_mark_green"} --confirm_slot
		local label = tabBarsBt.add{name="label_hs_color",  type="label", caption={"hs_color"}} --confirm_slot
		label.style.font_color = color
		label.style.font = "default-large-bold"
	end
end


function color_apply(gui,player)
local Sign_Data = storage.players[player.name]

if gui and gui.hs_tab_rgb then
	local R = gui.hs_tab_rgb.hs_slider_color_R.slider_value
	local G = gui.hs_tab_rgb.hs_slider_color_G.slider_value
	local B = gui.hs_tab_rgb.hs_slider_color_B.slider_value
	Sign_Data.text_color = {r = R, g = G, b = B}
	gui.destroy() 
	end
end


local function on_gui_value_changed(event)  --slider
local gui = event.element
if gui.get_mod()=='holographic_signs' then
if gui.type=='slider'  then
	if gui.name=='hs_slider_color_R' or gui.name=='hs_slider_color_G' or gui.name=='hs_slider_color_B' then
		local tab = gui.parent
		local R=tab.hs_slider_color_R.slider_value
		local G=tab.hs_slider_color_G.slider_value
		local B=tab.hs_slider_color_B.slider_value
		local tab = tab.parent
		tab.hs_color_bt_tab.label_hs_color.style.font_color = {r=R,g=G,b=B}
		end
	end
end

end
script.on_event(defines.events.on_gui_value_changed, on_gui_value_changed)






local function on_gui_switch_state_changed(event) 
local gui = event.element
local player = game.players[event.player_index]
if gui.get_mod()=='holographic_signs' then
	if gui.name=="hs_sw_onoff" then
		local Sign_Data = storage.players[player.name]
		Sign_Data.state = gui.switch_state
		apply_holo_sign(Sign_Data)
		end
	end
end
script.on_event(defines.events.on_gui_switch_state_changed, on_gui_switch_state_changed)



local function on_gui_click(event) 
local gui = event.element
local player = game.players[event.player_index]

if not (player) then return end
if not (gui and gui.valid) then return end

if gui.name and gui.name~='' then
	if gui.name == "bt_holo_sign_ok" then add_holo_sign(gui.parent.parent,player,event.shift)
		elseif gui.name == "bt_destroy_my_parent" then gui.parent.destroy() 
		elseif gui.name == "bt_destroy_my_2parent" then gui.parent.parent.destroy() 
		elseif gui.name == "bt_holo_sign_textbox" then toggle_textbox(gui.parent.parent,player)
		elseif gui.name == "bt_holo_sign_inputs" then toggle_inputs(gui.parent.parent,player)
		elseif gui.name == "bt_hs_cancel_input" then cancel_input(gui.parent.parent.parent,player) return
		elseif gui.name == "bt_hs_text_color" then show_team_color_gui(gui.parent.parent,player) return
		elseif gui.name == "bt_hs_color_apply" then color_apply(gui.parent.parent,player) return	
		end
end
end
script.on_event(defines.events.on_gui_click, on_gui_click)

function toggle_textbox(gui,player)
if gui.hs_textbox then 
	gui.hs_textbox.destroy()
	else
	add_textbox(gui,player)
	end
end

function toggle_inputs(gui,player)
if gui.hs_inputs then 
	gui.hs_inputs.destroy()
	else
	add_inputs(gui,player)
	end
end

function cancel_input(gui,player)
local Sign_Data = storage.players[player.name]
if Sign_Data then Sign_Data.input = nil end
toggle_inputs(gui,player)
end


function add_inputs(gui,player)
local Sign_Data = storage.players[player.name]
	if gui.hs_inputs then gui.hs_inputs.destroy() end
	local input = Sign_Data.input
	local frame = gui.add{type="frame", name="hs_inputs",caption={"hs_input_box"}, direction='vertical'}
	frame.style.width=290
	--frame.style.height=100
	-- will need scroll-pane here
	

	--game.print(input)
	if not input   then  
		for i=1, #storage.inputs do
			frame.add{type="radiobutton",name=storage.inputs[i], caption={storage.inputs[i]}, state=iif(storage.inputs[i]==input, true, false) }.style.font = "default-bold"
			end
		else
		
		
		local tab = add_gui(frame, {type="table", name='tab_inp_sel',  column_count = 2})
		tab.add{type="label",name=input, caption={input}}.style.font = "default-bold"
		tab.add{name="bt_hs_cancel_input",  type="sprite-button", sprite = "utility/close_black", style = "shortcut_bar_button_small"}
		
		if storage.sub_inputs[input] then 
			for i=1, #storage.sub_inputs[input] do
				frame.add{type="radiobutton",name=storage.sub_inputs[input][i], caption={storage.sub_inputs[input][i]}, state=iif(storage.sub_inputs[input][i]==input, true, false) }.style.font = "default-bold"
				end			
			end
		
			if in_list(pk_signal_list, input) then
				local ico = add_gui(frame, {type="choose-elem-button", name='hs_choose_input', elem_type="signal", tags={input=input}} )  --elem_type ='item' item='steel-plate'    elem_value
				ico.elem_value= Sign_Data.input_signal
			
				elseif (in_list(pk_item_list, input)) then
					local ico = add_gui(frame, {type="choose-elem-button", name='hs_choose_item', elem_type=storage.item_elem_type, tags={input=input}} )  --elem_type ='item' item='steel-plate'    elem_value
					ico.elem_value= Sign_Data.input_item

				elseif (in_list(pk_entity_list, input)) then
					local ico = add_gui(frame, {type="choose-elem-button", name='hs_choose_entity', elem_type="entity", tags={input=input}, elem_filters={{type = "entity", filter = "entity-with-health"}}  } )  --elem_type ='item' item='steel-plate'    elem_value
					ico.elem_value= Sign_Data.input_entity

				elseif (in_list(pk_fluid_list,input)) then
					local ico = add_gui(frame, {type="choose-elem-button", name='hs_choose_fluid', elem_type="fluid", tags={input=input}} )  --elem_type ='item' item='steel-plate'    elem_value
					ico.elem_value= Sign_Data.input_fluid
			--	else
				--	tab.add{type="label"}
				end
				
			if sub_options[input] then 
			   local t=sub_options[input].type
			   if t=="drop-down" then add_gui(frame, {type=t, name=t,items=sub_options[input].options, selected_index = Sign_Data.sub_option or 1}) end
			   end
				
		
		end
--	frame.style.horizontally_stretchable=false
end


local function on_gui_checked_state_changed(event)
local gui = event.element
if gui.get_mod()=='holographic_signs' then
	local player = game.players[event.player_index]
	--if in_list(storage.inputs,gui.name) or in_list(storage.sub_inputs[1],gui.name) or in_list(storage.sub_inputs[2],gui.name) then
	if gui.parent.name=='hs_inputs' then	
		local Sign_Data = storage.players[player.name]
		Sign_Data.input = gui.name
		add_inputs(gui.parent.parent,player)
		end
end
end
script.on_event(defines.events.on_gui_checked_state_changed, on_gui_checked_state_changed)


function add_textbox(gui,player)
local Sign_Data = storage.players[player.name]
	local textbox = gui.add{type="text-box", name="hs_textbox",text=Sign_Data.textbox,icon_selector=true}
	textbox.style.width=290
	textbox.style.height=100 --300
	textbox.style.horizontally_stretchable=false
	textbox.word_wrap=true 
end


function add_holo_sign(gui,player,k_shift)
local Sign_Data = storage.players[player.name]
local entity = Sign_Data.entity

if entity and entity.valid then 
	local text = gui.tab1.hs_text_field.text
	local icon = gui.tab1.hs_icon_bt.elem_value
	local add_tag = gui.tab_cb.hs_cb_add_map.state
	local plain_text = gui.tab_cb.hs_cb_plain_text.state
	if gui.hs_textbox then 
		Sign_Data.show_textbox = true
		Sign_Data.textbox = gui.hs_textbox.text 
		else 
		Sign_Data.show_textbox = false
		end
	if gui.hs_inputs then 
			if in_list(pk_signal_list, Sign_Data.input) then
				Sign_Data.input_signal = gui.hs_inputs.hs_choose_input.elem_value
				--if k_shift then icon = Sign_Data.input_signal game.print (icon) end 
			elseif in_list(pk_item_list, Sign_Data.input) then
				Sign_Data.input_item = gui.hs_inputs.hs_choose_item.elem_value
				--if k_shift then icon = Sign_Data.input_item game.print (icon) end
			elseif in_list(pk_fluid_list, Sign_Data.input) then
				Sign_Data.input_fluid = gui.hs_inputs.hs_choose_fluid.elem_value
				--if k_shift then icon = Sign_Data.input_fluid game.print (icon)end
			elseif in_list(pk_entity_list, Sign_Data.input) then
				Sign_Data.input_entity = gui.hs_inputs.hs_choose_entity.elem_value
				--if k_shift then icon = Sign_Data.input_entity game.print (icon)end
			else
			--Sign_Data.input = nil
			end
		
		if sub_options[Sign_Data.input] then 
			local t = sub_options[Sign_Data.input].type
			local sub_option
			if t=='drop-down' then sub_option = gui.hs_inputs[t].selected_index end
			Sign_Data.sub_option=sub_option
			end
			
		else
		Sign_Data.input = nil
		end
		
	Sign_Data.text      = text
	Sign_Data.icon      = icon
	Sign_Data.add_tag   = add_tag
	Sign_Data.plain_text= plain_text
	
	Sign_Data.last_user = player.name

	apply_holo_sign(Sign_Data)
	end
gui.destroy()
end




local function on_gui_opened(event)
  local player_index = event.player_index
  local player = game.players[player_index]
  if event.entity and event.entity.valid and event.entity.name=='hs_holo_sign' then
      open_gui(player, event.entity)
      else
	  local gui = player.gui.screen
	  if gui.frame_holo_sign then 
		if player.opened ~= gui.frame_holo_sign then gui.frame_holo_sign.destroy() end
		end
	  end
end
script.on_event(defines.events.on_gui_opened, on_gui_opened)


local function on_gui_closed(event)
  if event.element and event.element.valid and event.element.name == 'frame_holo_sign' then
	event.element.destroy()
  end
end
script.on_event(defines.events.on_gui_closed, on_gui_closed)

-- Only retire this editor's reference. The sign and other editors may share its data.
script.on_event(defines.events.on_pre_player_removed, function(event)
	local player = game.get_player(event.player_index)
	if player and storage.players then storage.players[player.name] = nil end
end)
  
  

-- Paranoidal: charge of the accumulators of a force on a surface ("hs_charge" input).
-- Each sign used to search the whole surface for accumulators every 2 seconds. Now the list is cached in storage
-- per surface and force: built accumulators are added by the build events, removed ones are dropped when found
-- invalid, and the list is searched again once a minute (accumulators created by scripts without events, force
-- changes). The sum is computed once per update for all signs of the same surface and force.
local ACCUMULATOR_RESCAN_TICKS = 60 * 60

local accumulator_names = {}
for name in pairs(prototypes.get_entity_filtered{{filter = "type", type = "accumulator"}}) do
	accumulator_names[name] = true
end

local function expired(cache)
	return game.tick - cache.tick >= ACCUMULATOR_RESCAN_TICKS
end

-- A removed or switched-off sign may never read its accumulator list again.
-- Retire only lists that the next read would have to rebuild anyway.
local function prune_expired_lists()
	local caches = storage.hs_accumulators
	if not caches then return end
	for surface, by_force in pairs(caches) do
		for force, cache in pairs(by_force) do
			if cache.tick and expired(cache) then by_force[force] = nil end
		end
		if not next(by_force) then caches[surface] = nil end
	end
	if not next(caches) then storage.hs_accumulators = nil end
end

local function accumulator_cache(surface, force)
	storage.hs_accumulators = storage.hs_accumulators or {}
	local by_surface = storage.hs_accumulators[surface.index]
	if not by_surface then
		by_surface = {}
		storage.hs_accumulators[surface.index] = by_surface
	end
	local cache = by_surface[force.index]
	if not cache or expired(cache) then
		local units = {}
		for _, a in pairs(surface.find_entities_filtered{type = 'accumulator', force = force}) do
			if a.unit_number then units[a.unit_number] = {entity = a, buffer = a.electric_buffer_size} end
		end
		cache = {tick = game.tick, units = units}
		by_surface[force.index] = cache
	end
	return cache
end

-- Adds a new accumulator to the cached list of its surface and force (only when such a list exists).
local function track_accumulator(entity)
	if not (entity and entity.valid) then return end
	local by_surface = storage.hs_accumulators and storage.hs_accumulators[entity.surface_index]
	if not by_surface then return end
	local index = entity.force_index
	local cache = by_surface[index]
	if not cache then return end
	-- No sign may ever read this list again. An expired list would be rebuilt on the next read anyway.
	if expired(cache) then
		by_surface[index] = nil
		return
	end
	local unit_number = entity.unit_number
	if unit_number then
		cache.units[unit_number] = {entity = entity, buffer = entity.electric_buffer_size}
	end
end

-- memo (optional): a table local to one update pass, shared by its signs.
local function accumulator_charge(surface, force, memo)
	local key = surface.index .. ':' .. force.index
	local known = memo and memo[key]
	if known then return known[1], known[2] end
	local ch, t = 0, 0
	local units = accumulator_cache(surface, force).units
	for unit_number, record in pairs(units) do
		local a = record.entity
		if a.valid then
			ch = ch + a.energy
			t = t + record.buffer
		else
			units[unit_number] = nil
		end
	end
	if memo then memo[key] = {ch, t} end
	return ch, t
end

local function network_power(entity, force, input, memo)
	local surface = entity.surface
	local pole = surface.find_entities_filtered{type='electric-pole', force=force, position=entity.position, radius=3, limit=1}[1]
	if not pole then return end
	local network = pole.electric_network_id
	local key = memo and network and (surface.index .. ':' .. force.index .. ':' .. network .. ':' .. input)
	if key and memo[key] ~= nil then return memo[key] end
	local stats = pole.electric_network_statistics
	if not stats then return end
	local names = input == 'input' and stats.input_counts or stats.output_counts
	local query = {category=input, precision_index=defines.flow_precision_index.five_seconds}
	local power = 0
	for name in pairs(names) do
		query.name = name
		power = power + stats.get_flow_count(query)
	end
	power = power * 60 / 1000000 -- J/tick to MW; keep the average over the whole window.
	if key then memo[key] = power end
	return power
end

local function same_icon(a, b)
	if not a or not b then return a == b end
	return (a.type or 'item') == (b.type or 'item') and a.name == b.name
		and (a.quality or 'normal') == (b.quality or 'normal')
end

local function tag_needs_refresh(data, entity)
	if not data.add_tag or data.state == 'left' or storage.all_turned_off then return false end
	if not (data.input or data.icon or (data.text and data.text ~= '')) then return false end
	local tag, pos, force = data.maptag, entity.position, entity.force
	if tag and tag.valid then
		local old = tag.position
		return tag.surface ~= entity.surface or tag.force ~= force or old.x ~= pos.x or old.y ~= pos.y
	end
	return force.is_chunk_charted(entity.surface, {math.floor(pos.x / 32), math.floor(pos.y / 32)})
end

local function update_map_tag(data, entity, force, icon, text)
	local tag = data.maptag
	if tag and tag.valid then
		if (icon or text ~= '') and tag.surface == entity.surface and tag.force == force then
			if tag.text ~= text then tag.text = text end
			if not same_icon(tag.icon, icon) then tag.icon = icon end
			local pos, target = tag.position, entity.position
			if pos.x ~= target.x or pos.y ~= target.y then tag.position = target end
			return
		end
		tag.destroy()
	end
	data.maptag = nil
	if icon or text ~= '' then
		data.maptag = force.add_chart_tag(entity.surface, {icon=icon, text=text, position=entity.position})
	end
end

function apply_holo_sign(Sign_Data, charge_memo, power_memo)
	local function get_precision_index(opt)
	local def = {
			defines.flow_precision_index.five_seconds,
			defines.flow_precision_index.one_minute,	
			defines.flow_precision_index.ten_minutes,	
			defines.flow_precision_index.one_hour,	
			defines.flow_precision_index.fifty_hours,	
			defines.flow_precision_index.one_thousand_hours
			}
	return def[opt] or defines.flow_precision_index.one_minute
	end

local entity = Sign_Data.entity

if entity and entity.valid then
local force = entity.force
local text = Sign_Data.text or ''
local icon = Sign_Data.icon
local add_tag = Sign_Data.add_tag 
local input = Sign_Data.input
local color = Sign_Data.text_color or {r=255,g=255,b=255}
local plain_text = Sign_Data.plain_text
local the_plain_text = Sign_Data.the_plain_text
local animation = Sign_Data.animation
local big_hologram_render = Sign_Data.big_hologram_render

local state = Sign_Data.state or 'right'   -- left=off  right=on

local is_it_on = true

if storage.all_turned_off==true or state=='left' then is_it_on = false end

-- Manage INPUTS
local ipt, holo_img,img_scale
if is_it_on  then 
	if input then 
			if input=='hs_signal' then 
				local signal = Sign_Data.input_signal
				if signal and signal.name then 
					ipt = format_number (entity.get_signal(signal,defines.wire_connector_id.circuit_green,defines.wire_connector_id.circuit_red)) --get signal
				else-- new: if left blank, can read first signal with icon	
					local signals = entity.get_signals(defines.wire_connector_id.circuit_green,defines.wire_connector_id.circuit_red)
					if signals then 
					for _, asignal in pairs (signals) do
						local signal=asignal.signal
						Sign_Data.icon = signal
						icon = signal
						ipt = asignal.count
						break
						end
					end

				end
				
				
			elseif input=='hs_hologram_image' then 
				local signal = Sign_Data.input_signal
				if signal then 
					img_scale = 2
					holo_img = translate_element_icon(signal)
					end
			elseif input=='hs_logistic' then 
				local item = Sign_Data.input_item
				local logistic_network = entity.surface.find_logistic_network_by_position(entity.position, force)
				if item and logistic_network then 
					ipt = logistic_network.get_item_count(item) --get signal
					end

			

			elseif in_list({'hs_production','hs_consumption','hs_item_launched',"hs_item_launched_here"},input) then 
				local item = Sign_Data.input_item
				if item then 
					local count
						if input=='hs_production' then count = force.get_item_production_statistics(entity.surface).get_input_count(item)
						elseif input=='hs_consumption' then count  = force.get_item_production_statistics(entity.surface).get_output_count(item)
						elseif input=='hs_item_launched' then 
							local it_name= item.name or item
							count  = force.get_item_launched(it_name)
						elseif input=="hs_item_launched_here" then 
							local it_name= item.name or item
							count = 0
							if storage.SA_items_launched[force.name] and storage.SA_items_launched[force.name][entity.surface.name]
							   and storage.SA_items_launched[force.name][entity.surface.name][it_name] then 
									count =storage.SA_items_launched[force.name][entity.surface.name][it_name]
							   end
						end
					ipt = format_number(count) 
					end
					
			elseif input=='hs_production_ratio' then 
				local item = Sign_Data.input_item
				if item then 
					local sub_option = Sign_Data.sub_option
					sub_option = get_precision_index(sub_option)
					local count = force.get_item_production_statistics(entity.surface).get_flow_count{name=item,category="input", precision_index=sub_option}
					local cons = force.get_item_production_statistics(entity.surface).get_flow_count{name=item,category="output", precision_index=sub_option}
					local ratio = 0
					if cons>0 then ratio=count/cons end
					ipt = math.ceil(count) .. '/' .. math.ceil(cons) ..  iif(count>=cons,'[img=virtual-signal/signal-green]','[img=virtual-signal/signal-red]')..  d_format_number(ratio, "%.1f")
					end
					
			elseif input=='hs_production_ratio_f' then 
				local fluid = Sign_Data.input_fluid
				if fluid then 
					local sub_option = Sign_Data.sub_option
					sub_option = get_precision_index(sub_option)
					local count = force.get_fluid_production_statistics(entity.surface).get_flow_count{name=fluid,category="input", precision_index=sub_option}
					local cons = force.get_fluid_production_statistics(entity.surface).get_flow_count{name=fluid,category="output", precision_index=sub_option}
					local ratio = 0
					if cons>0 then ratio=count/cons end
					ipt = my_format_number(math.ceil(count) , 1000000).. '/' .. my_format_number(math.ceil(cons), 1000000) ..  iif(count>=cons,'[img=virtual-signal/signal-green]','[img=virtual-signal/signal-red]')..  d_format_number(ratio, "%.1f")
					end
					

			elseif input=='hs_production_f' or input=='hs_consumption_f' then 
				local fluid = Sign_Data.input_fluid
				if fluid then 
					local count
						if input=='hs_production_f' then count = force.get_fluid_production_statistics(entity.surface).get_input_count(fluid)
						elseif input=='hs_consumption_f' then count  = force.get_fluid_production_statistics(entity.surface).get_output_count(fluid)
						end
					ipt = my_format_number(math.floor(count), 1000000)
					end

			elseif input=='hs_production_p' or input=='hs_consumption_p' then 
				local power = network_power(entity, force, input=='hs_production_p' and 'output' or 'input', power_memo)
				if power then ipt = d_format_number(power, "%.1f") .. " MW" end


			elseif  input=='hs_charge' then 
				local ch,t = accumulator_charge(entity.surface, force, charge_memo)
				ipt = d_format_number(ch/1000000, "%.1f") .. " / " .. d_format_number(t/1000000, "%.1f") .. " MJ"


			elseif input=='hs_research_progress' then 
				if force.research_progress then ipt = d_format_number(force.research_progress*100, "%.1f")  end --.. '%'
			elseif input=='hs_rockets_launched' then 
				ipt = format_number(force.rockets_launched )
			elseif input=='hs_connected_players' then 
				ipt = #force.connected_players
			elseif input=='hs_player_casualties' then 
				ipt = force.get_kill_count_statistics(entity.surface).get_output_count('character')			
			elseif input=='hs_enemy_evolution' then 
				ipt = format_force_evolution(game.forces.enemy,entity.surface) -- .. '%'
			elseif input=='hs_kill_count' then 
				local killed = Sign_Data.input_entity
				if killed then ipt = format_number(force.get_kill_count_statistics(entity.surface).get_input_count(killed)) end
			elseif input=='hs_wind_speed' then 
				ipt = d_format_number(entity.surface.wind_speed*100, "%.1f") --  'default 0.02'
			elseif input=='hs_day_time' then 
				ipt = getDayTimeString(entity.surface)
				
			elseif input=='hs_total_time' then 
				ipt = format_time_hour(game.tick)
			elseif input=='hs_time_from_last_death' then 
				ipt = format_time_from_tick(storage.last_death_tick)

			elseif input=='hs_research_time_remaining' then 
				ipt = get_force_research_time_remaining(force)

			elseif input=='hs_pollution' then 
				ipt = d_format_number(entity.surface.get_pollution(entity.position))

			--WARP DRIVE MACHINE remote interface
			elseif input=='hs_wdm_warping_in' then 
				ipt = remote.call("WDM","get_ship_warp_time",force.name)
			elseif input=='hs_wdm_time_on_planet' then 
				ipt = remote.call("WDM","get_ship_planet_time",force.name)
			elseif input=='hs_native_evolution' then 
				ipt = remote.call("WDM","get_planet_natives_evolution",force.name)
			elseif input=='hs_planet_image' then 
				holo_img = remote.call("WDM","get_planet_image",force.name)
				img_scale = 0.3
			end
		end


	local iss, ise
	if ipt then
		iss, ise = string.find(text, '|#|')
		if iss then 
			text = string.gsub(text, '|#|', ipt)
			else
			text = text.. ' ' .. ipt
			end
		end

	end

	
local pt = text
if icon then --and (not plain_text) 
	if type(icon)=="table" then
		local quality
		if icon.quality then 
			pt ="[item=" ..icon.name.. ",quality="..icon.quality..']'
		else
			pt = '[img='
			if icon.type then 
				if icon.type=='virtual' then pt = pt .. 'virtual-signal' 
					else pt = pt .. icon.type 
					end
				else pt = pt .. 'item'
				end
			pt = pt .. '/' .. icon.name..']'
			end
		pt = pt .. text 
		end
	end	

local destroy_plan_text = false
if plain_text or pt == '' or not is_it_on then clear_speach_bubble(entity) end

if (pt~='' or holo_img) and is_it_on then 
	if pt~='' then 
		if plain_text then 
		if the_plain_text and the_plain_text.valid then 
			local old_color = Sign_Data.rendered_color
			if not old_color or old_color.r ~= color.r or old_color.g ~= color.g or old_color.b ~= color.b
				or old_color.a ~= color.a then
				the_plain_text.color = color
				Sign_Data.rendered_color = {r=color.r, g=color.g, b=color.b, a=color.a}
			end
			if Sign_Data.rendered_text ~= pt then the_plain_text.text = pt end
			else 
			the_plain_text = rendering.draw_text{
							text=pt, 
							surface=entity.surface, 
							target={entity=entity,offset={-1,-1}},
							color=color,
							use_rich_text=true}
			Sign_Data.the_plain_text = the_plain_text
			Sign_Data.rendered_color = {r=color.r, g=color.g, b=color.b, a=color.a}
			end
		Sign_Data.rendered_text = pt
		else
			if the_plain_text then destroy_plan_text =true end
			pt = '[color=' .. color.r ..',' .. color.g ..',' .. color.b ..']' .. pt .. '[/color]'
			Entity_Speak(entity,pt) 
			end
		end


	if holo_img then
		if big_hologram_render and big_hologram_render.valid then 
			if big_hologram_render.sprite ~= holo_img then big_hologram_render.sprite=holo_img end
			if big_hologram_render.x_scale ~= img_scale then big_hologram_render.x_scale = img_scale end
			if big_hologram_render.y_scale ~= img_scale then big_hologram_render.y_scale = img_scale end
			else
			big_hologram_render = rendering.draw_sprite {  
					sprite = holo_img,
					x_scale=img_scale,y_scale=img_scale,
					target={entity=entity,offset={0,-2}},
					surface = entity.surface}
			Sign_Data.big_hologram_render=big_hologram_render
			end
	elseif big_hologram_render then
		if big_hologram_render.valid then big_hologram_render.destroy() end
		Sign_Data.big_hologram_render = nil
	end
	
	if not (animation and animation.valid) then --storage.opt_animation 
		--[[if storage.animation == 'hs_hologram_animated' then
			animation = rendering.draw_animation {
					animation = 'hs_hologram_animated',
					x_scale=0.07,y_scale=0.35,
					target={entity=entity,offset={0,-1.1}},
					surface = entity.surface,
					animation_offset = 0}
			else ]]
			animation = rendering.draw_sprite {  
					sprite = 'hs_hologram',
					x_scale=0.4,y_scale=0.5,
					target={entity=entity,offset={0,-1.1}},
					surface = entity.surface}
			--end
		Sign_Data.animation = animation
		end
	
	else
	if the_plain_text then destroy_plan_text =true end
	if animation and animation.valid then animation.destroy() end
	if big_hologram_render and big_hologram_render.valid then big_hologram_render.destroy() end
	Sign_Data.animation, Sign_Data.big_hologram_render = nil, nil
	end

if destroy_plan_text then 
	the_plain_text.destroy()
	Sign_Data.the_plain_text = nil
	Sign_Data.rendered_text, Sign_Data.rendered_color = nil, nil
	end


-- MAP TAG
if add_tag and is_it_on then
	update_map_tag(Sign_Data, entity, force, icon and translate_element_icon(icon, true), text)
else
	update_map_tag(Sign_Data, entity, force, nil, '')
end

local UN = entity.unit_number
storage.signs[UN]=Sign_Data
end
end




function get_force_research_time_remaining(force)
	local research = force.current_research
	if not research then
		storage.force_research[force.name] = nil
		return "[img=infinity]"
	end

	local sample = storage.force_research[force.name]
	local progress, tick = force.research_progress, game.tick
	if not sample or sample.force ~= force or sample.technology ~= research.name or sample.level ~= research.level
		or progress < sample.progress then
		storage.force_research[force.name] = {
			force = force, technology = research.name, level = research.level,
			progress = progress, tick = tick, duration_text = "…"
		}
		return "…"
	end

	local elapsed = tick - sample.tick
	if elapsed > 60 then
		local delta = progress - sample.progress
		-- For one research level its cost cancels out: compare progress fractions per tick.
		sample.duration_text = delta > 0 and format_t((1 - progress) * elapsed / delta) or "[img=infinity]"
		sample.progress, sample.tick = progress, tick
	end
	return sample.duration_text
end

script.on_event(defines.events.on_research_started, function(event)
	if storage.force_research then storage.force_research[event.research.force.name] = nil end
end)

local sign_fields = {"text", "textbox", "show_textbox", "add_tag", "plain_text", "state", "input", "sub_option"}
local choice_fields = {"icon", "input_signal", "input_item", "input_fluid", "input_entity"}

-- Blueprint/ghost tags are data, not a deep copy of the live sign and its LuaObjects.
local function portable_sign_data(source)
	if type(source) ~= "table" then return end
	local data = {}
	for _, key in ipairs(sign_fields) do
		local value = source[key]
		local kind = type(value)
		if kind == "string" or kind == "number" or kind == "boolean" then data[key] = value end
	end
	for _, key in ipairs(choice_fields) do
		local choice = source[key]
		if type(choice) == "string" then
			data[key] = choice -- Legacy selectors, fluid and entity names.
		elseif type(choice) == "table" and type(choice.name) == "string" then
			data[key] = {name = choice.name, type = type(choice.type) == "string" and choice.type or nil,
				quality = type(choice.quality) == "string" and choice.quality or nil}
		end
	end
	local color = source.text_color
	if type(color) == "table" and type(color.r) == "number" and type(color.g) == "number" and type(color.b) == "number" then
		data.text_color = {r = color.r, g = color.g, b = color.b, a = type(color.a) == "number" and color.a or nil}
	end
	return data
end

function Copy_Sign_Data(Entity, source)
	local Sign_Data = portable_sign_data(source)
	if not Sign_Data then return end
	Sign_Data.entity = Entity
	local NUN = Entity.unit_number
	if storage.signs[NUN] then 
		if storage.signs[NUN].the_plain_text then 
			storage.signs[NUN].the_plain_text.destroy()
			storage.signs[NUN].the_plain_text=nil
			end
		if storage.signs[NUN].animation then 
			storage.signs[NUN].animation.destroy()
			storage.signs[NUN].animation=nil
			end			
		if storage.signs[NUN].big_hologram_render then 
			storage.signs[NUN].big_hologram_render.destroy()
			storage.signs[NUN].big_hologram_render=nil
			end

		
		if storage.signs[NUN].maptag and storage.signs[NUN].maptag.valid then storage.signs[NUN].maptag.destroy() end
		end
	storage.signs[NUN] = Sign_Data
	apply_holo_sign(Sign_Data)
end


function on_entity_cloned(event)
local new = event.destination
local old = event.source
if event.name == defines.events.on_entity_cloned and accumulator_names[new.name] then track_accumulator(new) return end
if new.name=='hs_holo_sign' and old.name=='hs_holo_sign' then
local UN = old.unit_number
if storage.signs[UN] then
	Copy_Sign_Data(new, storage.signs[UN])
	end
	end
end
script.on_event(defines.events.on_entity_cloned, on_entity_cloned, {{filter = "name", name = 'hs_holo_sign'}, {filter = "type", type = 'accumulator'}})
script.on_event(defines.events.on_entity_settings_pasted, on_entity_cloned)



function on_player_setup_blueprint(event)
  local player = game.get_player(event.player_index)
  if not (player and player.valid) then return end

  local blueprint = event.stack
  if not (blueprint and blueprint.valid_for_read and blueprint.is_blueprint) then
    local record = event.record
    if record and record.valid and record.type == "blueprint" then
      blueprint = record
    else
      blueprint = player.blueprint_to_setup
      if not (blueprint and blueprint.valid_for_read and blueprint.is_blueprint) then blueprint = player.cursor_stack end
      if not (blueprint and blueprint.valid_for_read and blueprint.is_blueprint) then return end
    end
  end
  local count = blueprint.get_blueprint_entity_count()
  if count == 0 then return end

  for index, entity in pairs(event.mapping.get()) do
    if index <= count and entity.valid and entity.name == "hs_holo_sign" then
      local data = portable_sign_data(storage.signs[entity.unit_number])
      if data then blueprint.set_blueprint_entity_tag(index, "Sign_Data", data) end
    end
  end
end
script.on_event(defines.events.on_player_setup_blueprint, on_player_setup_blueprint)


function restore_data_from_tags(entity, tags)
  Copy_Sign_Data(entity, tags.Sign_Data)
end

local ghost_revived_event = function(event)
  local entity = event.entity
  if not (entity and entity.valid) then return end
  local name = entity.name
  if accumulator_names[name] then track_accumulator(entity) return end
  if name ~= "hs_holo_sign" then return end

  local tags = event.tags
  if not tags then return end

  restore_data_from_tags(entity, tags)
end
script.on_event(defines.events.on_built_entity , ghost_revived_event)
script.on_event(defines.events.on_robot_built_entity, ghost_revived_event)
script.on_event(defines.events.script_raised_revive, ghost_revived_event)
script.on_event(defines.events.on_space_platform_built_entity, ghost_revived_event)
script.on_event(defines.events.script_raised_built, function(event) track_accumulator(event.entity) end, {{filter = "type", type = 'accumulator'}})
script.on_event(defines.events.on_surface_deleted, function(event)
  if storage.hs_accumulators then storage.hs_accumulators[event.surface_index] = nil end
end)
script.on_event(defines.events.on_forces_merged, function() storage.hs_accumulators = nil end)
 

function on_post_entity_died(event)
  local UN = event.unit_number
  if not UN then return end
  local ghost = event.ghost
  if not (ghost and ghost.valid) then return end
  local data = portable_sign_data(storage.signs[UN])
  if not data then return end
  local tags = ghost.tags or {}
  tags.Sign_Data = data
  ghost.tags = tags
end
script.on_event(defines.events.on_post_entity_died, on_post_entity_died)

script.on_event(defines.events.on_pre_player_died, function(event)
--local player = game.players[event.player_index]
storage.last_death_tick = game.tick
end)




script.on_event(defines.events.on_gui_elem_changed, function(event)
local gui = event.element
--local player = game.players[event.player_index]
if gui.get_mod()=='holographic_signs' then
	if in_list({'hs_choose_input','hs_choose_item','hs_choose_fluid'},gui.name) then
		local value=gui.elem_value  --changed on 2.0
		Log(value)
		if value and (type(value)=="string" or value.name) then 
			local elem_type=gui.elem_type
			if elem_type =="signal" then 
				if prototypes.item[value.name] then elem_type="item" 
				elseif prototypes.fluid[value.name] then elem_type="fluid" 
				elseif prototypes.entity[value.name] then elem_type="entity" 
				elseif prototypes.recipe[value.name] then elem_type="recipe" 
				else elem_type="virtual" end
				end
			if elem_type=="item-with-quality" then elem_type="item" end
			local main_ico = gui.parent.parent.tab1.hs_icon_bt --adds to print icon if empty
			if not (main_ico and main_ico.elem_value) then
				if not (gui.tags and gui.tags.input and gui.tags.input=="hs_hologram_image") then
				main_ico.elem_value={type=elem_type, name=value.name or value, quality=value.quality}
				end end
			end
		end

	end
end)




local function set_holograms(event, off)
    if not event.player_index then
        local message = '/' .. event.name .. ': команду должен выполнить игрок-администратор.'
        localised_print(message)
        rcon.print(message)
        return
    end
    local player = game.get_player(event.player_index)
    if player and player.admin then
        storage.all_turned_off = off
        UpdateAll()
    end
end
commands.add_command('hologram-turn-on', 'Включить все голограммы', function(event) set_holograms(event, false) end)
commands.add_command('hologram-turn-off', 'Выключить все голограммы', function(event) set_holograms(event, true) end)

 
function UpdateAll()
local charge_memo, power_memo = {}, {}
for UN, Sign_Data in pairs (storage.signs) do
	local entity = Sign_Data.entity
	if entity and entity.valid then apply_holo_sign(Sign_Data, charge_memo, power_memo)
	else
		if Sign_Data.maptag and Sign_Data.maptag.valid then Sign_Data.maptag.destroy() end
		storage.signs[UN]=nil
	end
end
end


local red_signal = {type="virtual", name='signal-red'}
local green_signal = {type="virtual", name='signal-green'}

script.on_nth_tick(60*2, function (event)
if event.tick % ACCUMULATOR_RESCAN_TICKS == 0 then prune_expired_lists() end
if not next(storage.signs) then return end
local charge_memo, power_memo = {}, {}
for UN, Sign_Data in pairs (storage.signs) do
	local entity = Sign_Data.entity
	if entity and entity.valid then
		-- Red wins even if green is also set. Check the two wires separately, not their sum.
		local red = entity.get_signal(red_signal, defines.wire_connector_id.circuit_red)==1
			or entity.get_signal(red_signal, defines.wire_connector_id.circuit_green)==1
		local green = not red and (entity.get_signal(green_signal, defines.wire_connector_id.circuit_red)==1
			or entity.get_signal(green_signal, defines.wire_connector_id.circuit_green)==1)
		if red then Sign_Data.state='left' elseif green then Sign_Data.state='right' end
		if Sign_Data.input or green or red or tag_needs_refresh(Sign_Data, entity) then
			apply_holo_sign(Sign_Data, charge_memo, power_memo)
		end
		else
		if Sign_Data.maptag and Sign_Data.maptag.valid then Sign_Data.maptag.destroy() end
		storage.signs[UN]=nil
		end
	end
end)




-- only used for space age -- counting items launched
script.on_event(defines.events.on_cargo_pod_finished_ascending, function(event)
if script.active_mods["space-age"] then
local cargo_pod = event.cargo_pod
local surface = cargo_pod.surface
local force =cargo_pod.force
local inventory = cargo_pod.get_inventory(defines.inventory.cargo_unit)

storage.SA_items_launched[force.name] = storage.SA_items_launched[force.name] or {}
storage.SA_items_launched[force.name][surface.name] = storage.SA_items_launched[force.name][surface.name] or {}


local contents = inventory.get_contents()
    for _, stack in pairs(contents) do
		local total = storage.SA_items_launched[force.name][surface.name][stack.name] or 0
		total=total + stack.count
		storage.SA_items_launched[force.name][surface.name][stack.name]=total
		end
end
end)


--------------------------------------------------------------------------------------

-- INTERFACE
	
--------------------------------------------------------------------------------------
local interface = {}
function interface.refresh_all()
UpdateAll()
end
remote.add_interface( "holographic_signs", interface )



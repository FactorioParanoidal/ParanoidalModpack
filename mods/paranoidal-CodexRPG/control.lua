local mod_gui = require("mod-gui")

require "util"

-- Base statistics in the RPG window (side menu, snapshot job, milestones).
local attributes = require("scripts.attributes")
local stats = require("scripts.stats.data")
local stats_gui = require("scripts.stats.gui")
local premium = require("scripts.premium.premium")
stats.set_announcer(stats_gui.announce)
stats.set_done_handler(stats_gui.on_snapshot)
require "particles"
--local modsprites = require("prototypes.sprites")
local format_number = util.format_number
local stg_critical_interval = 1.5

-- Blueprint Sandboxes: изучение и действия в песочнице не дают опыта.
-- Full — отдельная сила bpsb-sb-*, None — общая сила на поверхности bpsb-lab-*.
local function is_sandbox_force(force)
	local name = type(force) == "string" and force or (force and force.valid and force.name)
	return type(name) == "string" and name:sub(1, 8) == "bpsb-sb-"
end

local function is_sandbox_surface(surface)
	return surface and surface.valid and surface.name:sub(1, 9) == "bpsb-lab-"
end
--[[  
  ** RPG SYSTEM **
by ProjectMakers (Fork from MFerrari)  
]]

local suffix = {"", "k", "m", "g", "t"}
function shortnumberstring(number)
    local tier = 1
    while tier < #suffix and math.abs(number) >= 1000 do
        tier, number = tier + 1, number / 1000
    end
    local text = string.format("%.1f", number)
    if tier < #suffix and math.abs(tonumber(text)) >= 1000 then
        tier, text = tier + 1, string.format("%.1f", number / 1000)
    end
    return text .. suffix[tier]
end

function RPG_format_number(number)
local result 
if number < 1000000000 then result=format_number(number)
	else result=shortnumberstring(number) end
return result
end



function Log(what)
helpers.write_file("myrpg.log", serpent.block(what), true)
end


local colors = {
	white = {r = 1, g = 1, b = 1},
	black = {r = 0, g = 0, b = 0},
	darkgrey = {r = 0.25, g = 0.25, b = 0.25},
	grey = {r = 0.5, g = 0.5, b = 0.5},
	lightgrey = {r = 0.75, g = 0.75, b = 0.75},

	red = {r = 1, g = 0, b = 0},
	darkred = {r = 0.5, g = 0, b = 0},
	lightred = {r = 1, g = 0.5, b = 0.5},
	green = {r = 0, g = 1, b = 0},
	darkgreen = {r = 0, g = 0.5, b = 0},
	lightgreen = {r = 0.5, g = 1, b = 0.5},
	blue = {r = 0, g = 0, b = 1},
	darkblue = {r = 0, g = 0, b = 0.5},
	lightblue = {r = 0.5, g = 0.5, b = 1},

	orange = {r = 1, g = 0.55, b = 0.1},
	yellow = {r = 1, g = 1, b = 0},
	pink = {r = 1, g = 0, b = 1},
	purple = {r = 0.6, g = 0.1, b = 0.6},
	brown = {r = 0.6, g = 0.4, b = 0.1},
}

--prototypes.sprites.charxpmod_space_suit.layers[2].tint = {1,0,0,0.5}


-- CUSTOM EVENT HANDLING --
--(remote interface is lower in the file, there I describe how to subscribe to my events)
-- if your mod alters the character bonus settings, then you should get_on_player_updated_status to make required adjusts to your mod, if necessary
local on_player_updated_status = script.generate_event_name() --uint
local on_player_level_up = script.generate_event_name() --uint



-- Flying-text entities were removed in 2.0; keep the text visible to all viewers.
local function flying_text(surface, position, text, color)
	for _, viewer in pairs(game.connected_players) do
		if viewer.surface_index == surface.index then
			viewer.create_local_flying_text{surface=surface, position=position, text=text, color=color}
		end
	end
end

function printXP(player,XP)
if player and player.valid then
if settings.get_player_settings(player)["charxpmod_print_xp_user"].value then
	local sign = XP < 0 and "-" or "+"
	flying_text(player.physical_surface, player.physical_position, sign .. RPG_format_number(math.abs(XP)) .. ' XP', colors.yellow)
	end
end
end


function ResetXPTables()
local xp = 1500
storage.xp_table = {[1] = xp}
local mp = 1.6
local red = 0.018
--local maxL = settings.startup["charxpmod_xp_maxlevel"].value

local maxi = storage.setting_max_player_level

local m
for k=2,maxi do
    m = mp - k*(red-red*k/ maxi)  -- (Multiplier - Level * (reductor-reductor*Level/100))
	xp = math.ceil(xp * m)
	if (xp / storage.xp_table[k-1]) < 1.02 then 
		xp = storage.xp_table[k-1] * 1.02
		end
	xp= math.ceil(xp)
	storage.xp_table[k] = xp
	end
storage.max_xp = xp	
end


local force_defaults = {
	kills_spawner = 0, kills_units = 0, kills_worms = 0, XP = 0, XP_GANHO = 0, XP_TECH = 0,
	XP_LEVEL = 1, XP_LEVEL_MIN = 0, XP_KILL_HP = 0, XP_MAX_PLAYTIME = 0, XP_AVG_PLAYTIME = 0,
}

function SetForceValues(name, fill_missing)
	for key, value in pairs(force_defaults) do
		local values = storage[key]
		if not fill_missing or values[name] == nil then values[name] = value end
	end
end



local function ensure_player_columns(player)
	local px, name = storage.personalxp, player.name
	for _, skill in ipairs(storage.Player_Attributes) do
		px[skill][name] = px[skill][name] or Gifted(skill, name)
	end
	px.rocketsXP_count[name] = px.rocketsXP_count[name] or 0
	px.opt_Pick_Extender[name] = px.opt_Pick_Extender[name] or false
end


function VersionChange()

if storage.personalxp.opt_Pick_Extender == nil then
	storage.personalxp.opt_Pick_Extender = {}
	for _, player in pairs(game.players) do
		storage.personalxp.opt_Pick_Extender[player.name] = false
	end
end

if storage.XP_MAX_PLAYTIME == nil then 
	storage.XP_MAX_PLAYTIME={} 
		for name, force in pairs (game.forces) do
			if name~='neutral' and name~='enemy' then
			storage.XP_MAX_PLAYTIME[name] = 0
			end
		end
	end
	
if storage.XP_AVG_PLAYTIME == nil then 
	storage.XP_AVG_PLAYTIME={} 
		for name, force in pairs (game.forces) do
			if name~='neutral' and name~='enemy' then
			storage.XP_AVG_PLAYTIME[name] = 0
			end
		end
	end	

storage.personalxp.rocketsXP_count = storage.personalxp.rocketsXP_count or {}

end


function SetupPlayer(player,ResetXP)
local name= player.name
	local fresh = storage.personalxp.Level[name] == nil
	
	if ResetXP then
		storage.personalxp.XP[name] = 0
		storage.personalxp.Death[name] = 0
		storage.personal_kill_units[name] = 0
		storage.personal_kill_spawner[name] = 0
		storage.personal_kill_turrets[name] = 0
		end

	if ResetXP or fresh then
		storage.personalxp.Level[name] = 1
		storage.personalxp.rocketsXP_count[name] = 0
	end
	attributes.reset(player, ResetXP, fresh, Gifted)
end

function CheckPlayers()
	for _, player in pairs(game.players) do
		ensure_player_columns(player)
		if not (storage.personalxp.Level[player.name]) then
			SetupPlayer(player,true)
			end 
			
		if not storage.personal_kill_units[player.name] then
			storage.personal_kill_units[player.name] = 0
			storage.personal_kill_spawner[player.name] = 0
			storage.personal_kill_turrets[player.name] = 0
			end
			
		InitPlayerGui(player)
		end
end		

function CheckPlayer(player)
	if not (storage.personalxp.Level[player.name]) then
		SetupPlayer(player,true)
	end 
end	




function ReadRunTimeSettings(event)
storage.setting_print_critical   =  false	
storage.setting_afk_time         =  15
storage.setting_time_ratio_xp    =  true
storage.setting_death_penal      =  30

if event and event.setting_type=='runtime-per-user' and event.setting=='charxpmod_hide_xp_panel' then
	local player = event.player_index and game.get_player(event.player_index)
	if not player then return end
	local top = player.gui.top.chartopframe
	if top and top.tabtopframexp then
		top.visible = not player.mod_settings["charxpmod_hide_xp_panel"].value
		top.btcharxp.visible = not script.active_mods["GUI_Unifyer"]
		top.tabtopframexp.visible = true
		top.tabtopframexp.chartoplvtxt.visible = true
		top.tabtopframexp.TopXPbar.visible = true
		UpdatePanel(player)
	else InitPlayerGui(player) end
	end
end



	
function XPModSetup()
storage.handle_respawn = storage.handle_respawn or {}
storage.last_critical_effect_from = storage.last_critical_effect_from or {}

storage.Player_Attributes = {
	"LV_Health_Bonus",
	"LV_Armor_Bonus",
	"LV_Damage_Bonus",
	"LV_Damage_Critical",
	"LV_Run_Speed",
	"LV_Craft_Speed",
	"LV_Mining_Speed",
	"LV_Inv_Bonus",
	"LV_InvTrash_Bonus",
	"LV_Robot_Bonus",
	"LV_Reach_Dist",	
	}

storage.setting_allow_xp_by_tech   =  true	
storage.setting_allow_xp_by_kill   =  true	
storage.setting_allow_xp_by_rocket =  true
storage.setting_allow_xp_by_mining =  true
storage.XP_Mult                    =  1
storage.setting_allow_damage_attribs =  false	
storage.setting_max_player_level   =  200	
storage.setting_max_level_ability  =  50



ReadRunTimeSettings()



if storage.CharXPMOD == nil then 
	storage.CharXPMOD = 1
	storage.kills_spawner={}
	storage.kills_units={}
	storage.kills_worms={}
	storage.XP={}
	storage.XP_GANHO={}
	storage.XP_KILL_HP={}
	storage.XP_TECH={}
	storage.XP_LEVEL={}
	storage.XP_LEVEL_MIN={}
	storage.XP_MAX_PLAYTIME={}
	storage.XP_AVG_PLAYTIME={}	
	
	storage.personalxp = {}
	storage.personalxp.Level = {}
	storage.personalxp.XP = {}
	storage.personalxp.Death = {}



	for k=1,#storage.Player_Attributes do
		storage.personalxp[storage.Player_Attributes[k]]= {} 
		end
	
	storage.personalxp.opt_Pick_Extender = {}

	for name, force in pairs (game.forces) do
		if name~='neutral' and name~='enemy' then
			SetForceValues(name)
			end
		end
	end
	
ResetXPTables()


local mySettingsrpg = {
	charxpmod_LV_Health_Bonus = {
	  value = 10, 
	},
	charxpmod_LV_Armor_Bonus = {
	  value = 1, 
	},
	charxpmod_LV_Run_Speed = {
	  value = 3, 
	},
	charxpmod_LV_Damage_Bonus = {
		value = 2, 
	  },
	  charxpmod_LV_Damage_Critical = {
		value = 1, 
	  },
	  charxpmod_LV_Craft_Speed = {
		value = 5, 
	  },
	  charxpmod_LV_Mining_Speed = {
		value = 5, 
	  },
	  charxpmod_LV_Reach_Dist = {
		value = 1, 
	  },
	  charxpmod_LV_Inv_Bonus = {
		value = 1, 
	  },
	  charxpmod_LV_InvTrash_Bonus = {
		value = 1, 
	  },
	  charxpmod_LV_Robot_Bonus = {
		value = 1, 
	  },
	 
  }

storage.RPG_Bonus = {}
	for k=1,#storage.Player_Attributes do
		local attrib = storage.Player_Attributes[k]
		storage.RPG_Bonus[attrib]= mySettingsrpg ["charxpmod_"..attrib].value
		storage.personalxp[attrib] = storage.personalxp[attrib] or {}
		end
	
storage.personal_kill_units = storage.personal_kill_units or {}
storage.personal_kill_spawner = storage.personal_kill_spawner or {}
storage.personal_kill_turrets = storage.personal_kill_turrets or {}	
	
VersionChange()
CheckPlayers()

-- Опыт, уже накопленный силами песочницы, не раздаётся.
for name in pairs(storage.XP) do
	if is_sandbox_force(name) then storage.XP[name] = 0 end
end

stats.on_configuration_changed()
end


function ResetAll()
ResetXPTables()
	for name, force in pairs (game.forces) do
		if name~='neutral' and name~='enemy' then
			SetForceValues(name)
			end
		end
	for _, player in pairs(game.players) do
		SetupPlayer(player,true)
		UpdatePanel(player, true)
		end
end


function ResetPointSpent()
ResetXPTables()

	for _, player in pairs(game.players) do
		SetupPlayer(player,false)
		UpdatePanel(player, true)
		end
end



function InitPlayerGui(player)

local name = player.name

-- close main panel
local frame = player.gui.center["char-panel"] or player.gui.screen["char-panel"] 
if frame then frame.destroy() end

-- remove previous versions
if player.gui.top.chartopframe then  player.gui.top.chartopframe.destroy() end	
if player.gui.top.btcharxp then  player.gui.top.btcharxp.destroy() end
	
-- GUI_Unifyer 2.0 no longer registers Beta 8's btcharxp button.
if script.active_mods["GUI_Unifyer"] then
	local flow = mod_gui.get_button_flow(player)
	if flow.btcharxp then flow.btcharxp.destroy() end
	flow.add{name="btcharxp", type="sprite-button", sprite="rpg_button",
		tooltip=stats_gui.panel_title(player), style=mod_gui.button_style}
end

-- create new ones	
local Topframe = player.gui.top.add{name="chartopframe", direction = "horizontal", type="frame", style=mod_gui.frame_style,
	visible = not player.mod_settings["charxpmod_hide_xp_panel"].value}
 	Topframe.style.minimal_height = 30
-- 	Topframe.style.maximal_height = 37
	Topframe.style.minimal_width = 150
--	Topframe.style.maximal_width  = 250
	--snouz
	Topframe.style.margin = {0,10,5,10}
	Topframe.style.padding = {0,9,0,0}

Topframe.add{name="btcharxp", type="sprite-button", sprite = "entity/character", tooltip = stats_gui.panel_title(player),
	style = mod_gui.button_style, visible = not script.active_mods["GUI_Unifyer"]}

local tabFrame = Topframe.add{type = "table", name = "tabtopframexp", column_count = 1}
local Level = storage.personalxp.Level[name]
local pnivel = tabFrame.add{type="label", name='chartoplvtxt', caption={'actual_lv',Level}}
    pnivel.style.font="charxpmod_font_17b"
local TopXPbar = tabFrame.add{type = "progressbar", name = "TopXPbar"}
TopXPbar.style.width=110
UpdatePanel(player)
end


----------------------------------------------------------------------------------------------------------
----------------------------------------------------------------------------------------------------------
----------------------------------------------------------------------------------------------------------


function RatioXP(player)
local ratioXP = 1
	local average = storage.XP_AVG_PLAYTIME[player.force.name] or 0
	if storage.setting_time_ratio_xp and average > 0 then
		ratioXP = player.online_time/average
		if ratioXP >= 1.10 then ratioXP = 1.10
			elseif ratioXP < 0.05 then ratioXP = 0.05 end
		end	
return ratioXP
end


function XP_Player_upd()

 	for name, force in pairs (game.forces) do
	if is_sandbox_force(name) then
		storage.XP[name] = 0
	elseif name~='neutral' and name~='enemy' then

		local pending = storage.XP[name] or 0
		if pending ~= 0 then
			local connected = force.connected_players
			local afk = storage.setting_afk_time * 3600
			local distributed = false
			for _, player in ipairs(connected) do
				if afk == 0 or player.afk_time < afk then
					-- The time multiplier belongs to this recipient, not to the pool.
					local award = math.ceil(pending * RatioXP(player))
					local xp = storage.personalxp.XP
					xp[player.name] = (xp[player.name] or 0) + award
					distributed = true
					printXP(player, award)
				end
			end
			if distributed then storage.XP[name] = 0 end
		end
	end
	end
end


function XP_PlayerLv_upd()

	for _, player in pairs(game.connected_players) do
		if player.valid then
			local name = player.name
			if not storage.personalxp.Level[name] then CheckPlayer(player) end
			local Lv = storage.personalxp.Level[name]
			if storage.personalxp.XP[name]>=storage.max_xp then 
			   storage.personalxp.Level[name]=storage.setting_max_player_level
			   else
			
			for L=Lv, #storage.xp_table do
				if storage.personalxp.XP[name]< storage.xp_table[L] then
					storage.personalxp.Level[name]=L
					break
				end
			end end
			
			if storage.personalxp.Level[name] > Lv then
				--player.print({'player_lv_up',global.personalxp.Level[name]})
				--mod_gui.get_button_flow(player).focus()
				--player.gui.top.chartopframe.focus()
				player.play_sound{path = 'player_level_up',volume_modifier=0.85}
				script.raise_event(on_player_level_up, {player_index = player.index, player_level = storage.personalxp.Level[name]})
				end
			if player.valid then UpdatePanel(player) end
		end
	end
end


function XP_Time_upd(only_force)
 	for name, force in pairs (game.forces) do
	if (not only_force or only_force == force) and name~='neutral' and name~='enemy' then
	-- The character page also reaches this path. Repair a partial force
	-- without turning an average calculation into a team progress reset.
	if storage.XP_AVG_PLAYTIME[name] == nil or storage.XP_MAX_PLAYTIME[name] == nil then
		SetForceValues(name, true)
	end
	local PT
	local TT=0
	local QP=0

		for p, PL in pairs (force.players) do 
			PT = PL.online_time
			if PT > storage.XP_AVG_PLAYTIME[name]/20 then  -- a player time count for avg if he has at least 5% of the avg time
				TT = TT + PT
				QP = QP + 1
				end

			if storage.XP_MAX_PLAYTIME[name] < PT then
				storage.XP_MAX_PLAYTIME[name] = PT
				end
			end
	if QP>0 then storage.XP_AVG_PLAYTIME[name] = TT/QP end
	end
	end
end


function XP_UPDATE_tick()

XP_Time_upd()
XP_Player_upd()
XP_PlayerLv_upd()


end





-- Attribute levels gifted by other mods (interface.gift_levels): they cost no skill points.
function Gifted(attrib, name)
	local gifted = storage.rpg_gifted and storage.rpg_gifted[attrib]
	return gifted and gifted[name] or 0
end

function SumPointSpent(name)
local sum = 0
for k=1,#storage.Player_Attributes do
	local attrib = storage.Player_Attributes[k]
	sum = sum + storage.personalxp[attrib][name] - Gifted(attrib, name)
	end
return sum	
end


-- MAIN RPG CHARACTER GUI: the character pages of the base journal (scripts/stats/gui.lua).


function create_gui_box(player, caption)
local frame = player.gui.left["rpg-list"]
if frame then frame.destroy() end
frame = player.gui.left.add{type="frame", name="rpg-list", direction = "vertical", style=mod_gui.frame_style, caption=caption} 
local scroll = frame.add{type = "scroll-pane", name= "list-scroll", vertical_scroll_policy="auto", horizontal_scroll_policy="auto"}
frame.add{type = "button", caption ={'close'}, name = "bt_destroy_my_parent", style = "back_button"}
return scroll
end

function ListAll(player)
local scroll = create_gui_box(player, {"players-list"})
local force = player.force
local tabpllst = scroll.add{type = "table", name = "tabpllst", column_count = 3}
for p,PL in pairs (force.players) do
	local ptime = PL.online_time
	local txtPTime = string.format("%d:%02d", math.floor(ptime / 216000), math.floor(ptime / 3600) % 60)
	local ratioXP = math.floor(RatioXP(PL) * 100)
	tabpllst.add{type="label", name='pllstname'..p, caption=PL.name .. ' '..storage.personalxp.Level[PL.name] .. ' (' ..txtPTime.. ' '..ratioXP..'%)'}
	end
end  
  

function ListXPTable(player)
local scroll = create_gui_box(player, {'rpg-xp-table'})
for k=1,#storage.xp_table do
	local txt = {'rpg-xp-boundary', k, RPG_format_number(storage.xp_table[k])}
	scroll.add{type="label", caption=txt}
	end
end
  
  
function CalculateXP_PB(plname)
local Level = storage.personalxp.Level[plname] 
local XP = storage.personalxp.XP[plname] 
if not (Level and XP) then return 0 end
if XP >= storage.max_xp then return 1 end
local NextLevel = storage.xp_table[Level]
local XP_ant = Level == 1 and 0 or storage.xp_table[Level-1]
if not NextLevel or not XP_ant or NextLevel <= XP_ant then return 0 end
return math.max(0, math.min(1, (XP-XP_ant)/(NextLevel-XP_ant)))
end


function CalculateXP_GAIN_LV(playername)
 
local pbvalue = CalculateXP_PB(playername)
local Level = storage.personalxp.Level[playername] 
local NextLevel = storage.xp_table[Level]
if not NextLevel or Level >= storage.setting_max_player_level then return 0 end
local XP = storage.personalxp.XP[playername] 
if XP >= NextLevel then return 0 end

local xp_to_next_level = NextLevel - XP
local next_partial = 0

if Level<storage.setting_max_player_level then
    next_partial = math.ceil((storage.xp_table[Level+1] - NextLevel) * pbvalue)
	end
	
return xp_to_next_level + next_partial
end


function CalculateXP_PERCENT_CURRENT_LV(playername,Perc)

local Level = storage.personalxp.Level[playername] 
local GainXP = 0

if Level<storage.setting_max_player_level then
	local NextLevel = storage.xp_table[Level]
	local PriorLVXP = 0
	if Level>1 then PriorLVXP = storage.xp_table[Level-1] end
	GainXP = math.ceil((NextLevel - PriorLVXP) * Perc)
	end

return GainXP
end


  
function UpdatePanel(player, skills_changed)
local top = player.gui.top.chartopframe
local tab = top and top.visible and top.tabtopframexp
if tab then
	tab.chartoplvtxt.caption = {'actual_lv',storage.personalxp.Level[player.name]}
	tab.TopXPbar.value = CalculateXP_PB(player.name)
end
if player.gui.screen["char-panel"] then stats_gui.refresh_char(player, skills_changed) end

end


function close_char_panel(player)
local frame = player.gui.center["char-panel"] or player.gui.screen["char-panel"]
if frame then frame.destroy() end
end

-- I and the RPG button: open the journal on the character pages, or close it.
function open_close_char_gui(player)
local frame = player.gui.center["char-panel"] or player.gui.screen["char-panel"]
if frame then close_char_panel(player) else stats_gui.open(player, "char") end
end



-- Opens the RPG window (or rebuilds it) on the remembered tab. The window itself, its side menu
-- and all its pages, the character pages included, live in scripts/stats/gui.lua.
function expand_char_gui(player)
local old = player.gui.center["char-panel"]
if old then old.destroy() end
stats_gui.open(player)
end



local UpdatePlayerLvStats = attributes.restore


function CopyPlayerStats(name)
local player = game.players[name]
if player and player.valid then
	local character_attribs = attributes.copy(player.character or player.cutscene_character)
	
	local rpg_stats = {storage.personalxp.Level[name],
					   storage.personalxp.XP[name],
					   storage.personalxp.Death[name],
					   storage.personalxp.opt_Pick_Extender[name],
					   storage.personal_kill_units[name],
					   storage.personal_kill_spawner[name],
					   storage.personal_kill_turrets[name],
						}
	for k=1,#storage.Player_Attributes do
		local attrib = storage.Player_Attributes[k]
		table.insert(rpg_stats, storage.personalxp[attrib][name] )
		end
	return {character_attribs=character_attribs, rpg_stats=rpg_stats}
	end
end


function PastePlayerStats(name,status)
local player = game.players[name]
if player and player.valid and status then
	local rpg_stats = status.rpg_stats
	if type(rpg_stats) ~= "table" or type(rpg_stats[4]) ~= "boolean" then return end
	for i = 1, #storage.Player_Attributes + 7 do
		if i ~= 4 and type(rpg_stats[i]) ~= "number" then return end
	end
	if not storage.xp_table[rpg_stats[1]] then return end
	attributes.paste(player, status.character_attribs)
	storage.personalxp.Level[name] = rpg_stats[1]
    storage.personalxp.XP[name]    = rpg_stats[2]
    storage.personalxp.Death[name] = rpg_stats[3]
    storage.personalxp.opt_Pick_Extender[name] = rpg_stats[4]
    storage.personal_kill_units[name] = rpg_stats[5]
    storage.personal_kill_spawner[name] = rpg_stats[6]
    storage.personal_kill_turrets[name] = rpg_stats[7]
				
	for k=1,#storage.Player_Attributes do
		local attrib = storage.Player_Attributes[k]
		storage.personalxp[attrib][name] = rpg_stats[k+7]
		end
	UpdatePanel(player, true)
	end
end

local function LevelUPPlayer(player, button)
	local skill = attributes.spend(player, button, SumPointSpent)
	if skill then
		script.raise_event(on_player_updated_status, {player_index = player.index,
			player_level = storage.personalxp.Level[player.name], attribute = skill})
	end
end




script.on_nth_tick(60 * 5,function (event)
XP_UPDATE_tick()
check_respawned_players()
end)




function check_respawned_players()
	local pending = storage.handle_respawn
	for name, died in pairs(pending) do
		if died then
			local player = game.players[name]
			local body = player and player.valid and player.character
			if not player then pending[name] = nil
			elseif body and body.valid then
				pending[name] = nil
				UpdatePlayerLvStats(player)
			end
		else
			pending[name] = nil -- Completed entries from older saves.
		end
	end
end

function Cria_Player(event) 
local player = game.players[event.player_index]
SetupPlayer(player,true)
premium.on_player_joined(player)
end


function on_force_created(event) 
stats.on_force_created(event.force)
local name = event.force.name
SetForceValues(name)
end


function onPlayerJoin(event)
local player = game.players[event.player_index]
CheckPlayer(player)
InitPlayerGui(player)
premium.on_player_joined(player)
end


function On_Init() 
stats.on_init()
XPModSetup()
premium.on_init()
end


function on_configuration_changed(data)
XPModSetup()
premium.on_configuration_changed()
end

script.on_event(defines.events.on_player_created, Cria_Player)
script.on_event(defines.events.on_player_joined_game, onPlayerJoin)
script.on_event(defines.events.on_runtime_mod_setting_changed, ReadRunTimeSettings)

--script.on_event(defines.events.on_tick, on_tick )
script.on_event(defines.events.on_force_created,on_force_created)
script.on_event(defines.events.on_forces_merging, function(event)
	stats.on_forces_merging(event)
	local from, to = event.source.name, event.destination.name
	local transfer = storage.XP[to] ~= nil and not is_sandbox_force(from) and not is_sandbox_force(to)
	for _, key in ipairs({'kills_spawner','kills_units','kills_worms','XP','XP_GANHO','XP_TECH','XP_KILL_HP'}) do
		local values = storage[key]
		if transfer then values[to] = (values[to] or 0) + (values[from] or 0) end
		values[from] = nil
	end
	for _, key in ipairs({'XP_LEVEL','XP_LEVEL_MIN','XP_MAX_PLAYTIME','XP_AVG_PLAYTIME'}) do storage[key][from] = nil end
end)
script.on_configuration_changed(on_configuration_changed)
script.on_init(On_Init)
script.on_event("key-I", function(event) open_close_char_gui(game.players[event.player_index]) end)
script.on_load(stats.on_load)

-- Alt+I: the RPG window on the last statistics tab; pressed again on a statistics tab, it closes.
script.on_event("rpg-open-stats", function(event)
	local player = game.players[event.player_index]
	local st = stats.player(player.index)
	if player.gui.screen["char-panel"] and st.tab ~= "char" then
		close_char_panel(player)
	else
		stats_gui.open(player, st.stats_tab or "passport")
	end
end)

script.on_event(defines.events.on_gui_closed, function(event)
	local player = game.get_player(event.player_index)
	if player then stats_gui.on_closed(event, player) end
end)
script.on_event(defines.events.on_string_translated, stats_gui.on_translated)
script.on_event(defines.events.on_player_changed_position, stats.on_moved)
local function display_changed(event)
	local player = game.get_player(event.player_index)
	if player then stats_gui.on_display_changed(player) end
end
script.on_event(defines.events.on_player_display_resolution_changed, display_changed)
script.on_event(defines.events.on_player_display_scale_changed, display_changed)

-- Statistics counters. Building events are filtered to the few milestone entity types.
local milestone_filters = stats.build_filters()
script.on_event(defines.events.on_built_entity, stats.on_built, milestone_filters)
script.on_event(defines.events.on_robot_built_entity, stats.on_built, milestone_filters)
script.on_event(defines.events.script_raised_built, stats.on_built, milestone_filters)
script.on_event(defines.events.script_raised_revive, stats.on_built, milestone_filters)
script.on_event(defines.events.on_player_crafted_item, stats.on_crafted)
script.on_event(defines.events.on_resource_depleted, stats.on_resource_depleted)
-- First products and ruins must also be detected when nobody opens the journal.
script.on_nth_tick(60 * 60 * 10, function(event)
	if event.tick > 0 then stats.on_poll() end
end)
script.on_event({defines.events.on_surface_cleared, defines.events.on_surface_deleted}, function(event)
	stats.on_surface_cleared(event.surface_index)
end)
script.on_event(defines.events.on_player_changed_force, function(event)
	local player = game.get_player(event.player_index)
	if player then stats_gui.on_force_changed(player) end
end)
-- Only deletion ends this character's pending work. A disconnected player can still respawn.
script.on_event(defines.events.on_pre_player_removed, function(event)
	local player = game.get_player(event.player_index)
	if not player then return end
	local name = player.name
	if storage.handle_respawn then storage.handle_respawn[name] = nil end
	if storage.last_critical_effect_from then storage.last_critical_effect_from[name] = nil end
end)
script.on_event(defines.events.on_player_removed, function(event)
	if storage.rpg_restored then storage.rpg_restored[event.player_index] = nil end
	stats.on_player_removed(event.player_index)
	premium.on_player_removed(event.player_index)
end)

-- Premium BnL: calendar, alarms, the rest reminder and the pinned window.
script.on_nth_tick(60, premium.on_nth_tick)
script.on_event(defines.events.on_singleplayer_init, premium.on_game_loaded)
script.on_event(defines.events.on_multiplayer_init, premium.on_game_loaded)
script.on_event(defines.events.on_gui_text_changed, premium.on_text_changed)
script.on_event(defines.events.on_gui_confirmed, premium.on_confirmed)
script.on_event(defines.events.on_gui_selection_state_changed, premium.on_selection_changed)
script.on_event(defines.events.on_gui_value_changed, premium.on_value_changed)
script.on_event(defines.events.on_gui_checked_state_changed, function(event)
	local el = event.element
	if not (el and el.valid) then return end
	if el.name ~= 'cb_pick_extender' then return premium.on_checked_changed(event) end
	if el.get_mod() ~= script.mod_name then return end
	local player = game.get_player(event.player_index)
	if not player then return end
	local options = storage.personalxp.opt_Pick_Extender
	local old = options[player.name] or false
	if not player.character then el.state = old; return end
	if old ~= el.state then
		attributes.pickup(player.character, el.state)
		options[player.name] = el.state
	end
end)
script.on_event(defines.events.on_gui_location_changed, premium.on_location_changed)


-- closes panel when player open inventory E
script.on_event(defines.events.on_gui_opened, function(event)
if event.gui_type and event.gui_type ==defines.gui_type.controller then
	close_char_panel(game.players[event.player_index])
	end
end)






local function on_gui_click(event)
local element = event.element
if element and element.valid and element.get_mod() == script.mod_name then
local player = game.get_player(event.player_index)
if not player then return end
local name = element.name
if premium.on_click(event, player) then return end
if stats_gui.on_click(event, player) then return end

    if (name == "btcharxp") then open_close_char_gui(player)
    elseif (name == "rpg_bt_edittag")then

		local tagfield = element.parent.ctag_field
		local text =tagfield.text
		
		if tagfield.visible then
			tagfield.visible = false
			element.sprite = "utility/rename_icon"
			if player.tag~=text then 
				player.tag = text
				player.print({"",{'player_tag'}, ': ', text})
				end
			else
			tagfield.visible = true
			element.sprite = "utility/check_mark_green"
			end
	
	elseif string.sub(name,1,6)=='btLVU_' then
		if player.character and player.character.valid then
		LevelUPPlayer(player,name)
		if player.valid then stats_gui.refresh_char(player, true) end
		end
	
	elseif name == "bt_destroy_my_parent" then if element and element.parent then element.parent.destroy() end
	elseif name == "rpg_bt_close" then element.parent.parent.destroy()
	
	end
end
end
script.on_event(defines.events.on_gui_click, on_gui_click)



script.on_event(defines.events.on_player_respawned, function(event)
local player = game.players[event.player_index]
if player.character then
	storage.handle_respawn[player.name] = nil
	UpdatePlayerLvStats(player)
	UpdatePanel(player, true)
end
end)


script.on_event(defines.events.on_pre_player_died, function(event)
local player = game.players[event.player_index]
local name = player.name
stats.on_player_died(player, event.cause)
storage.personalxp.Death[name] = (storage.personalxp.Death[name] or 0) + 1
storage.handle_respawn[name] = true
local XP = storage.personalxp.XP[name]
local Level = storage.personalxp.Level[name]
local NextLevel, XP_ant
if type(Level) == "number" and type(storage.xp_table) == "table" then
	NextLevel = storage.xp_table[Level]
	if Level == 1 then XP_ant = 0 else XP_ant = storage.xp_table[Level-1] end
end
-- Keep death/respawn tracking even if damaged RPG state prevents a safe penalty.
if type(XP) ~= "number" or type(NextLevel) ~= "number" or type(XP_ant) ~= "number" then
	log("paranoidal-CodexRPG: skipped death XP penalty for player " .. player.index .. ": invalid XP or level thresholds")
	return
end
local Penal = math.floor((XP-XP_ant)*storage.setting_death_penal/100)
if Penal>0 then 
storage.personalxp.XP[name] = storage.personalxp.XP[name]-Penal
player.print({"", {'xp_lost'}, RPG_format_number(Penal)}, {color = colors.lightred})
end

end)




function GetXPByKill(entity,killer,force)
if is_sandbox_force(force) or (entity and entity.valid and is_sandbox_surface(entity.surface)) then return end
if force then
if storage.setting_allow_xp_by_kill then
if not storage.last_overkill or (storage.last_overkill and storage.last_overkill~=entity) then

if entity and entity.valid then
local XP = entity.prototype.get_max_health()
local player , plname

if killer and killer.valid then 
	if killer.is_player() then player=killer 
	else
		if killer.type and killer.type == 'character' then
			player=killer.player  
			force=killer.force
			end
		end
	end

if player then plname=player.name end

local nforce=force.name

if force ~= entity.force and (not force.get_friend(entity.force)) then

if entity.type == 'character' then XP = XP * 4
	elseif entity.type == 'unit' then
		storage.kills_units[nforce] = storage.kills_units[nforce] + 1
		if player then storage.personal_kill_units[plname]=storage.personal_kill_units[plname]+1 end
		elseif entity.type == 'unit-spawner' then
		XP = XP * 3
		storage.kills_spawner[nforce] = storage.kills_spawner[nforce] +1
		if player then storage.personal_kill_spawner[plname]=storage.personal_kill_spawner[plname]+1 end
		elseif entity.type == 'turret' then
		storage.kills_worms[nforce] = storage.kills_worms[nforce] +1
		if player then storage.personal_kill_turrets[plname]=storage.personal_kill_turrets[plname]+1 end
		XP = XP * 2
		end
	
--	if XP > 999999 then XP=999999 end
	XP = math.ceil((1+force.get_evolution_factor("nauvis")) * storage.XP_Mult * XP/3) 
	if XP<1 then XP=1 end

	local teamxp = true
		if plname then
			if storage.personalxp.XP[plname] then
				storage.personalxp.XP[plname] = storage.personalxp.XP[plname] + XP
				printXP(player,XP)
				teamxp = false
				end			
			end

		if teamxp and storage.XP_KILL_HP[nforce] then
			XP=math.ceil(XP/3)
			storage.XP_KILL_HP[nforce] = storage.XP_KILL_HP[nforce] +XP
			storage.XP[nforce] = storage.XP[nforce] + XP
			end

end
end
end
end
storage.last_overkill=nil
end
end


--- XP FOR KILL
script.on_event(defines.events.on_entity_died, function(event)
if not (event.force and event.force.valid and event.entity and event.entity.valid) then return end
stats.on_enemy_died(event)
if not event.entity.valid then return end

local force=event.force  -- force that kill
-- A vanished cause is no longer a personal recipient, just like a missing cause.
local killer = event.cause and event.cause.valid and event.cause or nil


--if event.entity.force.name == 'enemy' and force~='neutral' and force~='enemy' then --aliens
if killer and storage.kills_units[force.name] and event.entity.force~=game.forces.neutral then
	if event.entity.prototype and event.entity.prototype.get_max_health() > 0 and (not force.get_friend(event.entity.force)) then

		if killer.type=='car' then
			local occupant = killer.get_driver() or killer.get_passenger()
			if occupant and occupant.valid then killer = occupant end
		end
		GetXPByKill(event.entity,killer,force)
		end
	end

if not killer then
   if storage.kills_units[force.name] and event.entity.force~=game.forces.neutral then
   GetXPByKill(event.entity,killer,force)
   end end

end,
 {{filter = "type", type = "unit"}, {filter = "type", type = "unit-spawner"}, 
		{filter = "type", type = "spider-vehicle"},
		{filter = "type", type = "car"},{filter = "type", type = "electric-turret"}, 
		{filter = "type", type = "artillery-turret"}, {filter = "type", type = "ammo-turret"},  
		{filter = "type", type = "fluid-turret"}, {filter = "type", type = "turret"}, 
		{filter = "type", type = "character"}}
		) -- event filters 



function create_crithit_effect(entity,level,damage)
if string.find(entity.type, 'unit') or entity.type == 'character' or entity.type == 'turret' then
	create_blood_particles(entity.surface, 300+level*10, entity.position,2+level/10)
	create_guts_particles(entity.surface, 40 + level*2, entity.position,2+level/10)
	else
	create_remnants_particles(entity.surface, level, entity.position,1+level/10)
	end
entity.surface.play_sound{path='utility/axe_fighting',position=entity.position,volume_modifier=1}
if storage.setting_print_critical then
flying_text(entity.surface, entity.position, math.ceil(damage), colors.red)
end
end

local crit = false
if crit == true then 
-- damage bonus,  criticals , natural armor
script.on_event(defines.events.on_entity_damaged, function(event)
local entity = event.entity
local damage_type = event.damage_type
local original_damage_amount = event.original_damage_amount
local cause = event.cause


if cause and cause.valid and entity and entity.valid and entity.health>0 and damage_type and original_damage_amount then
	
	-- NATURAL ARMOR
	if event.final_damage_amount>0 and entity.type == 'character' then
		local player = entity.player
		if player and player.valid then
			local armor_lv = storage.personalxp.LV_Armor_Bonus[player.name]
			if armor_lv>0 then
				local bonus = (storage.RPG_Bonus.LV_Armor_Bonus * armor_lv)
				local recover = event.final_damage_amount*bonus/100
				entity.health = entity.health + recover
				end
			end
		end

	-- DAMAGE BONUS 
	if cause.type == 'character' and damage_type.name~='poison' and damage_type.name~='cold' then
		local player = cause.player
		if player and player.valid then
		local dmg_lv = storage.personalxp.LV_Damage_Bonus[player.name]	
		local critical_lv = storage.personalxp.LV_Damage_Critical[player.name]
		local new_damage = original_damage_amount
		if dmg_lv>0 then
			local bonus = 1+ (storage.RPG_Bonus.LV_Damage_Bonus * dmg_lv/100)
			new_damage = original_damage_amount * bonus
			end
		
		-- CRITICAL HITS
		if critical_lv>0 and (string.find(entity.type, 'unit') or string.find(entity.type, 'turret') or entity.type=='car' 
			or entity.type=='character' or entity.type=='spider-vehicle')  then
		local proba = 100
		if damage_type.name=='fire' then proba=proba*60 end --because damage per tick
		if math.random(proba)<=critical_lv * storage.RPG_Bonus['LV_Damage_Critical'] then
			new_damage = math.ceil(new_damage * (5 + critical_lv/2))
			
			if (not storage.last_critical_effect_from[player.name]) or storage.last_critical_effect_from[player.name]+60*stg_critical_interval<game.tick then
				storage.last_critical_effect_from[player.name]=game.tick 
				create_crithit_effect(entity,critical_lv,new_damage)
				end
			end
			end
		
		if new_damage > original_damage_amount then 
			local dif = new_damage - original_damage_amount
			if entity.health < dif then  -- give kill xp to player because the extra damage will kill entity
				GetXPByKill(entity,cause,cause.force)
				storage.last_overkill = event.entity
				end
			if entity.valid then 
				entity.health = entity.health + event.final_damage_amount
				entity.damage(new_damage,player.force,damage_type.name)	-- this fires the event again	
				end
			end
		end
		end
	
	end
	

end,  {{filter = "type", type = "unit"}, {filter = "type", type = "unit-spawner"}, 
		{filter = "type", type = "wall"}, {filter = "type", type = "gate"}, {filter = "type", type = "spider-vehicle"},
		{filter = "type", type = "car"},{filter = "type", type = "electric-turret"}, 
		{filter = "type", type = "artillery-turret"}, {filter = "type", type = "ammo-turret"},  
		{filter = "type", type = "fluid-turret"}, {filter = "type", type = "turret"}, 
		{filter = "type", type = "character"}}) -- event filters 
end



-- XP by research
script.on_event(defines.events.on_research_finished, function(event)
stats.on_research_finished(event)
if not event.by_script and storage.setting_allow_xp_by_tech and game.tick > 3600 * 2 then

if event.research.force then
	local force = event.research.force.name
	if force~='neutral' and force~='enemy' and not is_sandbox_force(force) then
	if storage.XP_TECH[force] then
		local techXP = event.research.research_unit_count * #event.research.research_unit_ingredients
		techXP = math.ceil(storage.XP_Mult * techXP * (1+ (6*game.forces["enemy"].get_evolution_factor("nauvis"))))		
		storage.XP_TECH[force] = storage.XP_TECH[force]  +techXP
		storage.XP[force] = storage.XP[force]  +techXP 
		end
	end
	end
end
end)



-- XP by Rocket
script.on_event(defines.events.on_rocket_launched, function(event)
if storage.setting_allow_xp_by_rocket then
local rocket = event.rocket
local silo = event.rocket_silo
local source = rocket and rocket.valid and rocket or silo
if not (source and source.valid) then return end
local force = source.force
local XP
if is_sandbox_force(force) or is_sandbox_surface(source.surface) or (silo and silo.valid and is_sandbox_surface(silo.surface)) then return end
stats.on_rocket_launched(force)

	for p, PL in pairs (force.connected_players) do 
		local r_count = storage.personalxp.rocketsXP_count[PL.name]
		if r_count == nil then r_count=0 end
		XP = math.ceil(storage.XP_Mult * storage.personalxp.XP[PL.name]/(5+(r_count*2))) --20% inicial
		storage.personalxp.XP[PL.name] = storage.personalxp.XP[PL.name] + XP
		printXP(PL,XP)
		storage.personalxp.rocketsXP_count[PL.name] = r_count+1
	end
end
end)


--- XP FOR Mining rocks, trees
function XPByMiningRT(player,ent)
if not (player and player.valid and ent and ent.valid and storage.personalxp.Level[player.name]) then return end
if is_sandbox_force(player.force) or is_sandbox_surface(ent.surface) then return end
local XP = ent.prototype.get_max_health() / (ent.type == 'tree' and 100 or 400)


if XP>0 then
   local plname = player.name
   XP = math.ceil(XP * storage.personalxp.Level[plname] * storage.XP_Mult)
   storage.personalxp.XP[plname] = storage.personalxp.XP[plname] + XP
   printXP(player,XP)
   end

end


script.on_event(defines.events.on_player_mined_entity, function(event)
if storage.setting_allow_xp_by_mining then
local player = game.players[event.player_index]	
local ent = event.entity
if not (player and player.valid and ent and ent.valid) then return end
if is_sandbox_force(player.force) or is_sandbox_surface(ent.surface) then return end
local name= ent.name

if ent.type=='tree' or (ent.type=='simple-entity' and name:find('rock')) then 
	stats.on_nature_mined(player, ent.type)
	XPByMiningRT(player,ent)
	end
end
end,
 {{filter = "type", type = "tree"}, {filter = "type", type = "simple-entity"}}
)













-- INTERFACE  --
--------------------------------------------------------------------------------------
-- /c remote.call("RPG","TeamXP","player",1150)
local interface = {}
local function finite(n) return type(n) == 'number' and n > -math.huge and n < math.huge end
local function known_player(name)
	return type(name) == 'string' and storage.personalxp.XP[name] ~= nil and storage.personalxp.Level[name] ~= nil
end

-- Give XP to Team (may be negative)
function interface.TeamXP(forcename,XP)
if not (finite(XP) and storage.XP[forcename] and game.forces[forcename]) then return end
storage.XP[forcename] = storage.XP[forcename] + XP
XP_UPDATE_tick()
end

-- Give XP to a player (may be negative)
function interface.PlayerXP(playername,XP)
if not (known_player(playername) and finite(XP)) then return end
storage.personalxp.XP[playername] = storage.personalxp.XP[playername] + XP
printXP(game.players[playername],XP)
XP_UPDATE_tick()
end

-- Give a fixed XP multiplyed by player level (may be negative)
function interface.PlayerXPPerLevel(playername,XP)
if not (known_player(playername) and finite(XP)) then return end
storage.personalxp.XP[playername] = storage.personalxp.XP[playername] + (XP * storage.personalxp.Level[playername])
XP_UPDATE_tick()
end

-- Player gain one level
function interface.PlayerGainLevel(playername)
if known_player(playername) then
	local XP = CalculateXP_GAIN_LV(playername)
	storage.personalxp.XP[playername] = storage.personalxp.XP[playername] + XP
	XP_UPDATE_tick()
end
end


-- Give player XP % of his current XP level bar   - perc=0 to 1, eg 0.25
function interface.PlayerXPPercCurrentBar(playername,Perc)
if known_player(playername) and finite(Perc) then
	local XP = CalculateXP_PERCENT_CURRENT_LV(playername,Perc)
	storage.personalxp.XP[playername] = storage.personalxp.XP[playername] + XP
	printXP(game.players[playername],XP)
	XP_UPDATE_tick()
end
end



-- Give player XP % of his own XP
function interface.PlayerXPPerc(playername,Perc)
if not (known_player(playername) and finite(Perc)) then return end
local XP = math.ceil(storage.personalxp.XP[playername]*Perc/100) 
storage.personalxp.XP[playername] = storage.personalxp.XP[playername] + XP
printXP(game.players[playername],XP)
XP_UPDATE_tick()
end

-- Penalty XP for a % of his own XP
function interface.PlayerXPPenalPerc(playername,Perc)
if not (known_player(playername) and finite(Perc)) then return end
storage.personalxp.XP[playername] = storage.personalxp.XP[playername] - math.ceil(storage.personalxp.XP[playername]*Perc/100) 
XP_UPDATE_tick()
end


-- Give all force players a XP% of his own XP
function interface.TeamXPPerc(forcename,Perc)
if not (finite(Perc) and storage.XP[forcename] and game.forces[forcename]) or is_sandbox_force(forcename) then return end
local XP
	for p, PL in pairs (game.forces[forcename].connected_players) do 
		XP = math.ceil(storage.personalxp.XP[PL.name]*Perc/100) 
		storage.personalxp.XP[PL.name] = storage.personalxp.XP[PL.name] + XP
		printXP(PL,XP)
	end
XP_UPDATE_tick()
end

-- Used only for compatibility with other mods
function interface.OtherEventsByPlayer(player,event_name,parameter)
if not (player and player.valid) then return end
if event_name=='mine_rock' then
   XPByMiningRT(player,parameter)
   end
if event_name=='adjust_player_stats' then
   attributes.adjust(player,parameter)
   end
end


function interface.ResetAll()
ResetAll()
end


interface.CopyPlayerStats = CopyPlayerStats

-- Base statistics: the last snapshot of a force (nil until a statistics tab was opened once) and a
-- request to rebuild it (spread over the next ticks, see scripts/stats/data.lua).
function interface.get_base_snapshot(forcename)
	local force = game.forces[forcename]
	return force and stats.get_snapshot(force.index)
end

-- Milestones ({id = {tick, player, entity} or {before = true}}) and kills by cause of a force.
function interface.get_base_counters(forcename)
	local force = game.forces[forcename]
	if not force then return nil end
	local f = stats.force(force.index)
	return {milestones = f.milestones, kills_by = f.kills_by}
end

function interface.refresh_base_snapshot(forcename)
	local force = game.forces[forcename]
	return force and stats.request(force, true) or false
end
function interface.PastePlayerStats(playername,stats)
PastePlayerStats(playername,stats)
end











local function command_player(event)
	if event.player_index then return game.get_player(event.player_index) end
	local message = '/' .. event.name .. ': запустите команду от имени игрока в игре.'
	localised_print(message)
	rcon.print(message)
end

commands.add_command('rpg-reset-points', {'rpg-command-refund'}, function(event)
local player = command_player(event)
if player and player.admin then
	ResetPointSpent()
	game.print({'rpg-points-refunded'})
	end
end)
commands.add_command('rpg-reset-all', {'rpg-command-reset'}, function(event)
local player = command_player(event)
if player and player.admin then
	ResetAll()
	game.print({'xp_reset_altert'})
	end
end)
commands.add_command('rpg-players-list', {'players-list'}, function(event)
local player = command_player(event)
if player then ListAll(player) end
end)
commands.add_command('rpg-listXPTable', {'rpg-xp-table'}, function(event)
local player = command_player(event)
if player then ListXPTable(player) end
end)











--[[ HOW TO subscribe to my 2 events below:
	script.on_event(remote.call("RPG", "get_on_player_updated_status"), function(event)
		--do your stuff
	end)
	WARNING: this has to be done within on_init and on_load, otherwise the game will error about the remote.call
	
	if your dependency on my mod is optional, remember to check if the remote interface exists before calling it:
	if remote.interfaces["RPG"] then
		--interface exists
	end]]
	
function interface.get_on_player_updated_status()
return on_player_updated_status
end
		-- Returns :
		-- event.player_index = Index of the player that upgraded an attribute
		-- event.player_level = Player current XP Level
		-- event.attribute    = The attribute that was upgraded

function interface.get_on_player_level_up()
return on_player_level_up
end
		-- Returns :
		-- event.player_index = Index of the player that has just leveled up
		-- event.player_level = Player current XP Level


--other mods
--jetpack
function interface.on_character_swapped(event)
local new_character = event.new_character
local old_character = event.old_character
if new_character and new_character.valid then 
	local player = new_character.player
	if player and player.valid and player.character == new_character and new_character ~= old_character then
		UpdatePlayerLvStats(player, true)
		
		
		end
	end
end

function interface.get_potions_list()
return {}
end


-- Gifts `levels` levels of an attribute (e.g. "LV_Health_Bonus", "LV_Inv_Bonus") to a player: they
-- cost no skill points and survive /rpg-reset-points. Applied to the character at once, also to the
-- character kept aside during a cutscene. Returns true when given.
function interface.gift_levels(player_index, attrib, levels)
	local player = game.get_player(player_index)
	levels = math.floor(tonumber(levels) or 0)
	if not (player and player.valid and levels > 0 and storage.RPG_Bonus and storage.RPG_Bonus[attrib]) then return false end
	local name = player.name
	local known = false
	for k=1,#storage.Player_Attributes do
		if storage.Player_Attributes[k] == attrib then known = true break end
		end
	if not (known and storage.personalxp[attrib]) then return false end
	storage.rpg_gifted = storage.rpg_gifted or {}
	storage.rpg_gifted[attrib] = storage.rpg_gifted[attrib] or {}
	storage.rpg_gifted[attrib][name] = Gifted(attrib, name) + levels
	storage.personalxp[attrib][name] = (storage.personalxp[attrib][name] or 0) + levels
	local character = player.character or player.cutscene_character
	attributes.change(character, attrib, levels)
	UpdatePanel(player, true)
	return true
end

remote.add_interface("RPG", interface )

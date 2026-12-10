

require("util")
require "__mferrari_lib__/mf_lib"
require "__mferrari_lib__/particles"
local ticks_1_s  =    60
local format_number = util.format_number
local site_copies = require("site-copies")

-- CUSTOM EVENT HANDLING --
-- if your mod creates the stage 1 construction site via script, you should add the "raise_built=true" to your create_entity, so here
-- it will fire the script_raised_built event
-- A custom event is raised upon each finished construction stage, named "on_silo_stage_finished"
--(remote interface is lower in the file, there I describe how to subscribe to my event)
local on_silo_stage_finished = script.generate_event_name() --uint  returns event.created_entity



function ModSetup()
ReadRunTimeSettings(event)
if storage.rsc_silo_under_construction==nil then storage.rsc_silo_under_construction={} end
storage.automated_forces = storage.automated_forces or {}
storage.st_insert_material_work = settings.startup["rsc-st-work-for-insert-material"].value
storage.st_remove_stone_work    = settings.startup["rsc-st-work-for-remove-stone"].value
storage.st_not_removable_silo   = settings.startup["rsc-st-not-removable-silo"].value
storage.st_not_removable_site   = settings.startup["rsc-st-not-removable-site"].value
storage.st_dont_place_tiles     = settings.startup["rsc-st-dont-place-tiles"].value
storage.st_enable_se_cargo = false
storage.st_enable_se_probe = false
storage.skip_construction_stage = storage.skip_construction_stage or {}

if settings.startup["rsc-st-enable-se-cargo-silo"] then storage.st_enable_se_cargo =settings.startup["rsc-st-enable-se-cargo-silo"].value end
if settings.startup["rsc-st-enable-se-probe-silo"] then storage.st_enable_se_probe =settings.startup["rsc-st-enable-se-probe-silo"].value end

for _, force in pairs(game.forces) do
	if force.technologies then
		if force.technologies['rocket-silo'] and force.technologies['rocket-silo'].researched then 
			force.recipes['rsc-excavation-site'].enabled = true
			end
		if force.technologies['se-rocket-launch-pad'] and force.technologies['se-rocket-launch-pad'].researched then 
			if storage.st_enable_se_cargo then force.recipes['rsc-serlp-excavation-site'].enabled=true end
			force.recipes['se-rocket-launch-pad'].enabled = not storage.st_enable_se_cargo
			end
		if force.technologies['se-space-probe'] and force.technologies['se-space-probe'].researched then 
			if storage.st_enable_se_probe then force.recipes['rsc-sesprs-excavation-site'].enabled=true end
			force.recipes['se-space-probe-rocket-silo'].enabled = not storage.st_enable_se_probe
			end
		end
	end
end


function ReadRunTimeSettings(event)
local alt = settings.global["rsc-only-in-alt-mode"].value
if storage.st_only_in_alt_mode ~= alt then
	storage.st_only_in_alt_mode = alt
	for _, site in ipairs(storage.rsc_silo_under_construction or {}) do
		if site.bar_back and site.bar_back.valid then site.bar_back.only_in_alt_mode = alt end
		if site.progress_bar and site.progress_bar.valid then site.progress_bar.only_in_alt_mode = alt end
	end
end
storage.st_fill_concrete = settings.global["rsc-fill-concrete"].value
end
script.on_event(defines.events.on_runtime_mod_setting_changed, ReadRunTimeSettings)

function On_Init() 
ModSetup()
end

function on_configuration_changed(data)
ModSetup()
validate_all_silos()
end
script.on_configuration_changed(on_configuration_changed)
script.on_init(On_Init)


-- Paranoidal: the silo and its construction stages are never defective (ic-more-qualities defects
-- "ic-defect-N"); a defective quality is replaced by normal, positive qualities are kept.
local function site_quality(quality)
if quality == nil then return nil end
local name = type(quality) == "string" and quality or quality.name
if string.sub(name, 1, 10) == "ic-defect-" then return "normal" end
return name
end


function validate_all_silos() 
local list = storage.rsc_silo_under_construction
for k = #list, 1, -1 do
	local silo_data = list[k]
	local silo = silo_data.silo
	if silo and silo.valid then 
		if not silo_data.stage then 
			local stage=1
			if string.find(silo.name,"stage2") then stage=2
			elseif string.find(silo.name,"stage3") then stage=3
			elseif string.find(silo.name,"stage4") then stage=4
			elseif string.find(silo.name,"stage5") then stage=5
			elseif string.find(silo.name,"stage6") then stage=6
			end
			silo_data.stage = stage
			end
		else
		table.remove (list,k)
		end
	end
end



local function FillWith(surface,position,area,withwhat)
if (not storage.st_dont_place_tiles) and (not remote.interfaces["warptorio2"]) then
if remote.interfaces["space-exploration"] then 
	local Zone = remote.call("space-exploration", "get_zone_from_name", {zone_name = surface.name})
	if Zone then 
		local zone_index = Zone.index
		local is_space = remote.call("space-exploration", "get_zone_is_space", {zone_index = zone_index})
		if is_space then return end
		end
	end

local solo = {}

	local X = position.x
	local Y = position.y
	
	local x1,x2 = X-area , X+area
	local y1,y2 = Y-area , Y+area
	for y=y1,y2 do
		for x=x1,x2 do
		table.insert(solo, {name=withwhat, position={x=x, y=y}}) 
		end
	end

if #solo>0 then
	surface.set_tiles(solo)
	end
end	
end




local function inside_factory(surface)
	local api = remote.interfaces["factorissimo"]
	return api and api.is_factorissimo_surface and remote.call("factorissimo", "is_factorissimo_surface", surface)
end

local function create_replacement_stage(surface, name, position, force, quality, previous_unit, keep_indestructible)
	local entity = surface.create_entity{name = name, position = position, force = force, quality = quality}
	if not (entity and entity.valid) then return nil end
	if keep_indestructible then entity.destructible = false end
	local re2 = remote.interfaces["RocketExplosions2"]
	if previous_unit and re2 and re2.transfer_stage_protection then
		local transferred, keep = remote.call("RocketExplosions2", "transfer_stage_protection", previous_unit, entity)
		if transferred and keep then keep_indestructible = true end
	end
	script.raise_script_built{entity = entity}
	if entity.valid then return entity, keep_indestructible end
end

function upgrade_construction_site(silo_data)
if silo_data.unpaid or silo_data.transfer then return end -- also applies to remote upgrades

local silo=silo_data.silo
if silo and silo.valid then

-- A legacy indoor site may remain, but its successor would be refused as new construction.
-- Stop before placing tiles or retiring the paid stage, including calls from UpgradeConstruction.
if inside_factory(silo.surface) then return end

local stage=silo_data.stage
local quality=site_quality(silo.quality)
local name=silo.name
local upgrade_to
local last_user = silo.last_user
local final_building = 'rocket-silo'  -- default

if silo_data.final_building ~= nil then final_building=silo_data.final_building end

local work = storage.st_insert_material_work
local position=silo.position
local surface=silo.surface
local force=silo.force



if stage==6 then upgrade_to=final_building 
	else
	local next_stage = stage + 1

	if script.active_mods["space-age"] then --skip digging step on Aquilo
		if string.find(surface.name,"aquilo") then
			if next_stage==3 then next_stage=4 end
			end	
		end
	
	if in_list(storage.skip_construction_stage,next_stage) then 
		while next_stage<6 do
			next_stage=next_stage+1
			if not in_list(storage.skip_construction_stage,next_stage) then break end
			end
		end
	upgrade_to = string.gsub(name, "stage"..stage, "stage"..next_stage)
	if next_stage==3 then work = storage.st_remove_stone_work end
	
		if storage.st_fill_concrete and (not string.find(upgrade_to,"sesprs")) then  
			if next_stage==4 then
				if string.find(upgrade_to,"serlp") then FillWith(surface,position,6,'concrete') else FillWith(surface,position,5,'concrete') end
			elseif next_stage==6 then
				if string.find(upgrade_to,"serlp") then FillWith(surface,position,7,'concrete') FillWith(surface,position,6,'refined-hazard-concrete-left') else FillWith(surface,position,6,'concrete') FillWith(surface,position,5,'refined-hazard-concrete-left') end
			end 
		end
	stage=next_stage
	end


local previous_unit = silo.unit_number
local keep_indestructible = silo_data.keep_indestructible and not silo.destructible
if not silo.destroy() then return silo end
local new_stage, inherited_indestructible = create_replacement_stage(surface, upgrade_to, position, force, quality, previous_unit, keep_indestructible)
if not new_stage then return nil end

if math.random(0,1)==0 then CallFrenzyAttack(new_stage.surface,new_stage) end
if not new_stage.valid then return nil end
if last_user then new_stage.last_user = last_user end
local successor = new_stage
if upgrade_to ~= final_building then
	local next_record = {silo=new_stage,bar_back=nil,progress_bar=nil,work_value=work,final_building=final_building,
		stage=stage,keep_indestructible=inherited_indestructible}
	table.insert(storage.rsc_silo_under_construction, next_record)
	successor = check_construction_site(next_record)
	if new_stage.valid and storage.st_not_removable_site then new_stage.minable_flag=false end
elseif storage.st_not_removable_silo then
	new_stage.minable_flag=false
end
if new_stage.valid then script.raise_event(on_silo_stage_finished, {created_entity = new_stage}) end
if successor and successor.valid then return successor end
end
end




function check_construction_site(silo_data)
if site_copies.on_hold(silo_data) then return silo_data.silo end
local entity=silo_data.silo
local progress=entity.products_finished 
local max_progress=silo_data.work_value

if progress>=max_progress then 
	entity.disabled_by_script = true -- Factorio 2.1: LuaEntity::active is read-only
	if entity.get_output_inventory().get_item_count()<1 or in_list(storage.automated_forces,entity.force.name) then
		return upgrade_construction_site(silo_data)
		end
		
	end

local visible_to
if not in_list(storage.automated_forces,entity.force.name) then visible_to = {entity.force} end
local background = silo_data.bar_back
  if not (background and background.valid) then
  
    background = rendering.draw_line
    {
      color = {r = 1, b = 1, g = 1},
      width = 10,
      from = {entity=entity,offset = {-33/32, 1}},
      to = {entity=entity,offset = {33/32, 1}},
      surface = entity.surface,
      forces = visible_to,
	  only_in_alt_mode = storage.st_only_in_alt_mode
    }
    silo_data.bar_back = background
  end
  local progress_bar = silo_data.progress_bar
  local prog = (2 * (progress / max_progress)) - 1

  if not (progress_bar and progress_bar.valid) then
    progress_bar = rendering.draw_line
    {
      color = {r = 0, g = 1, b = 0},
      width = 8,
      from={entity=entity,offset = {-1, 1}},
      to = {entity=entity,offset = {prog, 1} },
      surface = entity.surface,
      forces = visible_to,
	  only_in_alt_mode = storage.st_only_in_alt_mode
    }
    silo_data.progress_bar = progress_bar
    silo_data.bar_fraction = prog
  elseif silo_data.bar_fraction ~= prog then
    progress_bar.to = {entity = entity, offset = {prog, 1}}
    silo_data.bar_fraction = prog
  end

if (entity.is_crafting() and entity.crafting_progress>0 and entity.crafting_progress<1) or (not visible_to)  then 
if (entity.energy>0 or (not visible_to)) then
	if (string.find(entity.name, 'stage1') or string.find(entity.name, 'stage3')) then 
		if math.random(5)==1 then create_remnants_particles(entity.surface, 8 + math.random(20), get_random_pos_near(entity.position,3),2) 
		elseif math.random(3)==1 then create_stone_particles(entity.surface, 8 + math.random(30), get_random_pos_near(entity.position,3),2) end
		end
	for x=1,2 do 
		local p = get_random_pos_near(entity.position,2)
		entity.surface.create_trivial_smoke{name='fire-smoke-on-adding-fuel', position=p} 
		entity.surface.create_trivial_smoke{name='turbine-smoke', position=p} 
		end
	end
	end
return entity
end

-- Paranoidal: walks the list backwards, so removing an invalid site does not skip the next one
-- (sites added during the walk are appended and checked on the next pass).
script.on_nth_tick(ticks_1_s, function (event)
	local list = storage.rsc_silo_under_construction
	for k = #list, 1, -1 do
		local silo_data = list[k]
		local silo = silo_data and silo_data.silo
		if silo and silo.valid then 
			check_construction_site(silo_data)
			else
			table.remove (list,k)
			end
		end
end)


function On_Built(event)
local ent = event.entity
local sufix = ''
local stage=1

if ent and ent.valid then
if string.sub(ent.name,1,15) == 'rsc-silo-stage1' then
	if site_copies.record(ent) then return end
	local surface = ent.surface
	-- Do not run any skip-stage replacement before Factorissimo can refuse the new placement.
	if inside_factory(surface) then return end
	local position = ent.position
	local quality=site_quality(ent.quality)
	local force=ent.force
	local player_index=event.player_index
	local final_building = 'rocket-silo'
	local work_value=storage.st_remove_stone_work
	if ent.name == 'rsc-silo-stage1-serlp' then final_building = 'se-rocket-launch-pad'  sufix='-serlp'
	   elseif ent.name == 'rsc-silo-stage1-sesprs' then final_building = 'se-space-probe-rocket-silo'  sufix='-sesprs' 
	   end
	
	-- if space explorarion mod present - if in orbit, then construction starts in stage 4 - no excavation required
	if remote.interfaces["space-exploration"] then
		local Zone = remote.call("space-exploration", "get_zone_from_name", {zone_name = surface.name})
		if Zone then 
			local zone_index = Zone.index
			local is_space = remote.call("space-exploration", "get_zone_is_space", {zone_index = zone_index})
			if is_space then
				ent.destroy()
				local stage4 = 'rsc-silo-stage4' .. sufix
				ent=surface.create_entity{name=stage4, force=force, position = position, raise_built=true,quality=quality}
				work_value=storage.st_insert_material_work	
				stage=4
				end
			end
	end


	if script.active_mods["space-age"] then --skip digging step on Aquilo
		if string.find(surface.name,"aquilo") then
			ent.destroy()
			local stage2 = 'rsc-silo-stage2' .. sufix
			ent=surface.create_entity{name=stage2, force=force, position = position, raise_built=true,quality=quality}
			work_value=storage.st_insert_material_work	
			stage=2
		end
	end
	
	if in_list(storage.skip_construction_stage,stage) then 
		while stage<6 do
			stage=stage+1
			if not in_list(storage.skip_construction_stage,stage) then break end
			end
		ent.destroy()
		local name = 'rsc-silo-stage' .. stage.. sufix
		ent=surface.create_entity{name=name, force=force, position = position, raise_built=true,quality=quality}  
		if stage==3 then work_value=storage.st_remove_stone_work else work_value=storage.st_insert_material_work end
		end


	if ent and ent.valid then 
		if player_index then ent.last_user = game.players[player_index] end
		local silo_data = 
			{
			silo=ent,
			bar_back=nil,
			progress_bar=nil,
			work_value=work_value,
			final_building=final_building,
			stage=stage,
			}
		table.insert (storage.rsc_silo_under_construction,silo_data)
		check_construction_site(silo_data)
		if storage.st_not_removable_site then ent.minable_flag=false end
		end
	end
end
end
--local build_events = {defines.events.on_built_entity, defines.events.on_robot_built_entity, defines.events.script_raised_built}
local filters = {{filter = "name", name = "rsc-silo-stage1"}, {filter = "name", name = "rsc-silo-stage1-serlp"}, {filter = "name", name = "rsc-silo-stage1-sesprs"}}
script.on_event(defines.events.on_built_entity, On_Built, filters) 
script.on_event(defines.events.on_robot_built_entity, On_Built, filters) 
script.on_event(defines.events.script_raised_built, On_Built,filters) 
script.on_event(defines.events.script_raised_revive, On_Built,filters)



script.on_event(defines.events.on_entity_cloned, site_copies.cloned)




local function upgrade_silos_now(force_name)
local tabcopy = table.deepcopy(storage.rsc_silo_under_construction)
local force 
if force_name then force = game.forces[force_name] end

	for k, silo_data in pairs (tabcopy) do 
	if silo_data.silo and silo_data.silo.valid and ((not force_name) or (force and silo_data.silo.force == force)) then
		upgrade_construction_site(silo_data)
		end
	end
end






-- GUI
local function on_gui_click(event) 
local shift_clicked = event.shift
local gui = event.element
local player = game.players[event.player_index]
if not (gui and gui.valid) then return end

if gui.name and gui.name~='' then
	if gui.name == "bt_destroy_my_parent" then gui.parent.destroy() 
	elseif gui.name == "bt_destroy_my_2parent" then gui.parent.parent.destroy() 
	end
end
end
script.on_event(defines.events.on_gui_click, on_gui_click)



-- /COMMAND  --
--------------------------------------------------------------------------------------
commands.add_command('rsc-totalcost', {'rsc-cost.title'}, function(event)
	local player = event.player_index and game.get_player(event.player_index)
	if event.player_index and not player then return end
	local text, totals, order = {}, {}, {}
	local function line(value)
		if player then text[#text + 1] = value else localised_print(value); rcon.print(value) end
	end
	local function heading(title)
		line(player and {'', '[font=default-large-bold][color=yellow]', title, '[/color][/font]'} or title)
	end
	local function material(kind, name, amount)
		local icon = player and ('[img='..kind..'/'..name..'] ') or ''
		line({'', player and format_number(amount) or tostring(amount), ' ', icon, prototypes[kind][name].localised_name})
	end
	for _, stage in ipairs({2, 4, 5, 6}) do
		if not in_list(storage.skip_construction_stage, stage) then
			heading({'rsc-cost.stage', stage})
			for _, ingredient in ipairs(prototypes.recipe['rsc-construction-stage'..stage].ingredients) do
				local kind, name = ingredient.type, ingredient.name
				local amount = ingredient.amount * storage.st_insert_material_work
				material(kind, name, amount)
				local key = kind..'/'..name
				if not totals[key] then order[#order + 1] = {kind, name, key} end
				totals[key] = (totals[key] or 0) + amount
			end
		end
	end
	heading({'rsc-cost.total'})
	for _, row in ipairs(order) do material(row[1], row[2], totals[row[3]]) end
	if player then create_message_board_gui_for_player(player, {'rsc-cost.title'}, nil, nil, text, 1) end
end)



-- INTERFACE  --
--------------------------------------------------------------------------------------
local interface = {}

-- The mover owns the native cargo and the actual retirement; RSC only transfers
-- its paid registration. Never infer a successful move from a later disappearance.
function interface.prepare_site_move(source, destination)
    if not (destination and destination.valid) or inside_factory(destination.surface) then return false end
    return site_copies.prepare(source, destination)
end
interface.cancel_site_move = site_copies.cancel
function interface.finish_site_move(destination)
    if not (destination and destination.valid) or inside_factory(destination.surface) then return false end
    return site_copies.finish(destination)
end

function interface.restart_site_copy(destination)
    if not (destination and destination.valid) or inside_factory(destination.surface) then return 'not-available' end
    return site_copies.restart(destination, site_quality)
end

commands.add_command('rsc-restart-copy', {'rsc-copy.help'}, function(event)
    local player = event.player_index and game.get_player(event.player_index)
    if not player then return end
    local dest = player.selected
    local result = 'not-available'
    if dest and dest.valid and dest.force == player.force and player.can_reach_entity(dest) then
        result = interface.restart_site_copy(dest)
    end
    player.print({'rsc-copy.' .. result})
end)

-- /c remote.call("RocketSiloCon","UpgradeConstruction")
function interface.UpgradeConstruction()
upgrade_silos_now()
end

-- /c remote.call("RocketSiloCon","UpgradeForceConstruction","player")
function interface.UpgradeForceConstruction(force_name)
upgrade_silos_now(force_name)
end

function interface.add_automated_force(force_name)
add_list(storage.automated_forces, force_name)
end

function interface.add_skip_construction_stage(stage)
if type(stage)=='number' and stage>0 and stage<6 then 
add_list(storage.skip_construction_stage, stage)
end
end


--[[ HOW TO subscribe to my custom event:
	script.on_event(remote.call("RocketSiloCon", "get_on_silo_stage_finished"), function(event)
		--do your stuff
	end)
	WARNING: this has to be done within on_init and on_load, otherwise the game will error about the remote.call
	returns {created_entity = new_stage}
	
	if your dependency on my mod is optional, remember to check if the remote interface exists before calling it:
	if remote.interfaces["RocketSiloCon"] then
		--interface exists
	end]]

function interface.get_on_silo_stage_finished()
return on_silo_stage_finished
end

-- Paranoidal: puts a construction site of the given stage (2-6) at a position and registers it, e.g. a
-- rocket silo thrown back to stage 4 by a launch failure (RocketExplosions2). Nothing may stand there.
-- args: surface (LuaSurface), position, force, stage, quality (name or prototype; a defect becomes
-- normal), final_building (default 'rocket-silo'), last_user (LuaPlayer, optional).
-- protection_predecessor: the unit number of the retired silo, only for an exact rollback.
-- keep_indestructible: inherit a non-temporary restriction through an immediate stage change.
-- Returns the surviving site/stage, or nil when none could be created.
function interface.create_site(args)
local stage = args.stage
if type(stage) ~= 'number' or stage < 2 or stage > 6 then return nil end
local final_building = args.final_building or 'rocket-silo'
local sufix = ''
if final_building == 'se-rocket-launch-pad' then sufix = '-serlp'
elseif final_building == 'se-space-probe-rocket-silo' then sufix = '-sesprs' end
local name = 'rsc-silo-stage' .. stage .. sufix
if not prototypes.entity[name] then return nil end
local surface = args.surface
if not (surface and surface.valid) or inside_factory(surface) then return nil end
local ent, inherited_indestructible = create_replacement_stage(surface, name, args.position, args.force, site_quality(args.quality),
	args.protection_predecessor, args.keep_indestructible)
if not ent then return nil end
if args.last_user and args.last_user.valid then ent.last_user = args.last_user end
local work_value = storage.st_insert_material_work
if stage == 3 then work_value = storage.st_remove_stone_work end
local silo_data = {silo = ent, bar_back = nil, progress_bar = nil, work_value = work_value, final_building = final_building,
	stage = stage, keep_indestructible = inherited_indestructible}
table.insert (storage.rsc_silo_under_construction, silo_data)
local successor = check_construction_site(silo_data)
if ent.valid and storage.st_not_removable_site then ent.minable_flag = false end
return successor
end
		-- Returns :
		-- event.created_entity = The new entity created (next stage building)

remote.add_interface("RocketSiloCon", interface )
---@type event_handler_lib
event_handler = require "event_handler"
util = require "util"

gui = require "scripts.flib-gui"
CustomInput = require "scripts.custom-input"
Search = require "scripts.search"
SearchResults = require "scripts.search-results"
ResultLocation = require "scripts.result-location"
SearchGui = require "scripts.search-gui"
Interop = require "scripts.remote"

---@alias ItemName string
---@alias EntityName string
---@alias SurfaceName string

---@class (exact) SearchGuiRefs
---@field frame LuaGuiElement frame
---@field pin_button LuaGuiElement sprite-button
---@field close_button LuaGuiElement sprite-button
---@field subheader_title LuaGuiElement label
---@field sort_results_dropdown LuaGuiElement drop-down
---@field all_surfaces LuaGuiElement checkbox
---@field scope_line? LuaGuiElement line
---@field all_qualities LuaGuiElement checkbox
---@field item_select LuaGuiElement choose-elem-button
---@field include_consumers LuaGuiElement checkbox
---@field include_machines LuaGuiElement checkbox
---@field include_inventories LuaGuiElement checkbox
---@field include_logistics LuaGuiElement checkbox
---@field include_modules LuaGuiElement checkbox
---@field include_entities LuaGuiElement checkbox
---@field include_ground_items LuaGuiElement checkbox
---@field include_requesters LuaGuiElement checkbox
---@field include_signals LuaGuiElement checkbox
---@field include_map_tags LuaGuiElement checkbox
---@field searching_label LuaGuiElement label
---@field search_progressbar LuaGuiElement progressbar
---@field result_flow LuaGuiElement flow
---@field filters? LuaGuiElement scroll-pane
---@field results_pane? LuaGuiElement scroll-pane
---@field recent_items_flow LuaGuiElement flow
---@field highlighted_button? LuaGuiElement sprite-button

---@class (exact) PlayerData
---@field refs SearchGuiRefs
---@field pinned? boolean
---@field ignore_close? boolean
---@field sort_results_by "name"|"distance"|"count"
---@field result_force? LuaForce
---@field result_surfaces? table<uint32, LuaSurface>
---@field result_sort? table Per-player result sections, page cursors and stable selection
---@field result_all_surfaces? boolean Scope of the results, independent of later checkbox visibility

---@class (exact) SearchGuiState
---@field all_qualities boolean
---@field all_surfaces boolean
---@field consumers boolean
---@field producers boolean
---@field storage boolean
---@field logistics boolean
---@field modules boolean
---@field requesters boolean
---@field ground_items boolean
---@field entities boolean
---@field signals boolean
---@field map_tags boolean

---@class (exact) CurrentSurfaceSearchData
---@field surface LuaSurface
---@field surface_data SurfaceData
---@field surface_statistics SurfaceStatistics
---@field chunk_iterator LuaChunkIterator

---@class (exact) SearchData
---@field blocking boolean
---@field stock_version? integer
---@field entity_names? string[]
---@field entity_quality? string
---@field ordinary_only? boolean
---@field tick_triggered GameTick
---@field force LuaForce
---@field state SearchGuiState
---@field target_item SignalID
---@field type_list string[]
---@field neutral_type_list string[]
---@field player LuaPlayer
---@field data table<uint32, SurfaceData>
---@field statistics table<uint32, SurfaceStatistics>
---@field result_surfaces table<uint32, LuaSurface>
---@field surfaces LuaSurface[] Original request scope, retained if the force changes.
---@field not_started_surfaces LuaSurface[]
---@field search_complete boolean
---@field current_surface_search_data? CurrentSurfaceSearchData Used for non-blocking searches

---@class (exact) EntityGroup
---@field count number
---@field avg_position MapPosition
---@field selection_box BoundingBox
---@field entity_name EntityName
---@field icon_kind? string Signal type of a chart tag
---@field sort_key? table
---@field selection_boxes BoundingBox[]
---@field localised_name LocalisedString
---@field recipe_list? table<string, {localised_name: LocalisedString, count: number}>
---@field item_count? number
---@field fluid_count? number
---@field module_count? number
---@field request_count? number
---@field signal_count? number
---@field linked_stock? table<string,boolean>
---@field resource_percent? number
---@field resource_count? number
---@field distance? number

---@alias SurfaceDataCategoryName "consumers"|"producers"|"storage"|"logistics"|"modules"|"requesters"|"ground_items"|"entities"|"signals"|"map_tags"
---@alias SurfaceData table<SurfaceDataCategoryName, EntityGroup[]>

---@alias SurfaceStatisticsCategoryName "consumers_count"|"producers_count"|"item_count"|"fluid_count"|"module_count"|"entity_count"|"resource_count"|"resource_percent"|"ground_count"|"ground_items"|"request_count"|"signal_count"|"tag_count"
---@class SurfaceStatistics: {[SurfaceStatisticsCategoryName]:number}
---@field linked_stock? table<string,number>

---@class ResultLocationData
---@field position MapPosition
---@field surface_index uint32
---@field selection_boxes BoundingBox[]
---@field group_selection_box BoundingBox
---@field block? table Ephemeral reference to the originating page block

DEBOUNCE_TICKS = 60

Control = {}

function map_to_list(map)
  local i = 1
  local list = {}
  for name, _ in pairs(map) do
    list[i] = name
    i = i + 1
  end
  return list
end

---@return LuaSurface[]
function filtered_surfaces()
  -- Skip certain modded surfaces that won't have assemblers/chests placed on them
  local surfaces = {}
  local sandbox = remote.interfaces["blueprint-sandboxes"]
  local check_lab = sandbox and sandbox.is_lab_surface
  for _, surface in pairs(game.surfaces) do
    local surface_name = surface.name
    if string.sub(surface_name, -12) ~= "-transformer"  -- Power Overload
        and string.sub(surface_name, 1, 17) ~= "nullius-landfill-"  -- Nullius
        and string.sub(surface_name, 0, 8) ~= "starmap-"  -- Space Exploration
        and string.sub(surface_name, 0, 15) ~= "EE_TESTSURFACE_"  -- Editor Extensions
        and string.sub(surface_name, 0, 10) ~= "BPL_TheLab"  -- Blueprint Designer Lab
        and string.sub(surface_name, 1, 9) ~= "bpsb-lab-"  -- also covers lab creation before registration
        and not (check_lab and remote.call("blueprint-sandboxes", "is_lab_surface", surface.index))
        and surface.name ~= "IR-limbo"  -- Industrial Revolution 2/3
        and surface_name ~= "aai-signals"  -- AAI Signals
        and surface_name ~= "secret_companion_surface_please_dont_touch"  -- Companion Drones
      then
      table.insert(surfaces, surface)
    end
  end
  return surfaces
end

local function update_surface_count()
  -- Hides 'All surfaces' button
  local multiple_surfaces = #filtered_surfaces() > 1

  if multiple_surfaces ~= storage.multiple_surfaces then
    for _, player_data in pairs(storage.players) do
      local refs = player_data.refs
      if refs.all_surfaces.valid then refs.all_surfaces.visible = multiple_surfaces end
      if refs.scope_line and refs.scope_line.valid then
        refs.scope_line.visible = script.feature_flags.quality or multiple_surfaces
      end
    end
  end

  storage.multiple_surfaces = multiple_surfaces
end

local function generate_item_to_entity_table()
  -- Make map of {item_name -> list[entity_name]}
  -- First try items_to_place_this, then mineable_properties
  -- Exception in mineable_properties is we don't want to include entity_name when type == "simple-entity" if item_name is a resource
  -- This prevents things like rocks showing when searching for stone

  local resource_prototypes = prototypes.get_entity_filtered({{filter = "type", type = "resource"}})
  local is_resource = {}
  for _, resource in pairs(resource_prototypes) do
    -- An ore entity is often named differently from the item it yields.
    for _, product in pairs(resource.mineable_properties.products or {}) do
      if product.type == "item" then is_resource[product.name] = true end
    end
  end


  local item_to_entities_maps, fluid_to_entities_maps = {}, {}
  for _, prototype in pairs(prototypes.entity) do
    local items_to_place_this = prototype.items_to_place_this
    if items_to_place_this then
      for _, item in pairs(items_to_place_this) do
        local item_name = item.name
        local associated_entities_map = item_to_entities_maps[item_name] or {}
        associated_entities_map[prototype.name] = true
        item_to_entities_maps[item_name] = associated_entities_map
      end
    end
    local properties = prototype.mineable_properties
    if properties.minable and properties.products then
      for _, product in pairs(properties.products) do
        local name = product.name
        if product.type == "fluid" then
          local map = fluid_to_entities_maps[name] or {}
          map[prototype.name] = true
          fluid_to_entities_maps[name] = map
        elseif product.type == "item" and (prototype.type ~= "simple-entity" or not is_resource[name]) then
          local map = item_to_entities_maps[name] or {}
          map[prototype.name] = true
          item_to_entities_maps[name] = map
        end
      end
    end
  end

  for _, prototype in pairs(prototypes.item) do
    local place_result = prototype.place_result
    if place_result then
      local item_name = prototype.name
      local associated_entities_map = item_to_entities_maps[item_name] or {}
      associated_entities_map[place_result.name] = true
      item_to_entities_maps[item_name] = associated_entities_map
    end
    local plant_result = prototype.plant_result
    if plant_result then
      local item_name = prototype.name
      local associated_entities_map = item_to_entities_maps[item_name] or {}
      associated_entities_map[plant_result.name] = true
      item_to_entities_maps[item_name] = associated_entities_map
    end
  end

  -- Hardcode some Pyanodons associations
  if script.active_mods["pypetroleumhandling"] then
    if prototypes.entity["bitumen-seep"] then
      for _, name in ipairs({"raw-gas", "tar", "crude-oil"}) do
        for _, maps in ipairs({item_to_entities_maps, fluid_to_entities_maps}) do
          if maps[name] then maps[name]["bitumen-seep"] = true end
        end
      end
    end
  end

  local item_to_entities = {}
  for item_name, entity_map in pairs(item_to_entities_maps) do
    item_to_entities[item_name] = map_to_list(entity_map)
  end

  ---@type table<ItemName, EntityName[]>
  storage.item_to_entities = item_to_entities
  storage.fluid_to_entities = {}
  for name, map in pairs(fluid_to_entities_maps) do
    storage.fluid_to_entities[name] = map_to_list(map)
  end
end

local function setup_interop_callback()
  Interop.set_on_external_item_callback(function(player_index, item_name, source, item_type)
    if not Interop.add_recent_item(player_index, item_name, source, item_type) then return end
    local player = game.get_player(player_index)
    if player then
      local player_data = storage.players[player_index]
      if player_data then player_data.recent_dirty = true end
      if player_data and player_data.refs.frame.valid and player_data.refs.frame.visible then
        SearchGui.update_recent_panel(player_data)
      end
    end
  end)
end

local function on_init()
  ---@type table<PlayerIndex, PlayerData>
  storage.players = {}
  storage.fs_markers, storage.fs_markers_indexed = {}, true
  ---@type table<PlayerIndex, SearchData>
  storage.current_searches = {}
  ---@type boolean
  storage.multiple_surfaces = false
  ---@type table<PlayerIndex, {item_name: string, item_type: string?, source: string}[]>
  storage.recent_external_items = {}
  update_surface_count()
  generate_item_to_entity_table()
  Interop.subscribe_to_events()
  setup_interop_callback()
end

local function on_load()
  Interop.subscribe_to_events()
  setup_interop_callback()
end

local function on_configuration_changed()
  -- Destroy all GUIs
  for player_index, player_data in pairs(storage.players) do
    local player = game.get_player(player_index)
    if player then
      SearchGui.destroy(player, player_data)
    else
      storage.players[player_index] = nil
    end
  end

  -- Stop in-progress searches, including pending debounce jobs.
  storage.current_searches = {}
  Search.sync_tick()

  storage.multiple_surfaces = false
  if not storage.recent_external_items then
    storage.recent_external_items = {}
  end
  update_surface_count()
  generate_item_to_entity_table()
  Interop.subscribe_to_events()
  setup_interop_callback()
end

local function resize(event)
  local player, data = game.get_player(event.player_index), storage.players[event.player_index]
  if player and data and data.refs.frame.valid then SearchGui.fit(player, data.refs) end
end

local function prune_surfaces(list, index)
  if not list then return end
  for i = #list, 1, -1 do
    local surface = list[i]
    if not surface.valid or surface.index == index then table.remove(list, i) end
  end
end

local function forget_observation(job, index)
  local current = job.current_surface_search_data
  if current and (not current.surface.valid or current.surface.index == index) then
    job.current_surface_search_data = nil
  end
  prune_surfaces(job.surfaces, index)
  prune_surfaces(job.not_started_surfaces, index)
  if job.result_surfaces then job.result_surfaces[index] = nil end
  if job.data then job.data[index] = nil end
  if job.statistics then job.statistics[index] = nil end
end

local function surface_removed(event)
  local index = event.surface_index
  if storage.fs_renamed then storage.fs_renamed[index] = nil end
  for _, job in pairs(storage.current_searches) do forget_observation(job, index) end
  ResultLocation.clear_surface(index)
  for id, data in pairs(storage.players) do
    local player = game.get_player(id)
    if player and data.refs.frame.valid then SearchGui.withdraw_surface(player, data, index) end
  end
  if event.name == defines.events.on_surface_deleted then update_surface_count() end
end

-- Defer eligibility until the sandbox owner has applied its rename. A rename
-- that only changes the caption must not restart a scan or discard another page.
function Control.refresh_renamed_surfaces()
  local renamed = storage.fs_renamed
  storage.fs_renamed = nil
  local eligible = {}
  for _, surface in ipairs(filtered_surfaces()) do eligible[surface.index] = surface end
  for index, surface in pairs(renamed) do
    if not surface.valid then goto continue end
    local include = eligible[index] == surface
    if not include then ResultLocation.clear_surface(index, true) end
    for _, job in pairs(storage.current_searches) do
      if job.state.all_surfaces then
        if not include then
          forget_observation(job, index)
        elseif job.surfaces and job.not_started_surfaces then
          local known = false
          for _, old in ipairs(job.surfaces) do if old == surface then known = true; break end end
          if not known then
            job.surfaces[#job.surfaces + 1] = surface
            job.not_started_surfaces[#job.not_started_surfaces + 1] = surface
            job.search_complete = false
          end
        end
      end
    end
    for id, data in pairs(storage.players) do
      local view = data.result_sort
      local section = view and view.sections and view.sections[index]
      local all = data.result_all_surfaces
      if all == nil then all = data.refs.all_surfaces.valid and data.refs.all_surfaces.state end
      if all and not include then
        local player = game.get_player(id)
        if player and data.refs.frame.valid then
          -- clear_surface above uses the marker's own scope. A local marker
          -- can outlive its query while an unrelated global search is running.
          SearchGui.withdraw_surface(player, data, index)
        end
      elseif section and section.surface == surface and section.title.valid then
        section.title.caption = SearchGui.build_surface_name(true, surface).caption
      end
    end
    ::continue::
  end
  update_surface_count()
end

Control.on_init = on_init
Control.on_load = on_load
Control.on_configuration_changed = on_configuration_changed
Control.events = {
  [defines.events.on_player_display_resolution_changed] = resize,
  [defines.events.on_player_display_scale_changed] = resize,
  [defines.events.on_surface_created] = update_surface_count,
  [defines.events.on_surface_cleared] = surface_removed,
  [defines.events.on_surface_deleted] = surface_removed,
  [defines.events.on_surface_renamed] = function(event)
    storage.fs_renamed = storage.fs_renamed or {}
    storage.fs_renamed[event.surface_index] = game.get_surface(event.surface_index)
    Search.sync_tick()
  end,
  [defines.events.on_pre_player_removed] = function(event)
    local player = game.get_player(event.player_index)
    if player then ResultLocation.clear_markers(player) end
  end,
  [defines.events.on_player_removed] = function(event)
    local index = event.player_index
    storage.current_searches[index] = nil
    if storage.fs_markers then storage.fs_markers[index] = nil end
    if storage.fs_draws then storage.fs_draws[index] = nil end
    Search.sync_tick()
    storage.players[index] = nil
    if storage.recent_external_items then storage.recent_external_items[index] = nil end
  end,
  [defines.events.on_player_changed_force] = function(event)
    -- An A -> B -> A transition between two slices must not republish
    -- the discarded observations just because the force compares equal again.
    local job = storage.current_searches and storage.current_searches[event.player_index]
    if job then job.force = nil end
    local player = game.get_player(event.player_index)
    local player_data = storage.players[event.player_index]
    if not (player and player.valid) then return end
    if player_data and player_data.refs.frame.valid then
      SearchGui.invalidate_force_results(player, player_data)
      if job then job.force_results_cleared = true end
    else
      ResultLocation.clear_markers(player)
    end
  end,
}

event_handler.add_libraries{
  gui --[[@as event_handler]],
  Control,
  CustomInput,
  Search,
  SearchResults,
  ResultLocation,
  SearchGui,
}
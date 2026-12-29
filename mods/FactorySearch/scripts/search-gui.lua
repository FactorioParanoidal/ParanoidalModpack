local interop = require("scripts.remote")

local SearchGui = {}

local sort_options = {
  {id = "name", label = {"description.name"}},
  {id = "distance", label = {"search-gui.distance"}},
  {id = "count", label = {"gui-logistic.count"}},
}
local sort_labels = {}
for i, option in ipairs(sort_options) do sort_labels[i] = option.label end

---@param signal SignalID
---@return LocalisedString?
local function get_signal_name(signal)
  if not signal.name then return end
  local signal_type = signal.type or "item"
  local prototype
  if signal_type == "item" then
    prototype = prototypes.item[signal.name]
  elseif signal_type == "fluid" then
    prototype = prototypes.fluid[signal.name]
  elseif signal_type == "virtual" then
    prototype = prototypes.virtual_signal[signal.name]
  elseif signal_type == "entity" then
    prototype = prototypes.entity[signal.name]
  elseif signal_type == "recipe" then
    prototype = prototypes.recipe[signal.name]
  elseif signal_type == "quality" then
    prototype = prototypes.quality[signal.name]
  elseif signal_type == "space-location" then
    prototype = prototypes.space_location[signal.name]
  elseif signal_type == "asteroid-chunk" then
    prototype = prototypes.asteroid_chunk[signal.name]
  end
  return prototype and prototype.localised_name or signal.name
end

local Pages = require("scripts.result-pages")
SearchGui.turn_page = Pages.turn

-- Keep unlike units separate. Ties use scan order, not the previous dropdown choice.
local function sort_key(group, index)
  return {
    name = group.entity_name, distance = group.distance, order = index,
    rank = group.resource_count and 1 or group.resource_percent and 2 or group.item_count and 3
      or group.fluid_count and 4 or 5,
    amount = group.resource_count or group.resource_percent or group.item_count or group.fluid_count
      or group.module_count or group.request_count or group.signal_count or group.count,
  }
end

local function less(a, b, mode)
  if mode == "count" then
    if a.rank ~= b.rank then return a.rank < b.rank end
    if a.amount ~= b.amount then return a.amount > b.amount end
  elseif mode == "distance" then
    if a.distance ~= b.distance then return (a.distance or math.huge) < (b.distance or math.huge) end
  elseif a.name ~= b.name then
    return a.name < b.name
  end
  return a.order < b.order
end

-- A chart tag can use an item, recipe or signal with the same ID as an entity.
local sprite_kinds = {"entity", "item", "fluid", "recipe", "virtual-signal"}
local function result_sprite(group)
  if group.icon_kind then
    local kind = group.icon_kind == "virtual" and "virtual-signal" or group.icon_kind
    local path = kind .. "/" .. group.entity_name
    if helpers.is_valid_sprite_path(path) then return path end
  end
  for _, kind in ipairs(sprite_kinds) do
    local path = kind .. "/" .. group.entity_name
    if helpers.is_valid_sprite_path(path) then return path end
  end
  return "utility/questionmark"
end

local function recipes_tooltip(recipes)
  local text, count = {""}, 0
  if not recipes then return text end
  for name, recipe in pairs(recipes) do
    count = count + 1
    if count <= 10 then
      local multiple = count > 1 or next(recipes, name) ~= nil
      local prefix = multiple and ("[font=default-bold]" .. recipe.count .. " × [/font]") or ""
      text[#text + 1] = {"", "\n" .. prefix .. "[recipe=" .. name .. "] ", recipe.localised_name}
    end
  end
  if count > 10 then
    text[#text + 1] = {"", "\n", {"search-gui.more-recipes", count - 10}}
  end
  return text
end

---@param surface_index uint32
---@param entity_groups EntityGroup[]
---@return GuiElemDef[]
function SearchGui.build_surface_category_results(surface_index, entity_groups, block, first, last)
  local gui_elements = {}
  -- Name-sorted pages often have long runs of the same sprite. Tag kind
  -- matters even when two groups have exactly the same internal name.
  local previous_name, previous_kind, sprite
  for i = first, last do
    local group = entity_groups[i]
    local distance_info = {""}
    if group.distance then
      distance_info = {"", "\n[font=default-semibold][color=255, 230, 192]", {"search-gui.distance-tooltip"}, ":[/color][/font] ", util.format_number(math.ceil(group.distance), true), "m"}
    end
    local extra_info = {""}
    local recipes = recipes_tooltip(group.recipe_list)
    if group.item_count then
      extra_info = {"", "\n[font=default-semibold][color=255, 230, 192]", {"gui-train.add-item-count-condition"}, ":[/color][/font] ", util.format_number(math.floor(group.item_count), true)}
    end
    if group.fluid_count then
      extra_info = {"", "\n[font=default-semibold][color=255, 230, 192]", {"gui-train.add-fluid-count-condition"}, ":[/color][/font] ", util.format_number(math.floor(group.fluid_count), true)}
    end
    if group.module_count then
      extra_info = {"", "\n[font=default-semibold][color=255, 230, 192]", {"search-gui.module-count-tooltip"}, ":[/color][/font] ", util.format_number(math.floor(group.module_count), true)}
    end
    if group.request_count then
      extra_info = {"", "\n[font=default-semibold][color=255, 230, 192]", {"search-gui.request-count-tooltip"}, ":[/color][/font] ", util.format_number(math.floor(group.request_count), true)}
    end
    if group.signal_count then
      extra_info = {"", "\n[font=default-semibold][color=255, 230, 192]", {"search-gui.signal-count-tooltip"}, ":[/color][/font] ", util.format_number(math.floor(group.signal_count), true)}
    end
    if group.resource_percent then
      extra_info = {"", "\n", {"search-gui.resource-yield", util.format_number(math.floor(group.resource_percent), true)}}
    end
    if not sprite or previous_name ~= group.entity_name or previous_kind ~= group.icon_kind then
      sprite = result_sprite(group)
      previous_name, previous_kind = group.entity_name, group.icon_kind
    end
    table.insert(gui_elements,
      {
        type = "sprite-button",
        sprite = sprite,
        tooltip = {"", "[font=default-bold]", group.localised_name, "[/font]", distance_info, extra_info, recipes, "\n", {"search-gui.result-tooltip"}},
        style = "slot_button",
        number = group.resource_count or group.count, -- infinite deposits: locations here, percentage in tooltip
        tags = {fs_block = block, fs_position = i, fs_order = group.sort_key.order},
        handler = {[defines.events.on_gui_click] = SearchGui.open_location_on_map}
      }
    )
  end
  return gui_elements
end

---@param include_surface_name boolean?
---@param surface LuaSurface
---@return GuiElemDef
function SearchGui.build_surface_name(include_surface_name, surface)
  if include_surface_name then
    local display_name
    if surface.platform then
      display_name = surface.platform.name
    elseif surface.planet then
      display_name = surface.planet.prototype.localised_name
    elseif surface.localised_name then
      display_name = surface.localised_name
    else
      display_name = surface.name:gsub("^%l", string.upper)
    end
    return  {
      type = "label",
      caption = display_name,
      style = "bold_label",
      style_mods = {font = "default-large-bold"}
    }
  else
    return {}
  end
end

---@param string LocalisedString
---@param count number
---@return GuiElemDef
local function count_label(string, count)
  return {
    type = "label",
    caption = {"", "[font=default-semibold]", string, ":[/font] ", util.format_number(math.floor(count), true)},
    style = "bold_label",
    tooltip = nil,
    --style_mods = {font = "default-bold"
  }
end

---@param surface_statistics SurfaceStatistics
---@param surface_name_included boolean?
---@return GuiElemDef
function SearchGui.build_surface_count(surface_statistics, surface_name_included)
  local labels = {}
  --[[if next(surface_statistics) then
    table.insert(labels, {
      type = "label",
      caption = "Totals",
      style = "bold_label",
      -- Less margin top
      style_mods = {top_margin = -8}  -- TODO don't reduce top margin when no planet name
    })
  end]]
  if surface_statistics.consumers_count then
    table.insert(labels, count_label({"search-gui.total-consumers"}, surface_statistics.consumers_count))
  end
  if surface_statistics.producers_count then
    table.insert(labels, count_label({"search-gui.total-producers"}, surface_statistics.producers_count))
  end
  if surface_statistics.item_count then
    table.insert(labels, count_label({"search-gui.total-items"}, surface_statistics.item_count))
  end
  if surface_statistics.fluid_count then
    table.insert(labels, count_label({"search-gui.total-fluids"}, surface_statistics.fluid_count))
  end
  if surface_statistics.module_count then
    table.insert(labels, count_label({"search-gui.total-modules"}, surface_statistics.module_count))
  end
  if surface_statistics.entity_count then
    table.insert(labels, count_label({"search-gui.total-entities"}, surface_statistics.entity_count))
  end
  if surface_statistics.resource_count then
    table.insert(labels, count_label({"search-gui.total-resources"}, surface_statistics.resource_count))
  end
  if surface_statistics.resource_percent then
    table.insert(labels, count_label({"search-gui.total-resource-percent"}, surface_statistics.resource_percent))
  end
  if surface_statistics.ground_count then
    table.insert(labels, count_label({"search-gui.total-ground"}, surface_statistics.ground_count))
    if surface_statistics.ground_items then
      table.insert(labels, count_label({"search-gui.total-ground-items"}, surface_statistics.ground_items))
    end
  end
  if surface_statistics.request_count then
    table.insert(labels, count_label({"search-gui.total-requested"}, surface_statistics.request_count))
  end
  if surface_statistics.signal_count then
    table.insert(labels, count_label({"search-gui.total-signals"}, surface_statistics.signal_count))
  end
  if surface_statistics.tag_count then
    table.insert(labels, count_label({"search-gui.total-tags"}, surface_statistics.tag_count))
  end
  local flow = {
    type = "flow",
    direction = "vertical",
    --style = "bold_label",
    --tooltip = nil,
    style_mods = {
      vertical_spacing = -4,
      top_margin = surface_name_included and -8 or 0,  -- Don't place too high if there isn't a surface name
    },
    children = labels,
  }
  return flow
end

-- A linked inventory can be visible on multiple surfaces. Retain the small
-- stock observations, not the complete scan, so removal can promote the next
-- access point without discarding unrelated pages or rerunning the search.
local function add_stock(view, id, st)
  view.stock[id] = {item_count = st.item_count, linked_stock = st.linked_stock}
  view.surface_count = view.surface_count + 1
  view.item_count = view.item_count + (st.item_count or 0)
  -- The lowest included surface index wins regardless of scan order. When a
  -- lower ID arrives, replace the previous observation rather than adding both.
  for key, amount in pairs(st.linked_stock or {}) do
    local old = view.stock_owner[key]
    if not old or id < old then
      if old then view.item_count = view.item_count - view.stock[old].linked_stock[key] end
      view.stock_owner[key] = id
    else
      view.item_count = view.item_count - amount
    end
  end
end

local function update_stock_total(view)
  if not view.total.valid then return end
  view.total.visible = view.surface_count > 1 and next(view.stock_owner) ~= nil
  if view.total.visible then
    view.total.caption = count_label({"search-gui.unique-items"}, view.item_count).caption
  end
end

---@param data table<uint32, SurfaceData>
---@param statistics table<uint32, SurfaceStatistics>
---@param player_data PlayerData
---@param force LuaForce?
---@param surfaces table<uint32, LuaSurface>?
---@param completed_index uint32? Only publish this newly completed surface; nil finalises the view.
function SearchGui.build_results(data, statistics, player_data, force, surfaces, completed_index)
  local frame = player_data.refs.result_flow
  if not (frame and frame.valid) then return end
  local view = player_data.result_sort
  local reuse = view and view.stock_owner and view.total.valid and player_data.result_force == force
  if not reuse then
    frame.clear()
    view = {sections = {}, blocks = {}, stock = {}, stock_owner = {}, surface_count = 0, item_count = 0,
      total = frame.add{type = "label", style = "bold_label", visible = false}}
    player_data.result_sort, player_data.result_surfaces, player_data.result_force = view, {}, force
    player_data.refs.highlighted_button = nil
  end
  local published = player_data.result_surfaces
  local function publish(index, surface_data)
    local surface = surfaces and surfaces[index]
    if not (surface and surface.valid) or published[index] == surface then return end
    published[index] = surface
    add_stock(view, index, statistics[index])
    local found = false
    for _, category in pairs(surface_data) do
      if next(category) then found = true; break end
    end
    if not found then return end
    local root = frame.add{type = "flow", direction = "vertical"}
    local _, title = gui.add(root, SearchGui.build_surface_name(true, surface))
    local _, counts = gui.add(root, SearchGui.build_surface_count(statistics[index], true))
    local first = #view.blocks + 1
    Pages.add(player_data, root, surface, surface_data, sort_key, less)
    view.sections[index] = {surface = surface, root = root, title = title, counts = counts, first = first, last = #view.blocks}
    player_data.refs.sort_results_dropdown.enabled = true
  end
  if completed_index and reuse then
    publish(completed_index, data[completed_index])
  else
    -- Also handles a blocking search, or an unfinished save with an older view.
    for index, surface_data in pairs(data) do publish(index, surface_data) end
  end
  update_stock_total(view)
  if completed_index then return end
  if view.surface_count == 1 then
    local _, section = next(view.sections)
    if section then
      section.title.visible = false
      section.counts.style.top_margin = 0
    end
  end
  if not next(view.sections) then
    player_data.result_sort = nil
    frame.clear()
    gui.add(frame, {
      {
        type = "label",
        style_mods = {font_color = {1, 0, 0, 1}},
        caption = {"search-gui.no-results"}
      }
    })
  end
end

---@param frame LuaGuiElement
function SearchGui.clear_results(frame)
  frame.clear()
  gui.add(frame, {
    {
      type = "label",
      caption = {"search-gui.explanation"},
    }
  })
end

---@param frame LuaGuiElement
function SearchGui.build_invalid_state(frame)
  frame.clear()
  gui.add(frame, {
    {
      type = "label",
      style_mods = {font_color = {1, 0, 0, 1}},
      caption = {"search-gui.incorrect-config"}
    }
  })
end

---@param refs SearchGuiRefs
---@param progress? double
function SearchGui.show_search_progress(refs, progress)
  refs.searching_label.caption = {"search-gui.searching"}
  refs.searching_label.visible = true
  refs.search_progressbar.visible = progress ~= nil
  
  if progress ~= nil then
    refs.search_progressbar.value = progress
    refs.search_progressbar.tooltip = {'', math.floor(progress * 100), '%'}
  end
end

---@param refs SearchGuiRefs
function SearchGui.hide_search_progress(refs)
  refs.searching_label.visible = false
  refs.search_progressbar.visible = false
end

function SearchGui.invalidate_force_results(player, player_data)
  player_data.result_force = nil
  player_data.result_surfaces = nil
  player_data.result_sort = nil
  local refs = player_data.refs
  refs.highlighted_button = nil
  SearchGui.clear_results(refs.result_flow)
  ResultLocation.clear_markers(player)
  local pending = storage.current_searches[player.index]
  refs.sort_results_dropdown.enabled = not pending
  if not pending then SearchGui.hide_search_progress(refs) end
end

-- A cleared surface can remain a valid LuaSurface. An old address must not
-- point into its replacement world. Keep unaffected groups and page numbers.
function SearchGui.withdraw_surface(player, data, index)
  if not (data.result_surfaces and data.result_surfaces[index]) then return end
  local view = data.result_sort
  data.result_surfaces[index] = nil
  if not view then return end
  if not view.sections or not view.stock_owner or not view.total or not view.total.valid then
    return SearchGui.invalidate_force_results(player, data)
  end
  Pages.remove(data, index)
  -- Re-elect shared inventory owners only when an observation disappears.
  local stock = view.stock or {}
  view.stock, view.stock_owner, view.item_count, view.surface_count = {}, {}, 0, 0
  for id, surface in pairs(data.result_surfaces) do
    if surface.valid and stock[id] then add_stock(view, id, stock[id]) end
  end
  update_stock_total(view)
  if not next(view.sections) and not storage.current_searches[player.index] then
    data.result_sort = nil
    local flow = data.refs.result_flow
    flow.clear()
    flow.add{type = "label", caption = {"search-gui.surface-removed"}}
  end
end

function SearchGui.fit(player, refs)
  local display = player.display_resolution
  local scale = player.display_scale
  local height = math.min(800, math.max(240, math.floor(display.height / scale) - 48))
  local width = math.max(360, math.floor(display.width / scale) - 48)
  refs.frame.style.maximal_height = height
  refs.frame.style.maximal_width = width
  if refs.filters and refs.filters.valid then refs.filters.style.maximal_height = math.max(100, height - 108) end
  if refs.results_pane and refs.results_pane.valid then
    refs.results_pane.style.maximal_height = math.max(100, height - 108)
    refs.results_pane.style.maximal_width = math.max(180, width - 260)
  end
end

---@param refs SearchGuiRefs
---@param progress? double
function SearchGui.build_loading_results(refs, progress)
  refs.result_flow.clear()
  SearchGui.show_search_progress(refs, progress)
end

---@param player LuaPlayer
---@return PlayerData
function SearchGui.build(player)
  -- A job belongs to its original selector, not to an unrelated replacement window.
  if storage.current_searches[player.index] then
    storage.current_searches[player.index] = nil
    Search.sync_tick()
  end
  local refs = gui.add(player.gui.screen, {
    {
      type = "frame",
      name = "fs_frame",
      direction = "vertical",
      visible = true,
      ref = {"frame"},
      style_mods = {maximal_height = 800},
      handler = {
        [defines.events.on_gui_closed] = SearchGui.close,
      },
      children = {
        {
          type = "flow",
          style = "fs_flib_titlebar_flow",
          drag_target = "frame",
          children = {
            {
              type = "label",
              style = "frame_title",
              caption = {"mod-name.FactorySearch"},
              ignored_by_interaction = true,
            },
            {type = "empty-widget", style = "fs_flib_titlebar_drag_handle", ignored_by_interaction = true},
            {
              type = "flow",
              direction = "horizontal",
              ref = {"recent_items_flow"},
              style_mods = {horizontal_spacing = 2},
            },
            {
              type = "sprite-button",
              style = "frame_action_button",
              sprite = "fs_flib_pin_white",
              mouse_button_filter = {"left"},
              tooltip = {"search-gui.keep-open"},
              ref = {"pin_button"},
              handler = {
                [defines.events.on_gui_click] = SearchGui.toggle_pin,
              }
            },
            {
              type = "sprite-button",
              style = "close_button",
              sprite = "utility/close",
              mouse_button_filter = {"left"},
              tooltip = {"gui.close-instruction"},
              ref = {"close_button"},
              handler = {
                [defines.events.on_gui_click] = SearchGui.close,
              },
            },
          },
        },
        {
          type = "frame",
          style = "inside_shallow_frame",
          direction = "vertical",
          children = {
            {
              type = "frame",
              style = "subheader_frame",
              direction = "horizontal",
              children = {
                {
                  type = "flow",
                  style = "horizontal_flow",
                  style_mods = {vertical_align = "center", horizontally_stretchable = true, horizontal_spacing = 12},
                  children = {
                    {
                      type = "label",
                      style = "subheader_caption_label",
                      ref = {"subheader_title"},
                      style_mods = {horizontally_squashable = true, maximal_width = 300},
                    },
                    {
                      type = "empty-widget",
                      style_mods = {horizontally_stretchable = true, horizontally_squashable = true}
                    },
                    {
                      type = "label",
                      caption = {"", {"gui-explore-mods.sort-by"}, ":"},
                      style_mods = {right_padding = -8}
                    },
                    {
                      type = "drop-down",
                      items = sort_labels,
                      selected_index = 1,
                      mouse_button_filter = {"left"},
                      ref = {"sort_results_dropdown"},
                      handler = {[defines.events.on_gui_selection_state_changed] = SearchGui.sort_results_dropdown_changed},
                    },
                    {
                      type = "sprite-button",
                      style = "tool_button",
                      sprite = "utility/refresh",
                      tooltip = {"gui.refresh"},
                      mouse_button_filter = {"left"},
                      handler = {[defines.events.on_gui_click] = SearchGui.start_search_immediate},
                    },
                  }
                }
              }
            },
            {
              type = "flow",
              direction = "horizontal",
              children = {
                {
                  type = "scroll-pane",
                  ref = {"filters"},
                  style = "naked_scroll_pane",
                  horizontal_scroll_policy = "never",
                  vertical_scroll_policy = "auto",
                  style_mods = {padding = 12, right_padding = 6},
                  children = {
                    {
                      type = "choose-elem-button",
                      style = "slot_button_in_shallow_frame",
                      elem_type = "signal",
                      mouse_button_filter = {"left"},
                      ref = {"item_select"},
                      style_mods = {
                        width = 84,
                        height = 84,
                      },
                      handler = {[defines.events.on_gui_elem_changed] = SearchGui.start_search}
                    },
                    {
                      type = "checkbox",
                      state = true,
                      caption = {"search-gui.all-qualities"},
                      visible = script.feature_flags.quality,
                      ref = {"all_qualities"},
                      handler = {[defines.events.on_gui_checked_state_changed] = SearchGui.start_search}
                    },
                    {
                      type = "checkbox",
                      state = true,
                      caption = {"search-gui.all-surfaces"},
                      visible = storage.multiple_surfaces,
                      ref = {"all_surfaces"},
                      handler = {[defines.events.on_gui_checked_state_changed] = SearchGui.start_search}
                    },
                    {
                      type = "line",
                      ref = {"scope_line"},
                      visible = script.feature_flags.quality or storage.multiple_surfaces,
                    },
                    {
                      type = "checkbox",
                      state = true,
                      caption = {"search-gui.consumers-name"},
                      tooltip = {"search-gui.consumers-tooltip", "[entity=assembling-machine-2][entity=chemical-plant][entity=steel-furnace][entity=burner-mining-drill][entity=boiler][entity=gun-turret]"},
                      ref = {"include_consumers"},
                      handler = {[defines.events.on_gui_checked_state_changed] = SearchGui.start_search}
                    },
                    {
                      type = "checkbox",
                      state = true,
                      caption = {"search-gui.producers-name"},
                      tooltip = {"search-gui.producers-tooltip", "[entity=assembling-machine-2][entity=chemical-plant][entity=steel-furnace][entity=electric-mining-drill][entity=pumpjack]"},
                      ref = {"include_machines"},
                      handler = {[defines.events.on_gui_checked_state_changed] = SearchGui.start_search}
                    },
                    {
                      type = "checkbox",
                      state = false,
                      caption = {"search-gui.storage-name"},
                      tooltip = {"search-gui.storage-tooltip", "[entity=steel-chest][entity=storage-chest][entity=storage-tank][entity=car][entity=spidertron][entity=cargo-wagon][entity=roboport]"},
                      ref = {"include_inventories"},
                      handler = {[defines.events.on_gui_checked_state_changed] = SearchGui.start_search}
                    },
                    {
                      type = "checkbox",
                      state = false,
                      caption = {"search-gui.logistics-name"},
                      tooltip = {"search-gui.logistics-tooltip", "[entity=fast-transport-belt][entity=fast-underground-belt][entity=fast-splitter][entity=pipe][entity=fast-inserter][entity=logistic-robot]"},
                      ref = {"include_logistics"},
                      handler = {[defines.events.on_gui_checked_state_changed] = SearchGui.start_search}
                    },
                    {
                      type = "checkbox",
                      state = false,
                      caption = {"search-gui.modules-name"},
                      tooltip = {"search-gui.modules-tooltip", "[entity=assembling-machine-2][entity=steel-furnace][entity=electric-mining-drill][entity=beacon][entity=lab][entity=rocket-silo]"},
                      ref = {"include_modules"},
                      handler = {[defines.events.on_gui_checked_state_changed] = SearchGui.start_search}
                    },
                    {
                      type = "checkbox",
                      state = false,
                      caption = {"search-gui.entities-name"},
                      tooltip = {"search-gui.entities-tooltip"},
                      ref = {"include_entities"},
                      handler = {[defines.events.on_gui_checked_state_changed] = SearchGui.start_search}
                    },
                    {
                      type = "checkbox",
                      state = false,
                      caption = {"search-gui.ground-items-name"},
                      tooltip = {"search-gui.ground-items-tooltip"},
                      ref = {"include_ground_items"},
                      handler = {[defines.events.on_gui_checked_state_changed] = SearchGui.start_search}
                    },
                    {
                      type = "checkbox",
                      state = false,
                      caption = {"search-gui.requesters-name"},
                      tooltip = {"search-gui.requesters-tooltip", "[entity=requester-chest][entity=buffer-chest]"},
                      ref = {"include_requesters"},
                      handler = {[defines.events.on_gui_checked_state_changed] = SearchGui.start_search}
                    },
                    {
                      type = "checkbox",
                      state = false,
                      caption = {"search-gui.signals-name"},
                      tooltip = {"search-gui.signals-tooltip"},
                      ref = {"include_signals"},
                      handler = {[defines.events.on_gui_checked_state_changed] = SearchGui.start_search}
                    },
                    {
                      type = "checkbox",
                      state = false,
                      caption = {"search-gui.map-tags-name"},
                      tooltip = {"search-gui.map-tags-tooltip"},
                      ref = {"include_map_tags"},
                      handler = {[defines.events.on_gui_checked_state_changed] = SearchGui.start_search}
                    },
                    --[[{
                      type = "sprite-button",
                      style = "slot_sized_button",
                      sprite = "utility/search_icon",
                      mouse_button_filter = {"left"},
                      ref = {"search"},
                      actions = {
                        on_click = {gui = "search", action = "search"}
                      }
                    },]]
                  },
                },
                {
                  type = "scroll-pane",
                  ref = {"results_pane"},
                  style = "naked_scroll_pane",
                  horizontal_scroll_policy = "auto",
                  vertical_scroll_policy = "auto-and-reserve-space",
                  style_mods = {top_padding = 12, bottom_padding = 12, left_padding = 6},
                  children = {
                    {
                      type = "flow",
                      direction = "vertical",
                      children = {
                        {
                          type = "flow",
                          direction = "vertical",
                          children = {
                            {
                              type = "label",
                              ref = { "searching_label" },
                              visible = false,
                              caption = {"search-gui.searching"},
                              tooltip = {"search-gui.searching-tooltip", {"", "[font=default-semibold]", {"mod-setting-name.fs-non-blocking-search"}, "[/font]"}}
                            },
                            {
                              type = "progressbar",
                              ref = { "search_progressbar" },
                              visible = false,
                              value = 0
                            }
                          }
                        },
                        {
                          type = "flow",
                          ref = {"result_flow"},
                          direction = "vertical",
                          children = {
                            {
                              type = "label",
                              caption = {"search-gui.explanation"},
                            }
                          }
                        }
                      }
                    }
                  }
                }
              }
            },
          }
        },
      }
    }
  })
  ---@cast refs SearchGuiRefs
  SearchGui.fit(player, refs)
  refs.frame.force_auto_center()
  local player_data = {refs = refs, sort_results_by = "name"}
  storage.players[player.index] = player_data
  return player_data
end

---@param player LuaPlayer
---@param player_data PlayerData
function SearchGui.open(player, player_data)
  if not player_data or not player_data.refs.frame.valid then
    player_data = SearchGui.build(player)
  end
  local refs = player_data.refs
  if not player_data.pinned then
    player.opened = refs.frame
  end
  -- Closing the previous window may have started a different interaction.
  if not player.valid or not refs.frame.valid or storage.players[player.index] ~= player_data then return end
  if not player_data.pinned and player.opened ~= refs.frame then return end
  refs.frame.visible = true
  refs.frame.bring_to_front()
  player.set_shortcut_toggled("search-factory", true)
  if player_data.recent_dirty ~= false then SearchGui.update_recent_panel(player_data) end
  return player_data
end

---@param player LuaPlayer
---@param player_data PlayerData
function SearchGui.destroy(player, player_data)
  local main_frame = player_data.refs.frame
  if main_frame and main_frame.valid then
    main_frame.destroy()
  end
  storage.players[player.index] = nil
  SearchGui.after_close(player)
end

---@param player LuaPlayer
---@param player_data PlayerData
function SearchGui.close(player, player_data)
  if player_data.ignore_close then
    -- Set when the pin button is pressed just before changing player.opened
    player_data.ignore_close = false
  else
    local refs = player_data.refs
    refs.frame.visible = false
    if player.opened == refs.frame then
      player.opened = nil
    end
    --SearchGui.destroy(player, player_data)
    SearchGui.after_close(player)
  end
end

---@param player LuaPlayer
---@param player_data PlayerData
function SearchGui.toggle_pin(player, player_data)
  player_data.pinned = not player_data.pinned
  player_data.refs.pin_button.toggled = player_data.pinned
  if player_data.pinned then
    if player.opened == player_data.refs.frame then
      player_data.ignore_close = true
      player.opened = nil
      player_data.ignore_close = false
    end
    player_data.refs.close_button.tooltip = {"gui.close"}
  else
    local frame = player_data.refs.frame
    player.opened = frame
    if not player.valid or not frame.valid or storage.players[player.index] ~= player_data then return end
    if player.opened ~= frame then
      player_data.pinned, player_data.refs.pin_button.toggled = true, true
      return
    end
    frame.force_auto_center()
    player_data.refs.close_button.tooltip = {"gui.close-instruction"}
  end
end

---@param player LuaPlayer
function SearchGui.after_close(player)
  player.set_shortcut_toggled("search-factory", false)
  if player.mod_settings["fs-clear-highlights-with-gui"].value then
    ResultLocation.clear_markers(player)
  end
end

---@param player LuaPlayer
---@param player_data PlayerData
function SearchGui.toggle(player, player_data)
  if player_data and player_data.refs.frame.valid and player_data.refs.frame.visible then
    SearchGui.close(player, player_data)
  else
    SearchGui.open(player, player_data)
  end
end

---@param player LuaPlayer
---@param player_data PlayerData
---@param element LuaGuiElement sprite-button
---@param mouse_button defines.mouse_button_type
function SearchGui.open_location_on_map(player, player_data, element, mouse_button)
  local tags = element.tags
  local location = tags -- results from a pre-paging save carry their own boxes
  if tags.fs_block then location = Pages.location(player, player_data, element, tags) end
  if not location then return end
  local shown
  if mouse_button == defines.mouse_button_type.left then
    shown = ResultLocation.open(player, location)
  elseif mouse_button == defines.mouse_button_type.right then
    shown = ResultLocation.highlight(player, location)
  else
    return
  end
  if not shown then
    if element.valid then element.enabled = false end
    return
  end

  if not player.valid or not element.valid or storage.players[player.index] ~= player_data then return end
  if tags.fs_block then
    local view = player_data.result_sort
    if not (view and view.blocks and view.blocks[tags.fs_block] == location.block) then return end
    view.selected = {block = tags.fs_block, order = tags.fs_order}
  end
  local highlighted_button = player_data.refs.highlighted_button
  if highlighted_button and highlighted_button.valid then
    highlighted_button.style = "slot_button"
  end
  element.style = "yellow_slot_button"
  player_data.refs.highlighted_button = element
end

---@param refs SearchGuiRefs
---@return SearchGuiState
local function generate_state(refs)
  return {
    all_qualities = refs.all_qualities.visible and refs.all_qualities.state or false,
    all_surfaces = refs.all_surfaces.visible and refs.all_surfaces.state or false,
    consumers = refs.include_consumers.state,
    producers = refs.include_machines.state,
    storage = refs.include_inventories.state,
    logistics = refs.include_logistics.state,
    modules = refs.include_modules.state,
    requesters = refs.include_requesters.state,
    ground_items = refs.include_ground_items.state,
    entities = refs.include_entities.state,
    signals = refs.include_signals.state,
    map_tags = refs.include_map_tags.state,
  }
end

---@param state SearchGuiState
---@return boolean
local function is_valid_state(state)
  local are_any_checked = false
  for name, checked in pairs(state) do
    if name ~= "all_qualities" and name ~= "all_surfaces" then
      are_any_checked = are_any_checked or checked
    end
  end
  return are_any_checked
end

---@param player LuaPlayer
---@param player_data PlayerData
---@param immediate boolean?
function SearchGui.start_search(player, player_data, _, _, immediate)
  local refs = player_data.refs
  local elem_button = refs.item_select
  local item = elem_button.elem_value --[[@as SignalID]]
  storage.current_searches[player.index] = nil
  player_data.result_all_surfaces = nil
  player_data.result_force = nil
  player_data.result_surfaces = nil
  player_data.result_sort = nil
  refs.highlighted_button = nil
  local title = item and get_signal_name(item)
  refs.subheader_title.caption = title or ""
  refs.subheader_title.tooltip = title
  local search_started = false
  if item then
    local state = generate_state(refs)
    if is_valid_state(state) then
      if item.type == "fluid" then
        item.quality = nil
      elseif state.all_qualities then
        item.quality = "any"
      end
      player_data.result_all_surfaces = state.all_surfaces
      search_started = Search.find_machines(item, state, player, immediate)
      if search_started then
        SearchGui.build_loading_results(refs) -- Counting chunks for a percentage would block startup.
      else
        SearchGui.build_results({}, {}, player_data)
      end
    else
      SearchGui.build_invalid_state(refs.result_flow)
    end
  else
    SearchGui.clear_results(refs.result_flow)
    ResultLocation.clear_markers(player)
  end
  refs.sort_results_dropdown.enabled = not search_started
  if not search_started then
    Search.sync_tick()
    SearchGui.hide_search_progress(refs)
  end

  -- SignalID reads omit the type for items; interop v1 still publishes their names.
  if item and item.name and (not item.type or item.type == "item" or item.type == "fluid") then
    interop.raise_item_selected(player.index, item.name, item.type)
  end
end

---@param player LuaPlayer
---@param player_data PlayerData
function SearchGui.start_search_immediate(player, player_data)
  SearchGui.start_search(player, player_data, nil, nil, true)
end

---@param player LuaPlayer
---@param player_data PlayerData
function SearchGui.sort_results_dropdown_changed(player, player_data)
  local option = sort_options[player_data.refs.sort_results_dropdown.selected_index]
  if not option or option.id == player_data.sort_results_by then return end
  -- A selection already dispatched when a restart clears the last page
  -- still belongs to this viewer. Future pages read the same preference.
  player_data.sort_results_by = option.id
  if player_data.result_force ~= player.force then return end
  if player_data.result_sort and player_data.result_sort.blocks then
    return Pages.sort(player_data, option.id, less)
  end
  -- Buttons already in a save from before paging still use compact sort keys.
  for _, block in ipairs(player_data.result_sort or {}) do
    if block.surface.valid and block.grid.valid then
      local keys, previous = block.keys, {}
      for i, key in ipairs(keys) do
        previous[i] = key
        key.slot = i
      end
      table.sort(keys, function(a, b) return less(a, b, option.id) end)
      -- Move each button at most once into its final slot; keep scroll and selection.
      for i, key in ipairs(keys) do
        local from = key.slot
        if i ~= from then
          block.grid.swap_children(i, from)
          previous[from] = previous[i]
          previous[from].slot = from
        end
        key.slot = nil
      end
    end
  end
end

---@param player_data PlayerData
function SearchGui.update_recent_panel(player_data)
  local flow = player_data.refs.recent_items_flow
  if not flow or not flow.valid then return end
  player_data.recent_dirty = false
  flow.clear()

  local items = storage.recent_external_items and storage.recent_external_items[player_data.refs.frame.player_index]
  if not items or #items == 0 then return end

  for _, entry in ipairs(items) do
    local kind = interop.selection_kind(entry.item_name, entry.item_type)
    if kind then
      local sprite_path = kind .. "/" .. entry.item_name
      local proto = kind == "fluid" and prototypes.fluid[entry.item_name] or prototypes.item[entry.item_name]
      local tooltip = proto.localised_name
      gui.add(flow, {
        {
          type = "sprite-button",
          sprite = sprite_path,
          tooltip = tooltip,
          style = "frame_action_button",
          tags = {fs_recent_item_name = entry.item_name, fs_recent_type = kind},
          handler = {[defines.events.on_gui_click] = SearchGui.on_recent_item_clicked},
        }
      })
    end
  end
end

---@param player LuaPlayer
---@param player_data PlayerData
---@param element LuaGuiElement
function SearchGui.on_recent_item_clicked(player, player_data, element)
  local item_name = element.tags.fs_recent_item_name
  if not item_name then return end

  local sig_type = interop.selection_kind(item_name, element.tags.fs_recent_type)
  if not sig_type then return end

  player_data.refs.item_select.elem_value = { type = sig_type, name = item_name }
  SearchGui.start_search(player, player_data)
end

gui.add_handlers(SearchGui,
  function(event, handler)
    local player = game.get_player(event.player_index)  ---@cast player -?
    local player_data = storage.players[event.player_index]
    if not player or not player_data or not player_data.refs.frame.valid then return end
    local element = event.element
    if not (element and element.valid and element.get_mod() == script.mod_name) then return end
    local mouse_button = event.button
    handler(player, player_data, element, mouse_button)
  end
)

--[[event.on_gui_closed(  -- TODO covered by frame element handler?
  function(event)
    if event.element and event.element.name == "fs_frame" then
      local player = game.get_player(event.player_index)
      SearchGui.close(player, storage.players[event.player_index])
    end
  end
)]]

return SearchGui
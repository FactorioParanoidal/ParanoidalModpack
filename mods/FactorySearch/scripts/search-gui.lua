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
  end
  return prototype and prototype.localised_name
end

local categories = {"consumers", "producers", "storage", "logistics", "modules", "entities",
  "ground_items", "requesters", "signals", "map_tags"}

-- Keep unlike units separate. Ties use scan order, not the previous dropdown choice.
local function sort_key(group, index)
  return {
    name = group.entity_name, distance = group.distance, order = index,
    rank = group.resource_count and 1 or group.resource_percent and 2 or group.item_count and 3
      or group.fluid_count and 4 or 5,
    amount = group.resource_count or group.resource_percent or group.item_count or group.fluid_count
      or group.module_count or group.request_count or group.count,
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

-- Only completed surfaces reach the renderer. Do not retain selection boxes,
-- inventories or other search data a second time just to reorder the buttons.
local function category_grids(surface_index, data, mode, partial)
  local grids, sortable = {}, {}
  for _, category in ipairs(categories) do
    local groups = data[category]
    if groups and #groups > 0 then
      local grid = {type = "table", column_count = 10, style = "slot_table"}
      if #groups > 1 then
        -- Partial publications redisplay already completed surfaces. Sort them once.
        if not groups[1].sort_key then
          for i, group in ipairs(groups) do group.sort_key = sort_key(group, i) end
          table.sort(groups, function(a, b) return less(a.sort_key, b.sort_key, mode) end)
        end
        if not partial then
          local keys = {}
          for i, group in ipairs(groups) do keys[i] = group.sort_key end
          sortable[category] = keys
          grid.ref = {category}
        end
      end
      grid.children = SearchGui.build_surface_category_results(surface_index, groups)
      grids[#grids + 1] = grid
    end
  end
  return grids, sortable
end

---@param surface_index uint32
---@param entity_groups EntityGroup[]
---@return GuiElemDef[]
function SearchGui.build_surface_category_results(surface_index, entity_groups)
  local gui_elements = {}
  for _, group in ipairs(entity_groups) do
    local entity_name = group.entity_name
    local distance_info = {""}
    if group.distance then
      distance_info = {"", "\n[font=default-semibold][color=255, 230, 192]", {"search-gui.distance-tooltip"}, ":[/color][/font] ", util.format_number(math.ceil(group.distance), true), "m"}
    end
    local extra_info = {""}
    if group.recipe_list then
      local number_of_recipes = 0
      for _ in pairs(group.recipe_list) do
        number_of_recipes = number_of_recipes + 1
        if number_of_recipes > 10 then break end
      end
      if number_of_recipes <= 10 then
        local multiple_recipes = number_of_recipes > 1
        -- Localised strings must not have more than 20 parameters
        for name, recipe_info in pairs(group.recipe_list) do
          local string = "\n"
          if multiple_recipes then
            string = string .. "[font=default-bold]" .. recipe_info.count .. " × [/font]"
          end
          string = string .. "[recipe=" .. name .. "] "
          table.insert(extra_info, string)
          table.insert(extra_info, recipe_info.localised_name)
        end
      end
    end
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
      extra_info = {"", "\n", {"search-gui.total-resource-percent"}, ": ", util.format_number(math.floor(group.resource_percent), true), "%"}
    end
    local sprite = "entity/" .. entity_name
    if not helpers.is_valid_sprite_path(sprite) then
      sprite = "item/" .. entity_name
      if not helpers.is_valid_sprite_path(sprite) then
        sprite = "fluid/" .. entity_name
        if not helpers.is_valid_sprite_path(sprite) then
          sprite = "recipe/" .. entity_name
          if not helpers.is_valid_sprite_path(sprite) then
            sprite = "virtual-signal/" .. entity_name
            if not helpers.is_valid_sprite_path(sprite) then
              sprite = "utility/questionmark"
            end
          end
        end
      end
    end
    table.insert(gui_elements,
      {
        type = "sprite-button",
        sprite = sprite,
        tooltip = {"", "[font=default-bold]", group.localised_name, "[/font]", distance_info, extra_info, "\n", {"search-gui.result-tooltip"}},
        style = "slot_button",
        number = group.resource_count or group.count, -- infinite deposits: locations here, percentage in tooltip
        tags = {position = group.avg_position, surface_index = surface_index, selection_boxes = group.selection_boxes, group_selection_box = group.selection_box},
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

---@param data table<uint32, SurfaceData>
---@param statistics table<uint32, SurfaceStatistics>
---@param player_data PlayerData
---@param force LuaForce?
---@param surfaces table<uint32, LuaSurface>?
---@param partial boolean?
function SearchGui.build_results(data, statistics, player_data, force, surfaces, partial)
  local frame = player_data.refs.result_flow
  if not (frame and frame.valid) then return end

  frame.clear()
  -- Keep only identities published by this view, not a mutable reference to the scan table.
  local published = {}
  player_data.result_force = force
  player_data.result_surfaces = published
  local result_sort = {}
  player_data.result_sort = result_sort
  local surface_count = 0
  for index, surface in pairs(surfaces or {}) do
    if surface.valid then
      published[index] = surface
      surface_count = surface_count + 1
    end
  end
  local include_surface_name = partial or surface_count > 1

  -- Each surface shows stock accessible there. Only published, still-valid surfaces
  -- contribute to the cross-surface total. For a changing stock use the observation
  -- on the lowest indexed included surface, never twice the same inventory.
  if surface_count > 1 then
    local ids, seen, total, linked = {}, {}, 0, false
    for id in pairs(published) do if statistics[id] then ids[#ids + 1] = id end end
    table.sort(ids)
    for _, id in ipairs(ids) do
      local st = statistics[id]
      total = total + (st.item_count or 0)
      for key, amount in pairs(st.linked_stock or {}) do
        linked = true
        if seen[key] then total = total - amount else seen[key] = true end
      end
    end
    if linked then gui.add(frame, {count_label({"search-gui.unique-items"}, total)}) end
  end
  local result_found = false
  for index, surface_data in pairs(data) do
    local surface = published[index]
    if not surface then goto continue end
    local surface_contains_results = false
    for _, category_data in pairs(surface_data) do
      if next(category_data) then surface_contains_results = true; break end
    end
    result_found = result_found or surface_contains_results
    if not surface_contains_results then
      goto continue
    end

    local grids, sortable = category_grids(index, surface_data, player_data.sort_results_by, partial)
    local elements = gui.add(frame, {
      SearchGui.build_surface_name(include_surface_name, surface),
      SearchGui.build_surface_count(statistics[index], include_surface_name),
      {type = "frame", direction = "vertical", style = "slot_button_deep_frame", children = grids},
    })
    for category, keys in pairs(sortable) do
      result_sort[#result_sort + 1] = {grid = elements[category], keys = keys, surface = surface}
    end
    ::continue::
  end

  if not result_found and not partial then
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
  SearchGui.clear_results(refs.result_flow)
  ResultLocation.clear_markers(player)
  if not storage.current_searches[player.index] then
    SearchGui.hide_search_progress(refs)
    refs.sort_results_dropdown.enabled = true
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
  local refs = gui.add(player.gui.screen, {
    {
      type = "frame",
      name = "fs_frame",
      direction = "vertical",
      visible = true,
      ref = {"frame"},
      style_mods = {maximal_height = 800},
      handler = {
        [defines.events.on_gui_closed] = SearchGui.close,  -- TODO check that this works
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
                  type = "flow",
                  direction = "vertical",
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
                  style = "naked_scroll_pane",
                  horizontal_scroll_policy = "never",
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
  refs.frame.visible = true
  refs.frame.bring_to_front()
  player.set_shortcut_toggled("search-factory", true)
  SearchGui.update_recent_panel(player_data)
end

---@param player LuaPlayer
---@param player_data PlayerData
function SearchGui.destroy(player, player_data)
  local main_frame = player_data.refs.frame
  if main_frame then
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
    player_data.ignore_close = true
    player.opened = nil
    player_data.refs.close_button.tooltip = {"gui.close"}
  else
    player.opened = player_data.refs.frame
    player_data.refs.frame.force_auto_center()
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
  local tags = element.tags  --[[@as ResultLocationData]]
  local shown
  if mouse_button == defines.mouse_button_type.left then
    shown = ResultLocation.open(player, tags)
  elseif mouse_button == defines.mouse_button_type.right then
    shown = ResultLocation.highlight(player, tags)
  else
    return
  end
  if not shown then
    if element.valid then element.enabled = false end
    return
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
  player_data.result_force = nil
  player_data.result_surfaces = nil
  player_data.result_sort = nil
  refs.subheader_title.caption = item and get_signal_name(item) or ""
  local search_started = false
  if item then
    local state = generate_state(refs)
    if is_valid_state(state) then
      if state.all_qualities then
        item.quality = "any"
      end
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
    interop.raise_item_selected(player.index, item.name)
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
  if not option or option.id == player_data.sort_results_by or storage.current_searches[player.index] then return end
  player_data.sort_results_by = option.id
  if player_data.result_force ~= player.force then return end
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

  flow.clear()

  local items = storage.recent_external_items and storage.recent_external_items[player_data.refs.frame.player_index]
  if not items or #items == 0 then return end

  for _, entry in ipairs(items) do
    local sprite_path
    if prototypes.item[entry.item_name] then
      sprite_path = "item/" .. entry.item_name
    elseif prototypes.fluid[entry.item_name] then
      sprite_path = "fluid/" .. entry.item_name
    end

    if sprite_path then
      local proto = prototypes.item[entry.item_name] or prototypes.fluid[entry.item_name]
      local tooltip = proto and proto.localised_name or entry.item_name
      gui.add(flow, {
        {
          type = "sprite-button",
          sprite = sprite_path,
          tooltip = tooltip,
          style = "frame_action_button",
          tags = { fs_recent_item_name = entry.item_name },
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

  local sig_type
  if prototypes.item[item_name] then
    sig_type = "item"
  elseif prototypes.fluid[item_name] then
    sig_type = "fluid"
  else
    return
  end

  player_data.refs.item_select.elem_value = { type = sig_type, name = item_name }
  SearchGui.start_search(player, player_data)
end

gui.add_handlers(SearchGui,
  function(event, handler)
    local player = game.get_player(event.player_index)  ---@cast player -?
    local player_data = storage.players[event.player_index]
    local element = event.element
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
-- Only complete surfaces enter the view. Keep the search groups by reference;
-- GUI tags are addresses, never copies of thousands of selection boxes.
local Pages = {}
local PAGE_SIZE = 80
local categories = {"consumers", "producers", "storage", "logistics", "modules", "entities",
  "ground_items", "requesters", "signals", "map_tags"}

local function page_of(index)
  return math.floor((index - 1) / PAGE_SIZE) + 1
end

local function sort(block, mode, less, selected)
  local groups = block.groups
  table.sort(groups, function(a, b) return less(a.sort_key, b.sort_key, mode) end)
  if selected and selected.block == block.id then
    for i, group in ipairs(groups) do
      if group.sort_key.order == selected.order then block.page = page_of(i); break end
    end
  end
end

local function draw(data, block)
  local groups, page = block.groups, block.page
  local first = (page - 1) * PAGE_SIZE + 1
  local last = math.min(#groups, first + PAGE_SIZE - 1)
  local selected = data.result_sort.selected
  local highlighted = data.refs.highlighted_button
  if highlighted and (not highlighted.valid or highlighted.parent == block.grid) then
    data.refs.highlighted_button = nil
  end
  block.grid.clear()
  local children = SearchGui.build_surface_category_results(block.surface.index, groups, block.id, first, last)
  if selected and selected.block == block.id then
    for i = first, last do
      if groups[i].sort_key.order == selected.order then
        local button = children[i - first + 1]
        button.style, button.ref = "yellow_slot_button", {"selected"}
        break
      end
    end
  end
  local refs = gui.add(block.grid, children)
  if refs.selected then data.refs.highlighted_button = refs.selected end
  if block.counter then
    block.counter.caption = {"search-gui.group-range", first, last, #groups}
    block.back.enabled, block.forward.enabled = first > 1, last < #groups
  end
end

local function navigation(id, delta, ref, caption, tip)
  return {type = "button", caption = caption, tooltip = {"search-gui." .. tip}, ref = {ref},
    style_mods = {width = 38, height = 28}, mouse_button_filter = {"left"},
    tags = {fs_block = id, fs_delta = delta}, handler = {[defines.events.on_gui_click] = SearchGui.turn_page}}
end

function Pages.add(data, root, surface, source, key, less)
  local view = data.result_sort
  for _, category in ipairs(categories) do
    local groups = source[category]
    if groups and #groups > 0 then
      local id = #view.blocks + 1
      local block = {id = id, surface = surface, groups = groups, page = 1}
      view.blocks[id] = block
      -- An in-progress search from a previous version may already have keys.
      for i, group in ipairs(groups) do group.sort_key = key(group, group.sort_key and group.sort_key.order or i) end
      if #groups > 1 then sort(block, data.sort_results_by, less) end
      local header = {{type = "label", style = "bold_label", caption = {"search-gui." .. category:gsub("_", "-") .. "-name"}}}
      if #groups > PAGE_SIZE then
        header[2] = {type = "empty-widget", style_mods = {horizontally_stretchable = true}}
        header[3] = navigation(id, -1, "back", "<", "previous-page")
        header[4] = {type = "label", ref = {"counter"}}
        header[5] = navigation(id, 1, "forward", ">", "next-page")
      end
      local refs = gui.add(root, {
        {type = "flow", direction = "horizontal", style_mods = {vertical_align = "center", horizontally_stretchable = true}, children = header},
        {type = "frame", style = "slot_button_deep_frame", direction = "vertical", children = {
          {type = "table", ref = {"grid"}, column_count = 10, style = "slot_table"},
        }},
      })
      block.grid, block.counter, block.back, block.forward = refs.grid, refs.counter, refs.back, refs.forward
      draw(data, block)
    end
  end
end

local function lookup(player, data, tags)
  local view = data.result_sort
  local block = view and view.blocks and view.blocks[tags.fs_block]
  if not block or not block.groups or not block.grid.valid or not block.surface.valid or data.result_force ~= player.force then return end
  if not data.result_surfaces or data.result_surfaces[block.surface.index] ~= block.surface then return end
  return block
end

function Pages.turn(player, data, element)
  local tags = element.tags
  local block = lookup(player, data, tags)
  if not block or (element ~= block.forward and element ~= block.back) then return end
  local page = block.page + tags.fs_delta
  if page < 1 or page > page_of(#block.groups) then return end
  block.page = page
  draw(data, block)
end

function Pages.location(player, data, element, tags)
  local block = lookup(player, data, tags)
  if not block or element.parent ~= block.grid or type(tags.fs_position) ~= "number" or page_of(tags.fs_position) ~= block.page then return end
  local group = block.groups[tags.fs_position]
  if not group or group.sort_key.order ~= tags.fs_order then return end
  return {surface_index = block.surface.index, block = block, position = group.avg_position,
    selection_boxes = group.selection_boxes, group_selection_box = group.selection_box}
end

-- Block IDs are embedded in buttons. Never shift later IDs when one surface
-- disappears; release the large groups and invalidate only that selection.
function Pages.remove(data, index)
  local view = data.result_sort
  local section = view and view.sections and view.sections[index]
  if not section then return end
  if section.root.valid then section.root.destroy() end
  for id = section.first, section.last do
    if view.selected and view.selected.block == id then
      view.selected, data.refs.highlighted_button = nil, nil
    end
    view.blocks[id] = false
  end
  view.sections[index] = nil
end

function Pages.sort(data, mode, less)
  local view = data.result_sort
  for _, block in ipairs(view.blocks) do
    if block and block.surface.valid and block.grid.valid and #block.groups > 1 then
      sort(block, mode, less, view.selected)
      draw(data, block)
    end
  end
end
return Pages

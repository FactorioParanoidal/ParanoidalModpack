local V = require("runtime.vectors")
local R = require("runtime.research")
local G = {ids = {}}
local names, blanks = {}, {}
for i = 1, #V.tiles do
  names[i], blanks[i] = "button" .. i, "blank" .. i
  G.ids[names[i]] = i
end
local function mark(gui, id, checked)
  local button = id and gui[names[id]]
  if button and button.state ~= checked then button.state = checked end
end
function G.sync(gui, i, offset)
  if not (gui and gui.valid) then return end
  for n = 1, offset and #V.offsets or #V.tiles do mark(gui, n, i == n) end
end
function G.select(gui, old, new)
  if not (gui and gui.valid) then return end
  if old and old ~= new then mark(gui, old, false) end
  if new then mark(gui, new, true) end
end
local function tile_grid(parent, name, kind, layout, t, selected)
  local r = layout.radius
  local grid = parent.add{type = "table", name = name .. "_" .. kind, column_count = 2 * r + 1, style = "bob_table"}
  local style = "bob_inserter_checkbox_" .. kind
  -- Walk screen rows, not ID order: 26..49 form the outer ring around 1..25.
  for y = -r, r do
    local row = V.tile_ids[y]
    for x = -r, r do
      local id = row[x]
      local ring = math.max(math.abs(x), math.abs(y))
      if ring == 0 then
        local middle = grid.add{type = "checkbox", name = "middle", state = false, style = "bob_inserter_middle"}
        middle.enabled = false
      elseif layout[ring] and R.direction(x, y, t) then
        grid.add{type = "checkbox", name = names[id], state = selected == id, style = style}
      else
        local blank = grid.add{type = "checkbox", name = blanks[id], state = false, style = "bob_inserter_blank"}
        blank.enabled = false
      end
    end
  end
  return grid
end
local function offset_grid(parent, name, selected)
  parent.add{type = "label", name = "spacer2", caption = "     "}
  local frame = parent.add{type = "table", name = "offset", column_count = 1, style = "bob_table"}
  frame.add{type = "label", name = "entity_name", style = "heading_2_label", caption = {"gui.bob-inserter-offset"}}
  local grid = frame.add{type = "table", name = name .. "_offset", column_count = 3, style = "bob_table"}
  for i = 1, #V.offsets do
    grid.add{type = "checkbox", name = names[i], state = selected == i, style = "bob_inserter_checkbox_small"}
  end
  return grid
end
local function rings(p, d, t)
  local layout = {[1] = t.long or t.long2, [2] = t.long, [3] = t.long2}
  layout[V.radius(p)], layout[V.radius(d)] = true, true
  layout.radius = layout[3] and 3 or layout[2] and 2 or 1
  return layout, (layout[1] and 1 or 0) + (layout[2] and 2 or 0) + (layout[3] and 4 or 0)
end
function G.draw(parent, name, p, d, o, t)
  local layout, mask = rings(p, d, t)
  local selected = {pickup = V.index(p), drop = V.index(d), offset = V.index(o, true), rings = mask}
  local main = parent.add{type = "table", name = "main_table", column_count = 2, style = "bob_table"}
  main.style.horizontal_spacing = 12
  for _, key in ipairs({"pickup", "drop"}) do
    main.add{type = "label", name = key .. "_label", style = "heading_2_label", caption = {"gui.bob-inserter-" .. key}}
  end
  local left = main.add{type = "frame", name = "pickup", style = "inside_shallow_frame_with_padding"}
  local right = main.add{type = "frame", name = "drop", style = "inside_shallow_frame_with_padding"}
  local holder = right.add{type = "table", name = "table", column_count = 3, style = "bob_table"}
  local pickup = tile_grid(left, name, "pickup", layout, t, selected.pickup)
  local drop = tile_grid(holder, name, "drop", layout, t, selected.drop)
  local offset = t.near and offset_grid(holder, name, selected.offset) or nil
  return pickup, drop, offset, selected
end
function G.draw_remote(data)
  local player = game.get_player(data.player_index)
  local p, d, o = V.tiles[data.pickup], V.tiles[data.drop], V.offsets[data.offset]
  if player and p and d and data.gui and data.gui.valid then
    G.draw(data.gui, data.name, p, d, o or V.offsets[5], R.read(player.force))
  end
end
-- False means the existing cells cannot represent the new layout. This can
-- happen when a paste moves a grandfathered arm off an otherwise locked ring.
function G.refresh(session, shape)
  local entity, selected = session.entity, session.selected_buttons
  shape = shape or V.editable(entity)
  if not shape or not selected or not selected.rings then return false end
  local pickup = V.pickup(entity, shape)
  local drop, offset = V.drop(entity, shape)
  local p, d, o = V.index(pickup), V.index(drop), V.index(offset, true)
  if selected.pickup ~= p or selected.drop ~= d then
    local _, mask = rings(pickup, drop, R.read(entity.force))
    if selected.rings ~= mask then return false end
    if selected.pickup ~= p then G.select(session.pickup, selected.pickup, p) end
    if selected.drop ~= d then G.select(session.drop, selected.drop, d) end
    selected.pickup, selected.drop = p, d
  end
  if selected.offset ~= o then
    G.select(session.offset, selected.offset, o)
    selected.offset = o
  end
  return true
end
return G

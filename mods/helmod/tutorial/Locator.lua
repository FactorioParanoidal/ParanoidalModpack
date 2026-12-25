-- Opt-in, per open planner. Only our strip and pointer are changed. No model,
-- preferences, element style, focus, scroll position or click is changed for the player.
local M = {}
local main, picker, editor, quantity = "HMProductionPanel", "HMRecipeSelector", "HMRecipeEdition", "HMProductEdition"
local forms = {main, picker, editor, quantity}
local supported = {[main] = true, [picker] = true, [editor] = true, [quantity] = true}
local BAR, MARK = "hm-course-guide", "hm-course-pointer"
local science, gear = "automation-science-pack", "iron-gear-wheel"
local function L(k, ...) return {"helmod_help_navigation." .. k, ...} end
local function science_row(e)
  local mid, bid, rid = e.name:match("^[^=]+=[^=]+=([^=]+)=([^=]+)=([^=]+)")
  local model = mid and storage.models and storage.models[mid]
  local b = model and (model.blocks[bid] or model.block_root)
  return b and b.id == bid and b.children[rid] and b.children[rid].name == science
end
-- Exact action + actual object tag, not a screen location, translated label or list index.
local steps = {
  {[main] = {"new-model"}},
  {[main] = {"OPEN", nil, picker}, [picker] = {"element-select", science}},
  {[main] = {"factory-action", nil, nil, science_row}, [editor] = {"factory-select", "assembling-machine-1"}},
  {[main] = {"change-time"}},
  {[main] = {"product-edition", science}, [quantity] = {"product-update", nil, nil,
    function(e) return e.name:find("=" .. science .. "=", 1, true) and e.name:match("=validation$") end}},
  {[main] = {"production-recipe-ingredient-add", gear, nil, science_row}, [picker] = {"element-select", gear}},
  {[main] = {"change-logistic"}},
}
local function find(e, prefix, spec)
  if not e.visible then return end
  local name = e.name
  if (name == prefix or name:sub(1, #prefix + 1) == prefix .. "=")
    and (e.type == "sprite-button" or e.type == "choose-elem-button" or e.type == "drop-down" or e.type == "textfield")
    and e.enabled and (not spec[2] or e.tags.name == spec[2] or name:match("=([^=]+)$") == spec[2])
    and (not spec[4] or spec[4](e)) then return e end
  for _, child in ipairs(e.children) do
    local found = find(child, prefix, spec)
    if found then return found end
  end
end
local function clear(form)
  local bar = form[BAR]
  if not bar then return end
  local node = form
  for _, key in ipairs(bar.tags.path or {}) do node = node and node[key] end
  if node and node[MARK] then node[MARK].destroy() end
  bar.destroy()
end
local function draw(form, step)
  clear(form)
  local spec = steps[step][form.name]
  if not spec then return end
  local control = find(form.content_panel, (spec[3] or form.name) .. "=" .. spec[1], spec)
  local key = "step-" .. step .. (form.name == main and "" or "-dialog")
  if not control and form.name == picker then
    local recipe = prototypes.recipe[spec[2]]
    local group = recipe and recipe.group.name
    if group and group ~= User.getParameter("recipe_group_selected") then
      control = find(form.content_panel, picker .. "=recipe-group=" .. group, {})
    end
    if control then key = "pick-group"
    else
      control = find(form.content_panel, picker .. "=recipe-filter", {})
      key = "find-recipe"
    end
  end
  local path = {}
  if control then
    -- Slots accept ignored children (like the owner's quality badge). For a text
    -- field or drop-down put the arrow immediately before it in its existing flow.
    local beside = control.type == "drop-down" or control.type == "textfield"
    local parent = beside and control.parent or control
    local mark = parent.add{type = "label", name = MARK, caption = beside and "▶" or "▼", style = "count_label",
      ignored_by_interaction = true, index = beside and control.get_index_in_parent() or nil}
    mark.style.font_color = {1, 0.78, 0.24}
    local node = parent
    while node ~= form do
      table.insert(path, 1, node.name ~= "" and node.name or node.get_index_in_parent())
      node = node.parent
    end
  end
  local bar = form.add{type = "flow", direction = "horizontal", name = BAR, index = 2, tags = {step = step, path = path}}
  bar.style.vertical_align = "center"
  local function button(action, label, tip)
    return bar.add{type = "button", name = form.name .. "=course-nav=" .. action, caption = label, tooltip = L(tip), style = "tool_button"}
  end
  button("back", "◀", "back").enabled = step > 1
  bar.add{type = "label", caption = step .. "/" .. #steps, style = "bold_label"}
  button("next", "▶", "next").enabled = step < #steps
  button("stop", "×", "stop")
  local label = bar.add{type = "label", caption = L(key)}
  label.style.single_line = false
  label.style.horizontally_squashable = true
  label.style.maximal_width = form.name == main and 500 or 230
  label.tooltip = control and L("manual") or L("missing")
end
function M.refresh(form)
  if not form.valid or not supported[form.name] then return end
  local root = Player.native().gui.screen[main]
  local bar = root and root[BAR]
  if bar then draw(form, bar.tags.step) end
end
function M.move(action)
  local screen = Player.native().gui.screen
  local root = screen[main]
  if not root then return end
  local old = root[BAR]
  if not old and action ~= "start" then return end
  local step = old and old.tags.step or 1
  if action == "next" then step = math.min(#steps, step + 1)
  elseif action == "back" then step = math.max(1, step - 1)
  elseif action == "start" then step = 1 end
  for _, id in ipairs(forms) do
    if screen[id] then
      if action == "stop" then clear(screen[id]) else draw(screen[id], step) end
    end
  end
end
function M.running(player)
  local root = player.gui.screen[main]
  return root and root[BAR] ~= nil
end
return M

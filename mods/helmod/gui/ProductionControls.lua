-- Production and the Tips close-ups use the same controls. The normal names,
-- action arguments, styles, order and tooltips belong to Helmod, not the lesson.
local M = {}

function M.new_line(parent, owner)
  local b = GuiElement.add(parent, GuiButton(owner, "new-model"):sprite("menu", defines.sprites.add_table.black, defines.sprites.add_table.black)
    :style(defines.styles.button.menu_actived_green):tooltip({"helmod_button.add-production-line"}))
  b.style.width, b.style.height = 36, 36
  return b
end

function M.recipe_group(parent, model, block)
  local group = GuiElement.add(parent, GuiFlowH("group_selector"))
  group.style.horizontal_spacing = 2
  local function add(form, icon, key)
    return GuiElement.add(group, GuiButton(form, "OPEN", model, block):sprite("menu", icon.black, icon.black)
      :style("helmod_button_menu_actived_green"):tooltip({"helmod_result-panel." .. key}))
  end
  local recipe = add("HMRecipeSelector", defines.sprites.script, "add-button-recipe")
  add("HMTechnologySelector", defines.sprites.education, "add-button-technology")
  add("HMRecipeCustomization", defines.sprites.create, "add-button-customized-recipe")
  return recipe
end

function M.time(parent, owner, model, seconds)
  local items, selected = {}, nil
  for _, base in ipairs(defines.constant.base_times) do
    items[#items + 1] = base.tooltip
    if seconds == base.value then selected = base.tooltip end
  end
  local group = GuiElement.add(parent, GuiFlowH("group_time"))
  GuiElement.add(group, GuiLabel("label_time"):caption({"helmod_data-panel.base-time", ""}):style("helmod_label_title_frame"))
  return GuiElement.add(group, GuiDropDown(owner, "change-time", model):items(items, selected))
end

function M.mode(parent, owner, model, block, index)
  local group = GuiElement.add(parent, GuiFlowH("block-computing"))
  group.style.horizontal_spacing = 10
  local items = {{"helmod_label.compute-by-element"}, {"helmod_label.compute-by-factory"}, {"helmod_label.matrix-solver"}}
  local selector = GuiElement.add(group, GuiDropDown(owner, "change-computing", model, block):items(items, items[index]))
  selector.style.font, selector.style.height = "helmod_font_default", 32
  return selector
end

function M.recipe_filter(parent, owner, state)
  return GuiElement.add(parent, GuiSwitch(owner, "recipe-filter-switch"):state(state)
    :leftLabel({"helmod_recipe-edition-panel.filter-by-product"}):rightLabel({"helmod_recipe-edition-panel.filter-by-ingredient"}))
end

return M

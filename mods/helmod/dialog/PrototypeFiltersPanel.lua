-------------------------------------------------------------------------------
---Class to build PrototypeFiltersPanel panel
---@class PrototypeFiltersPanel
PrototypeFiltersPanel = newclass(Form,function(base,classname)
  Form.init(base,classname)
  base.add_special_button = true
end)

local ImportReader = require("core.ImportReader")
local modes = nil
local filter_types = nil
local inverts = nil
local comparisons = nil
local collision_mask = {}
local collision_mask_mode = {}
local samples = {}
local sample = {name="list of production machines", type="entity", value={}}
table.insert(sample.value, { mode="and", filter="crafting-machine", invert="false"})
table.insert(sample.value, { mode="and", filter="hidden", invert="true"})
table.insert(sample.value, { mode="or", filter="type", invert="false", option="lab"})
table.insert(sample.value, { mode="or", filter="type", invert="false", option="mining-drill"})
table.insert(sample.value, { mode="or", filter="type", invert="false", option="rocket-silo"})
table.insert(samples, sample)

local sample = {name="list of production machines II", type="entity", value={}}
table.insert(sample.value, {filter="crafting-machine", mode="or"})
table.insert(sample.value, {filter="hidden", mode="and", invert="true"})
table.insert(sample.value, {filter="crafting-machine", mode="or"})
table.insert(sample.value, {filter="flag", flag="player-creation", mode="and"})
table.insert(sample.value, {filter="type", type="lab", mode="or"})
table.insert(sample.value, {filter="hidden", mode="and", invert="true"})
table.insert(sample.value, {filter="type", type="lab", mode="or"})
table.insert(sample.value, {filter="flag", flag="player-creation", mode="and"})
table.insert(sample.value, {filter="type", type="mining-drill", mode="or"})
table.insert(sample.value, {filter="hidden", mode="and", invert="true"})
table.insert(sample.value, {filter="type", type="mining-drill", mode="or"})
table.insert(sample.value, {filter="flag", flag="player-creation", mode="and"})
table.insert(sample.value, {filter="type", type="rocket-silo", mode="or"})
table.insert(sample.value, {filter="hidden", mode="and", invert="true"})
table.insert(sample.value, {filter="type", type="rocket-silo", mode="or"})
table.insert(sample.value, {filter="flag", flag="player-creation", mode="and"})
table.insert(samples, sample)

sample = {name="list of beacons", type="entity", value={}}
table.insert(sample.value, { mode="and", filter="type", invert="false", option="beacon"})
table.insert(sample.value, { mode="and", filter="hidden", invert="true"})
table.insert(samples, sample)

sample = {name="list of offshore-pumps", type="entity", value={}}
table.insert(sample.value, { mode="and", filter="type", invert="false", option="offshore-pump"})
table.insert(sample.value, { mode="and", filter="hidden", invert="true"})
table.insert(samples, sample)

sample = {name="list of modules", type="item", value={}}
table.insert(sample.value, { mode="and", filter="type", invert="false", option="module"})
table.insert(sample.value, { mode="and", filter="hidden", invert="true"})
table.insert(samples, sample)

sample = {name="list of power machines", type="entity", value={}}
for _,type in pairs({"generator", "solar-panel", "accumulator", "reactor", "burner-generator", "electric-energy-interface"}) do
  table.insert(sample.value, { mode="or", filter="type", invert="false", option=type})
end
table.insert(samples, sample)

sample = {name="list of fuels", type="item", value={}}
table.insert(sample.value, {filter = "hidden",        mode = "and", invert = "true"})
table.insert(sample.value, { mode="and", filter="fuel-value", invert="false", option={value=0,comparison=">"}})
table.insert(samples, sample)

sample = {name="Item logistic list of inserters", type="entity", value={}}
table.insert(sample.value, { mode="or", filter="type", invert="false", option="inserter"})
table.insert(samples, sample)

sample = {name="Item logistic list of belts", type="entity", value={}}
table.insert(sample.value, { mode="or", filter="type", invert="false", option="transport-belt"})
table.insert(samples, sample)

sample = {name="Item logistic list of containers", type="entity", value={}}
table.insert(sample.value, { mode="or", filter="type", invert="false", option="container"})
table.insert(sample.value, { mode="and", filter="minable", invert="false", option=nil})
table.insert(sample.value, { mode="or", filter="type", invert="false", option="logistic-container"})
table.insert(sample.value, { mode="and", filter="minable", invert="false", option=nil})
table.insert(samples, sample)

sample = {name="Item logistic list of transports", type="entity", value={}}
table.insert(sample.value, { mode="or", filter="type", invert="false", option="cargo-wagon"})
table.insert(sample.value, { mode="or", filter="type", invert="false", option="logistic-robot"})
table.insert(sample.value, { mode="or", filter="type", invert="false", option="car"})
table.insert(samples, sample)

sample = {name="Fluid logistic list of pipes", type="entity", value={}}
table.insert(sample.value, { mode="or", filter="type", invert="false", option="pipe"})
table.insert(samples, sample)

sample = {name="Fluid logistic list of containers", type="entity", value={}}
table.insert(sample.value, { mode="or", filter="type", invert="false", option="storage-tank"})
table.insert(sample.value, { mode="and", filter="minable", invert="false", option=nil})
table.insert(samples, sample)

sample = {name="Fluid logistic list of transports", type="entity", value={}}
table.insert(sample.value, { mode="or", filter="type", invert="false", option="fluid-wagon"})
table.insert(samples, sample)

-------------------------------------------------------------------------------
---On initialization
function PrototypeFiltersPanel:onInit()
  self.panelCaption = ({"helmod_result-panel.tab-button-prototype-filters"})
  self.help_button = false
end

-------------------------------------------------------------------------------
---Get Button Sprites
---@return string, string
function PrototypeFiltersPanel:getButtonSprites()
  return defines.sprites.database_method.white,defines.sprites.database_method.black
end

-------------------------------------------------------------------------------
---Is visible
---@return boolean
function PrototypeFiltersPanel:isVisible()
  return User.getModGlobalSetting("hidden_panels")
end

-------------------------------------------------------------------------------
---Is special
---@return boolean
function PrototypeFiltersPanel:isSpecial()
  return true
end

-------------------------------------------------------------------------------
---Get or create menu panel
---@return LuaGuiElement
function PrototypeFiltersPanel:getMenuPanel()
  local _, content_panel = self:getPanel()
  local panel_name = "menu-panel"
  if content_panel[panel_name] ~= nil and content_panel[panel_name].valid then
    return content_panel[panel_name]
  end
  local panel = GuiElement.add(content_panel, GuiFrameV(panel_name))
  panel.style.vertically_stretchable = true
  local display_width, _, scale = User.getMainSizes()
  local width_main = display_width/scale
  panel.style.minimal_height = 40
  panel.style.minimal_width = width_main
  return panel
end

-------------------------------------------------------------------------------
---Get or create content panel
---@return LuaGuiElement
function PrototypeFiltersPanel:getContentPanel()
  local _, content_panel = self:getPanel()
  local panel_name = "data-panel"
  if content_panel[panel_name] ~= nil and content_panel[panel_name].valid then
    return content_panel[panel_name]
  end
  local panel = GuiElement.add(content_panel, GuiFrameV(panel_name))
  panel.style.vertically_stretchable = true
  local display_width, display_height, scale = User.getMainSizes()
  local width_main = display_width/scale
  local height_main = display_height/scale
  panel.style.minimal_height = math.max(0, height_main-300)
  panel.style.minimal_width = width_main
  return panel
end

-- A saved panel may receive an event before its first redraw after loading.
-- Only cache prototype data here. Editor rows belong to the individual user.
local function prepareFilters()
  if filter_types then return end
  PrototypeFilters.initialization()
  modes = PrototypeFilters.getModes()
  inverts = PrototypeFilters.getInverts()
  comparisons = PrototypeFilters.getComparison()
  collision_mask = PrototypeFilters.getCollisionMask()
  collision_mask_mode = PrototypeFilters.getCollisionMaskMode()
  filter_types = PrototypeFilters.getTypes()
end

-------------------------------------------------------------------------------
---On update
---@param event LuaEvent
function PrototypeFiltersPanel:onUpdate(event)
  prepareFilters()
  self:updateFilter()
  self:updateResult()
end

-------------------------------------------------------------------------------
---Update header filter
---@param itable LuaGuiElement
function PrototypeFiltersPanel:addHeaderFilter(itable)
  GuiElement.add(itable, GuiLabel("mode"):caption("Режим"))
  GuiElement.add(itable, GuiLabel("invert"):caption("Инвертировать"))
  GuiElement.add(itable, GuiLabel("filter"):caption("Фильтр"))
  GuiElement.add(itable, GuiLabel("option"):caption("Параметр"))
  GuiElement.add(itable, GuiLabel("result"):caption("Строка"))
  GuiElement.add(itable, GuiLabel("action"):caption("Действие"))
end

-- A missing prototype/layer must not appear as the first valid option. Don't
-- append obsolete values to the cached choices of other rows or players.
local function choices(items, selected)
  if type(selected) ~= "string" or table.contains(items, selected) then return items end
  local copy = table.clone(items)
  copy[#copy + 1] = selected
  return copy
end

-------------------------------------------------------------------------------
---Update row filter
---@param itable LuaGuiElement
---@param prototype_filter table
---@param index number
function PrototypeFiltersPanel:addRowFilter(itable, prototype_filter, index)
  index = index or 0
  ---type col
  local prototype_filter_type = User.getParameter("prototype_filter_type") or filter_types[1]
  local PrototypeFilter = PrototypeFilters.getFilterType(prototype_filter_type)
  ---mode col
  prototype_filter.mode = prototype_filter.mode or modes[1]
  local button_mode = GuiElement.add(itable, GuiDropDown(self.classname, "change-filter-mode", index):items(modes, prototype_filter.mode))
  button_mode.style.width = 80
  ---invert col
  prototype_filter.invert = prototype_filter.invert or inverts[1]
  local button_invert = GuiElement.add(itable, GuiDropDown(self.classname, "change-filter-invert", index):items(inverts, prototype_filter.invert))
  button_invert.style.width = 80
  ---filter col
  local filters = PrototypeFilter:getFilters()
  prototype_filter.filter = prototype_filter.filter or filters[1]
  if prototype_filter_type == "item" and prototype_filter.filter == "flag" and prototype_filter.option == "hidden" then
    -- Older saved module samples used the removed item flag.
    prototype_filter.filter, prototype_filter.option = "hidden", nil
  end
  GuiElement.add(itable, GuiDropDown(self.classname, "change-prototype-filter", index):items(choices(filters, prototype_filter.filter), prototype_filter.filter))

  local options = PrototypeFilter:getOptions(prototype_filter.filter)
  if options == "comparison" then
    local comparaison_cell = GuiElement.add(itable, GuiTable("comparison", index):column(2))
    prototype_filter.option = prototype_filter.option or {comparison = comparisons[1], value = 0}
    local option = prototype_filter.option
    GuiElement.add(comparaison_cell, GuiDropDown(self.classname, "change-filter-option-comparison", index):items(choices(comparisons, option.comparison), option.comparison))
    GuiElement.add(comparaison_cell, GuiTextField(self.classname, "change-filter-option-value", index, "onchange"):text(tostring(option.value or "")))
  elseif prototype_filter.filter == "name" then
    local name_cell = GuiElement.add(itable, GuiTable("names", index):column(2))
    prototype_filter.option = prototype_filter.option or ""
    GuiElement.add(name_cell, GuiTextField(self.classname, "change-filter-option-value", index, "onchange"):text(prototype_filter.option))
  elseif prototype_filter.filter == "collision-mask" and not (prototype_filter.option and type(prototype_filter.option.mask) == "table") then
    local collision_mask_cell = GuiElement.add(itable, GuiTable("collision-mask", index):column(2))
    prototype_filter.option = prototype_filter.option or {mask = collision_mask[1], mask_mode = collision_mask_mode[1]}
    local option = prototype_filter.option
    GuiElement.add(collision_mask_cell, GuiDropDown(self.classname, "change-filter-option-collision-mask", index):items(choices(collision_mask, option.mask), option.mask))
    GuiElement.add(collision_mask_cell, GuiDropDown(self.classname, "change-filter-option-collision-mask-mode", index):items(choices(collision_mask_mode, option.mask_mode), option.mask_mode))
  elseif #options > 0 then
    -- Some built-in samples use the exported fields instead of option.
    local key = PrototypeFilters.getOptionKey(prototype_filter.filter)
    prototype_filter.option = prototype_filter.option or prototype_filter[key] or prototype_filter[prototype_filter.filter] or options[1]
    GuiElement.add(itable, GuiDropDown(self.classname, "change-filter-option", index):items(choices(options, prototype_filter.option), prototype_filter.option))
  else
    -- Composite custom options are shown in the row text, not as a single layer.
    GuiElement.add(itable, GuiLabel("option-none", index):caption(prototype_filter.option ~= nil and "…" or "Нет"))
  end
  ---result col
  local filter_value = PrototypeFiltersPanel:convertFilter(prototype_filter)
  local string_value = PrototypeFiltersPanel:tableToString(filter_value)
  local text_field = nil
  if index == 0 then
    text_field = GuiElement.add(itable, GuiTextField("change-textfield"):text(string_value))
  else
    text_field = GuiElement.add(itable, GuiTextField("change-textfield", index):text(string_value))
  end
  text_field.style.width = 400
  if index == 0 then
    GuiElement.add(itable, GuiButton(self.classname, "add-prototype-filter", index):caption("+"):style("helmod_button_small_bold"))
  else
    GuiElement.add(itable, GuiButton(self.classname, "remove-prototype-filter", index):sprite("menu", defines.sprites.close.black, defines.sprites.close.black):style("helmod_button_menu_sm_red"))
  end
end

-------------------------------------------------------------------------------
---Update filter
function PrototypeFiltersPanel:updateFilter()
  ---data
  local content_panel = self:getMenuPanel()
  content_panel.clear()
  ---type
  local choose_panel = GuiElement.add(content_panel, GuiFlowH("choose-filter"))
  choose_panel.style.horizontal_spacing = 5
  local prototype_filter_type = User.getParameter("prototype_filter_type") or filter_types[1]
  GuiElement.add(choose_panel, GuiLabel("prototype"):caption("Тип"))
  GuiElement.add(choose_panel, GuiDropDown(self.classname, "change-prototype-filter-type"):items(filter_types, prototype_filter_type))
  GuiElement.add(choose_panel, GuiLabel("sample"):caption("Образец"))
  local items = {}
  table.insert(items, "Choose a sample")
  for _,sample in pairs(samples) do
    table.insert(items, sample.name)
  end
  GuiElement.add(choose_panel, GuiDropDown(self.classname, "choose-sample"):items(items))


  local resultTable = GuiElement.add(content_panel, GuiTable("table-filter"):column(6))
  self:addHeaderFilter(resultTable)

  local PrototypeFilter = PrototypeFilters.getFilterType(prototype_filter_type)

  local prototype_filter = User.getParameter("prototype_filter")
  if prototype_filter == nil then
    prototype_filter = {}
    prototype_filter.mode = modes[1]
    prototype_filter.filter = PrototypeFilter:getFilters()[1]
    prototype_filter.option = PrototypeFilter:getOptions(prototype_filter.filter)[1] or nil
    prototype_filter.invert = inverts[1]
    User.setParameter("prototype_filter", prototype_filter)
  end
  self:addRowFilter(resultTable, prototype_filter, 0)

end

-------------------------------------------------------------------------------
---Update result
---@param prototype_filter table
---@return table
function PrototypeFiltersPanel:convertFilter(prototype_filter)
  local filter = {mode = prototype_filter.mode, invert = prototype_filter.invert == "true", filter = prototype_filter.filter}
  local option = prototype_filter.option
  if type(option) == "table" and option.comparison ~= nil then
    filter.comparison, filter.value = option.comparison, option.value
    if filter.filter == "emissions-per-second" or filter.filter == "absorptions-per-second" then
      filter.pollutant = option.pollutant or "pollution"
    end
  elseif type(option) == "table" and option.mask ~= nil then
    filter.mask, filter.mask_mode = option.mask, option.mask_mode
  elseif option ~= nil then
    filter[PrototypeFilters.getOptionKey(filter.filter)] = option
  end
  return filter
end

-------------------------------------------------------------------------------
---Table to string
---@param value table
---@return string
function PrototypeFiltersPanel:tableToString(value)
  -- Format only the outer list. A quoted name can itself contain "},".
  if value[1] == nil then return serpent.line(value) end
  local rows = {}
  for i, row in ipairs(value) do rows[i] = serpent.line(row) end
  return "{" .. table.concat(rows, ",\n") .. "}"
end

-------------------------------------------------------------------------------
---Update result
function PrototypeFiltersPanel:updateResult()
  ---data
  local content_panel = self:getContentPanel()
  content_panel.clear()
  GuiElement.add(content_panel, GuiLabel("data-label"):caption({"helmod_common.filter"}):style("helmod_label_title_frame"))

  local prototype_filters = User.getParameter("prototype_filters") or {}

  if table.size(prototype_filters) > 0 then
    local resultTable = GuiElement.add(content_panel, GuiTable("table-filters"):column(6))
    ---prototype filter
    self:addHeaderFilter(resultTable)

    for index,filter in spairs(prototype_filters) do
      self:addRowFilter(resultTable, filter, index)
    end

    local data_panel = GuiElement.add(content_panel, GuiFlowH("data"))
    ---elements list

    local filters = {}
    for _,prototype_filter in pairs(prototype_filters) do
      local filter = PrototypeFiltersPanel:convertFilter(prototype_filter)
      table.insert(filters, filter)
    end

    ---text filter
    local string_data = PrototypeFiltersPanel:tableToString(filters)
    local text_box = GuiElement.add(data_panel, GuiTextBox("string-data"):text(string_data))
    text_box.read_only=true
    text_box.style.width = 400
    text_box.style.height = 300

    ---result filter
    local elements_table = GuiElement.add(data_panel, GuiTable("table-elements"):column(20))
    local prototype_filter_type = User.getParameter("prototype_filter_type") or filter_types[1]

    local PrototypeFilter = PrototypeFilters.getFilterType(prototype_filter_type)
    -- A saved filter can refer to a removed prototype or contain an invalid numeric value.
    local ok, elements = pcall(PrototypeFilter.getElements, PrototypeFilter, filters)
    if not ok then
      GuiElement.add(elements_table, GuiSprite("filter-error"):sprite("helmod-event-error-32"):tooltip(tostring(elements)))
      return
    end
    for _,element in pairs(elements) do
      local button = GuiButtonSprite("nothing"):sprite(prototype_filter_type, element.name)
      if button.options.sprite == "" then
        button.options.sprite = "utility/questionmark"
        button:tooltip({"", element.localised_name, "\n", element.name})
      else
        button:tooltip(element.localised_name)
      end
      GuiElement.add(elements_table, button)
    end

  end

end

-- Accept an editor row or its flattened convertFilter output, not a list of rows.
local function readCustomFilter(text)
  if type(text) ~= "string" or #text > ImportReader.max_bytes then return end
  -- serpent.line emits a literal, whereas the data-only reader expects a dump.
  local row = ImportReader.read("do local _=" .. text .. ";return _;end")
  if not row then return end
  local name, mode, invert = row.filter, row.mode, row.invert
  if type(name) ~= "string" or name == "" then return end
  if mode ~= nil and mode ~= "and" and mode ~= "or" then return end
  if type(invert) == "boolean" then invert = tostring(invert) end
  if invert ~= nil and invert ~= "true" and invert ~= "false" then return end

  local option = row.option
  if option == nil then
    if row.comparison ~= nil then
      option = {comparison = row.comparison, value = row.value, pollutant = row.pollutant}
    elseif row.mask ~= nil then
      option = {mask = row.mask, mask_mode = row.mask_mode}
    else
      option = row[PrototypeFilters.getOptionKey(name)] or row[name]
    end
  end
  if type(option) == "table" then
    if name == "name" then return end -- the editor has a single text field
    if option.comparison ~= nil and (type(option.comparison) ~= "string" or type(option.value) ~= "number") then return end
    if name == "collision-mask" and (option.mask == nil or type(option.mask_mode) ~= "string") then return end
  elseif option ~= nil and (type(option) ~= "string" or name == "collision-mask") then
    return
  end
  return {filter = name, mode = mode, invert = invert, option = option}
end

-------------------------------------------------------------------------------
---On event
---@param event LuaEvent
function PrototypeFiltersPanel:onEvent(event)
  prepareFilters()
  local prototype_filter = User.getParameter("prototype_filter")
  local prototype_filters = User.getParameter("prototype_filters") or {}

  local prototype_filter_type = User.getParameter("prototype_filter_type") or filter_types[1]
  local PrototypeFilter = PrototypeFilters.getFilterType(prototype_filter_type)

  local index = tonumber(event.item1) or 0

  if event.action == "choose-sample" then
    local selected_index = event.element.selected_index - 1
    if selected_index > 0 and samples[selected_index] ~= nil then
      local sample = samples[selected_index]
      if prototype_filter_type ~= sample.type then User.setParameter("prototype_filter", nil) end
      User.setParameter("prototype_filter_type", sample.type)
      User.setParameter("prototype_filters", table.deepcopy(sample.value))
      self:onUpdate()
    end
    return
  end

  if event.action == "add-prototype-filter" then
    if prototype_filter_type == "custom" then
      local field = event.element.parent["change-textfield"]
      local filter = readCustomFilter(field.text)
      if not filter then
        field.focus()
        return
      end
      table.insert(prototype_filters, filter)
    else
      table.insert(prototype_filters, table.deepcopy(prototype_filter))
    end
    User.setParameter("prototype_filters", prototype_filters)
    self:onUpdate()
    return
  end

  if event.action == "remove-prototype-filter" then
    if #prototype_filters == 1 then
      prototype_filters = nil
    else
      table.remove(prototype_filters, index)
    end
    User.setParameter("prototype_filters", prototype_filters)
    self:onUpdate()
    return
  end

  if index > 0 then
    prototype_filter = prototype_filters[index]
  end
  -- A saved GUI may still have the previous version's ordering. Read the
  -- displayed string, not the same index in a newly generated list.
  local selected
  if event.element and event.element.type == "drop-down" then
    selected = GuiElement.getDropdownSelection(event.element)
    if type(selected) ~= "string" then return end
  end
  if event.action == "change-prototype-filter-type" then
    PrototypeFilter = PrototypeFilters.getFilterType(selected)
    if not PrototypeFilter then return end
    User.setParameter("prototype_filter_type", selected)
    prototype_filter.filter = PrototypeFilter:getFilters()[1]
    prototype_filter.option = PrototypeFilter:getOptions(prototype_filter.filter)[1]
    User.setParameter("prototype_filters", {})
  elseif event.action == "change-prototype-filter" then
    prototype_filter.filter = selected
    prototype_filter.option = PrototypeFilter:getOptions(selected)[1]
  elseif event.action == "change-filter-option" then
    prototype_filter.option = selected
  elseif event.action == "change-filter-invert" then
    prototype_filter.invert = selected
  elseif event.action == "change-filter-mode" then
    prototype_filter.mode = selected
  elseif event.action == "change-filter-option-comparison" then
    if prototype_filter.option == nil then prototype_filter.option = {value=0} end
    prototype_filter.option.comparison = selected
  end

  if event.action == "change-filter-option-value" then
    local text = event.element.text
    if prototype_filter.filter == "name" then
      prototype_filter.option = text
    else
      local value = tonumber(text)
      if prototype_filter.option == nil then prototype_filter.option = {comparison="<"} end
      prototype_filter.option.value = value
    end
    if event.name == defines.events.on_gui_text_changed then
      -- Keep the edited row for '+' without requiring Enter. Do not rebuild the focused field.
      local preview = event.element.parent.parent[index == 0 and "change-textfield" or "change-textfield=" .. index]
      if preview then preview.text = self:tableToString(self:convertFilter(prototype_filter)) end
      return
    end
  end

  if event.action == "change-filter-option-collision-mask" then
    if prototype_filter.option == nil then prototype_filter.option = {mask_mode = collision_mask_mode[1]} end
    prototype_filter.option.mask = selected
  elseif event.action == "change-filter-option-collision-mask-mode" then
    if prototype_filter.option == nil then prototype_filter.option = {mask = collision_mask[1]} end
    prototype_filter.option.mask_mode = selected
  end

  if prototype_filters ~= nil and index > 0 then
    prototype_filters[index] = prototype_filter
    User.setParameter("prototype_filters", prototype_filters)
    self:onUpdate()
  else
    User.setParameter("prototype_filter", prototype_filter)
    self:onUpdate()
  end
end
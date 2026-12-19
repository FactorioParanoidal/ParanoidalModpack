-------------------------------------------------------------------------------
---Entry from the context help button. The pack's course is in Tips and Tricks;
---the first-plan steps also work when Helmod is loaded on its own.
---@class HelpPanel
local locator = require("tutorial.Locator")
HelpPanel = newclass(Form)

function HelpPanel:onInit()
  self.panelCaption = {"helmod_help.panel-title"}
  self.help_button = false
end

function HelpPanel:onStyle(styles, width_main, height_main)
  local width = math.max(1, math.min(540, math.floor(width_main)))
  local height = math.max(1, math.min(390, math.floor(height_main)))
  styles.flow_panel = {
    width = width, minimal_width = width, maximal_width = width,
    height = height, minimal_height = height, maximal_height = height,
  }
end

function HelpPanel:onUpdate()
  local panel = self:getFrameDeepPanel("help-panel", "vertical")
  local scroll = GuiElement.add(panel, GuiScroll("help-text"))
  scroll.horizontal_scroll_policy = "never"
  scroll.vertical_scroll_policy = "auto"
  scroll.style.horizontally_stretchable = true
  scroll.style.vertically_stretchable = true
  scroll.style.maximal_height = math.max(1, self.styles.flow_panel.height - 98)
  local content = GuiElement.add(scroll, GuiFlowV("topics"))
  content.style.vertical_spacing = 8
  local function section(id, heading, body)
    GuiElement.add(content, GuiLabel(id, "title"):caption(heading):style("helmod_label_help_title"))
    local label = GuiElement.add(content, GuiLabel(id, "text"):caption(body):style("helmod_label_help_text"))
    label.style.maximal_width = math.max(1, self.styles.flow_panel.width - 64)
  end

  if script.active_mods["zzzparanoidal"] then
    section("course", {"helmod_help_navigation.course-title"},
      {"helmod_help_navigation.course", {"gui-side-menu.tips-and-tricks"}})
  end
  if Player.native().gui.screen.HMProductionPanel then
    local active = locator.running(Player.native())
    GuiElement.add(content, GuiButton(self.classname, "guide", active and "stop" or "start")
      :caption({active and "helmod_help_navigation.stop" or "helmod_help_navigation.start"}):tooltip({"helmod_help_navigation.manual"}))
  end
  section("quick", {"helmod_help_navigation.quick-title"}, {
    "helmod_help_navigation.quick",
    {"helmod_button.add-production-line"}, {"helmod_result-panel.add-button-recipe"},
    {"helmod_result-panel.col-header-output"}, {"helmod_result-panel.col-header-factory"},
    {"helmod_result-panel.col-header-input"},
  })
end

function HelpPanel:onEvent(event)
  if event.action ~= "guide" then return end
  self:close()
  locator.move(event.item1)
end

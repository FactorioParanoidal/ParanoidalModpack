-- Preset for Milestones. Paranoidal keeps some old module IDs for saves
-- after replacing their recipes. They are not goals for a new game.
local function available(name)
  local item = prototypes.item[name]
  return item and not item.hidden
end

local function milestones_preset_addons()
  local milestones = {{type = "group", name = "Resources"}}
  for _, name in ipairs({"productivity-module", "productivity-module-2", "productivity-module-3",
      "bob-productivity-module-4", "bob-productivity-module-5"}) do
    if available(name) then milestones[#milestones + 1] = {type = "item", name = name, quantity = 1} end
  end
  if available("bob-productivity-module-5") then
    milestones[#milestones + 1] = {type = "item", name = "bob-productivity-module-5", quantity = 100, next = "x10", hidden = true}
  end
  if available("bob-god-module") then
    milestones[#milestones + 1] = {type = "item", name = "bob-god-module", quantity = 1}
    for _, name in ipairs({"bob-god-module-productivity", "bob-god-module-quality"}) do
      if available(name) then
        milestones[#milestones + 1] = {type = "alias", name = name, equals = "bob-god-module", quantity = 1}
      end
    end
  end
  return {
    ["Bob's Modules"] = {required_mods = {"bobmodules"}, forbidden_mods = {}, milestones = milestones},
  }
end

remote.add_interface("bobmodules", {milestones_preset_addons = milestones_preset_addons})

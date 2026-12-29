-- Each Milestones request owns its preset and ordered rows.
local function milestones_preset_addons()
  return {
    ["Bob's Tech"] = {
      required_mods = {"bobtech"},
      forbidden_mods = {"SeaBlock", "ScienceCostTweakerM", "angelsindustries"},
      milestones = {
        {type = "group", name = "Science"},
        {type = "item", name = "bob-advanced-logistic-science-pack", quantity = 1},
        {type = "item", name = "bob-advanced-logistic-science-pack", quantity = 1000, next = "x10"},
      },
    },
  }
end

remote.add_interface("bobtech", {milestones_preset_addons = milestones_preset_addons})

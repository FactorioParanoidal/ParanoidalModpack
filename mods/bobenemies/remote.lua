-- Preset for Milestones. Base-game kill goals already exist for medium,
-- big and behemoth biters. Supply just the aliases in those three groups.
local function milestones_preset_addons()
  local milestones = {{type = "group", name = "Kills"}}
  local colors = {"piercing", "electric", "acid", "explosive", "poison", "fire"}
  for _, tier in ipairs({"small", "medium", "big", "huge", "giant", "titan", "behemoth", "leviathan"}) do
    local bob = tier == "huge" or tier == "giant" or tier == "titan" or tier == "leviathan"
    local base = (bob and "bob-" or "") .. tier .. "-biter"
    if bob or tier == "small" then
      milestones[#milestones + 1] = {type = "kill", name = base, quantity = 1}
      milestones[#milestones + 1] = {type = "kill", name = base, quantity = 1000, next = "x10"}
    end
    for _, color in ipairs(colors) do
      milestones[#milestones + 1] = {
        type = "alias", name = "bob-" .. tier .. "-" .. color .. "-biter", equals = base, quantity = 1,
      }
    end
  end
  milestones[#milestones + 1] = {type = "kill", name = "character", quantity = 1, next = "x5", hidden = true}
  return {["Bob's Enemies"] = {required_mods = {"bobenemies"}, forbidden_mods = {"SeaBlock"}, milestones = milestones}}
end
remote.add_interface("bobenemies", {milestones_preset_addons = milestones_preset_addons})

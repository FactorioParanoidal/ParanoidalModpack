-- Remote consumers receive a fresh, dense, ordered list even when optional
-- electronics, greenhouse and beacon tiers are absent.
local science = {"automation", "logistic", "military", "chemical", "production", "utility", "space"}
local metals = {"iron-plate", "copper-plate", "steel-plate", "bob-tin-plate", "bob-silver-plate", "bob-lead-plate",
  "bob-glass", "bob-gold-plate", "bob-cobalt-plate", "bob-zinc-plate", "bob-silicon-plate", "bob-nickel-plate",
  "bob-aluminium-plate", "bob-titanium-plate", "tungsten-plate", "bob-bronze-alloy", "bob-brass-alloy",
  "bob-copper-tungsten-alloy", "tungsten-carbide", "bob-gunmetal-alloy", "bob-invar-alloy", "bob-nitinol-alloy"}
local function milestones_presets()
  local rows = {}
  local function group(name) rows[#rows + 1] = {type = "group", name = name} end
  local function add(kind, name, quantity, multiplier, hidden)
    rows[#rows + 1] = {type = kind, name = name, quantity = quantity, next = multiplier, hidden = hidden}
  end
  local function one(name) add("item", name, 1) end
  local function series(name, target, hidden)
    one(name)
    add("item", name, target or 1000, "x10", hidden)
  end
  group("Science")
  for _, name in ipairs(science) do one(name .. "-science-pack") end
  for _, name in ipairs(science) do add("item", name .. "-science-pack", name == "space" and 10000 or 1000, "x10") end
  group("Resources")
  if script.active_mods.bobelectronics then series("bob-basic-circuit-board", 1000, true) end
  for _, name in ipairs({"electronic-circuit", "advanced-circuit", "processing-unit"}) do series(name, 1000, true) end
  series("bob-advanced-processing-unit", 100, true)
  for _, name in ipairs(metals) do series(name) end
  if script.active_mods.bobelectronics then one("bob-solder-alloy") end
  one("bob-cobalt-steel-alloy")
  if script.active_mods.bobgreenhouse then add("item", "wood", 100, "x10") end
  series("plastic-bar")
  series("bob-rubber")
  group("Progress")
  one("lab")
  one("locomotive")
  add("fluid", "petroleum-gas", 1)
  one("construction-robot")
  one("requester-chest")
  one("beacon")
  if script.active_mods.bobmodules then
    for _, name in ipairs({"bob-beacon-2", "bob-beacon-3"}) do if prototypes.item[name] then one(name) end end
  end
  add("technology", "rocket-silo", 1)
  add("item", "rocket-part", 100)
  one("nuclear-reactor")
  group("Kills")
  add("kill", "medium-biter", 1)
  add("kill", "big-biter", 1)
  add("kill", "behemoth-biter", 1)
  add("kill", "behemoth-biter", 1000, "x10")
  add("kill", "character", 1, "x5", true)
  return {["Bob's Mods"] = {required_mods = {"bobplates"}, forbidden_mods = {"angelsrefining"}, milestones = rows}}
end
remote.add_interface("bobplates", {
  milestones_presets = milestones_presets,
  jetpack_fuels = function() return {["bob-enriched-fuel"] = 0.8} end,
})

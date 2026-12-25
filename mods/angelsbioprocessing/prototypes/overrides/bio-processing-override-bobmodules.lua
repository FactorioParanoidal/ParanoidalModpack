local OV, raw = angelsmods.functions.OV, data.raw
local function item(name, amount) return {type = "item", name = name, amount = amount} end
local yield = "angels-bio-yield-module"
if not mods.bobmodules then
  if (mods.bobelectronics or mods.bobplates) and raw.item["bob-advanced-processing-unit"] then
    OV.modify_input(yield .. "-3", item("bob-advanced-processing-unit", "advanced-circuit"))
  end
  return
end

local group = raw["item-group"].bobmodules
if group then group.order = "lb[bobs]-d[modules]" end
local function tiered(base, tier) return tier == 1 and base or base .. "-" .. tier end
local shapes = {"splinter", "shard", "full"}
local function crystal(tier, color) return "angels-crystal-" .. shapes[tier] .. "-" .. color end
local function gate(tier, harmonic)
  local grade = tier == 3 and "" or (harmonic and "-2" or "-1")
  return "angels-bio-processing-crystal-" .. shapes[tier] .. grade
end

-- Move the crystal from a finished Base module to the matching Bob processor.
-- Pollution processors never had a Base module from which to remove it.
local function processors(family, color, native)
  for tier = 1, 3 do
    local input = crystal(tier, color)
    local processor = tiered("bob-" .. family .. "-processor", tier)
    if raw.recipe[processor] and raw.item[input] then
      if native then
        local module = tiered(family .. "-module", tier)
        OV.modify_input(module, item(input, 0))
        if tier > 1 or family == "quality" then OV.remove_prereq(module, gate(tier, family == "quality")) end
      end
      OV.modify_input(processor, item(input, 1))
    end
  end
end
OV.set_research_difficulty("modules", 30, 25)
OV.remove_prereq("modules", gate(1, false))
processors("speed", "blue", true)
processors("productivity", "red", true)
processors("efficiency", "green", true)
processors("pollution-clean", "harmonic")
processors("pollution-create", "harmonic")
if mods.quality then processors("quality", "harmonic", true) end
for tier = 2, 4 do
  OV.add_prereq("bob-modules-" .. tier, gate(tier - 1, false))
  if tier < 4 then
    local harmonic = gate(tier - 1, true)
    OV.add_prereq({"bob-pollution-clean-module-" .. tier, "bob-pollution-create-module-" .. tier}, harmonic)
    if mods.quality then OV.add_prereq("quality-module-" .. tier, harmonic) end
  end
end
if mods.bobplates then OV.add_prereq("bob-modules-2", "bob-gem-processing-3") end

-- The first three bio tiers switch to Bob ingredients. IV/V are already
-- declared with these ingredients and only need the optional solder.
local graphics = "__angelsbioprocessinggraphics__/graphics/"
local function install_yield(tier, name)
  local module, technology = raw.module[name], raw.technology[name]
  local productivity = tiered("productivity-module", tier)
  local pollution = "bob-pollution-create-module-" .. tier
  if not (module and technology and raw.recipe[name] and raw.module[productivity] and raw.module[pollution]) then return end
  local inputs = {{"!!"}}
  if tier > 1 then inputs[#inputs + 1] = item(tiered(yield, tier - 1), 1) end
  inputs[#inputs + 1] = item(productivity, 1)
  inputs[#inputs + 1] = item(pollution, 1)
  inputs[#inputs + 1] = item("angels-token-bio", 1)
  OV.patch_recipes({{name = name, ingredients = inputs}})
  OV.remove_prereq(name, tiered("efficiency-module", tier))
  OV.add_prereq(name, pollution)
  local file = "bobmodules/module-bio-productivity-bobs-" .. tier .. ".png"
  module.icon, module.icon_size = graphics .. "icons/" .. file, 64
  technology.icon, technology.icon_size = graphics .. "technology/" .. file, 256
  angelsmods.functions.move_item(name, yield, "b-y-" .. tier, "module")
  local effects = table.deepcopy(module.effect or {})
  effects.productivity, effects.pollution = tier / 10, tier / 2
  module.effect = effects
  return true
end
for tier, count in ipairs({1, 2, 3, 4, 6}) do
  local name = tiered(yield, tier)
  local available = tier > 3 or install_yield(tier, name)
  if available and raw.recipe[name] and raw.item["bob-solder"] then OV.modify_input(name, item("bob-solder", count)) end
end

-- Harmonic progression for beacons is independent of the slot schedule.
OV.modify_input("beacon", item(crystal(3, "harmonic"), 0))
OV.remove_prereq("effect-transmission", gate(3, true))
for tier = 1, 3 do
  local name = tier == 1 and "beacon" or "bob-beacon-" .. tier
  local technology = tiered("effect-transmission", tier)
  OV.modify_input(name, item(crystal(tier, "harmonic"), 1))
  OV.add_prereq(technology, tier == 1 and "modules" or "bob-modules-" .. tier)
  OV.add_prereq(technology, gate(tier, true))
end

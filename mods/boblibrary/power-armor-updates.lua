-- Warfare owns this path when installed. Otherwise Personal Equipment runs
-- the same upgrades, without the tank plate option. Keep each owner's stage.
local cost = require("__boblibrary__/equipment-cost")
local api, tech, raw = bobmods.lib.recipe, bobmods.lib.tech, data.raw
local function research(tier) return "bob-power-armor-" .. tier end
local function armor(tier) return "bob-power-armor-mk" .. tier end
local function material(tier, old, new, gate)
  return cost.replace(armor(tier), old, new, gate, research(tier))
end
local mk2, basic = "power-armor-mk2", "power-armor"
local function plates(warfare)
  material(3, "iron-plate", "bob-invar-alloy", "bob-invar-processing")
  material(3, "steel-plate", "bob-aluminium-plate", "bob-aluminium-processing")
  material(4, "advanced-circuit", "bob-advanced-processing-unit", "bob-advanced-processing-unit")
  material(5, "advanced-circuit", "bob-advanced-processing-unit")
  if raw.item["bob-titanium-plate"] then
    if mods.bobrevamp then
      local cobalt = raw.item["bob-cobalt-steel-alloy"]
      if cost.fixed(mk2, "low-density-structure", cobalt and cobalt.name or "steel-plate", cobalt and 50 or 60,
          cobalt and "bob-cobalt-processing") then cost.remove_gate(mk2, "low-density-structure") end
      cost.fixed(armor(4), "steel-plate", "low-density-structure", 5, "low-density-structure", research(4))
    else
      material(4, "steel-plate", "bob-titanium-plate", "bob-titanium-processing")
    end
  end
  material(4, "plastic-bar", "bob-silicon-nitride", "bob-ceramics")
  if raw.item["tungsten-carbide"] then
    if warfare and raw.item["bob-mech-armor-plate"] then
      cost.fixed(armor(5), "steel-plate", "bob-mech-armor-plate", 5, "bob-tankotron", research(5))
    else
      material(5, "steel-plate", "tungsten-carbide", "bob-tungsten-processing")
    end
  end
  material(5, "plastic-bar", "bob-nitinol-alloy", "bob-nitinol-processing")
end
local function artifacts(tier, first, second, amount)
  local name, base = armor(tier), "bob-alien-artifact"
  local a, b = base .. "-" .. first, base .. "-" .. second
  if raw.item[a] and raw.item[b] then
    cost.once(name, a, 25)
    cost.once(name, b, 25)
  elseif raw.item[base] then cost.once(name, base, amount)
  else cost.add(name, "processing-unit", amount) end
end
local function modules()
  for _, effect in ipairs({"efficiency", "speed"}) do
    local stem = effect .. "-module"
    if mods.bobmodules then
      for tier = 3, 5 do
        local old = stem .. (tier == 3 and "-2" or "-3")
        local new = (tier == 3 and "" or "bob-") .. stem .. "-" .. tier
        if raw.module[new] and raw.technology[new] and material(tier, old, new, new) and tier == 3 then
          cost.remove_gate(research(tier), old)
        end
      end
    elseif raw.module[stem] and raw.technology[stem] and cost.replace(mk2, stem .. "-2", stem) then
      if raw.technology[mk2] then tech.replace_prerequisite(mk2, stem .. "-2", stem) end
    end
  end
end

return function(warfare)
  plates(warfare)
  artifacts(3, "orange", "blue", 70)
  artifacts(4, "yellow", "purple", 90)
  artifacts(5, "red", "green", 120)
  cost.replace("modular-armor", "advanced-circuit", "electronic-circuit")
  cost.replace(basic, "processing-unit", "advanced-circuit")
  cost.once(basic, "modular-armor", 1)
  cost.replace(mk2, "processing-unit", "advanced-circuit")
  cost.once(mk2, basic, 1)
  if cost.alien_family() then
    cost.science(research(3), "blue", "orange")
    cost.science(research(4), "purple", "yellow")
    cost.science(research(5), "green", "red", "space")
  end
  cost.gate(research(3), "bob-alien-research")
  modules()
  cost.remove_gate("modular-armor", "advanced-circuit")
  cost.gate("modular-armor", "logistic-science-pack")
  if raw.technology[basic] and bobmods.lib.item.exists("item", "military-science-pack") then
    tech.remove_science_pack(basic, "chemical-science-pack")
    tech.add_new_science_pack(basic, "military-science-pack", 1)
    cost.remove_gate(basic, "processing-unit")
    cost.gate(basic, "military-science-pack")
    cost.gate(basic, "advanced-circuit")
  end
  if not mods.bobplates and not mods.boblogistics then
    if raw.recipe[basic] then api.remove_ingredient(basic, "electric-engine-unit", "item") end
    cost.remove_gate(basic, "electric-engine")
    cost.gate(mk2, "electric-engine")
  end
  if raw.technology[mk2] then tech.remove_science_pack(mk2, "utility-science-pack") end
  cost.remove_gate(mk2, "military-4")
  cost.gate(mk2, "military-3")
  if not (mods.bobplates and mods.bobrevamp) then cost.gate(mk2, "low-density-structure") end
  for name, new in pairs({["battery-mk2-equipment"] = "chemical-science-pack", ["discharge-defense-equipment"] = "processing-unit"}) do
    if raw.technology[name] and raw.technology[new] then tech.replace_prerequisite(name, basic, new) end
  end
  if raw.armor["mech-armor"] then raw.armor["mech-armor"].order = "i[mech-armor]" end
end

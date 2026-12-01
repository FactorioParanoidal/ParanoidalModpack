local angelsmods = require("__angelsrefining__/prototypes/migration-functions")

-- fix nuclear technologies
for _, force in pairs(game.forces) do
  for newTech, oldTechs in pairs({
    ["kovarex-enrichment-process"] = { "bob-plutonium-fuel-cell" },
    ["angels-thorium-power"] = { "bob-nuclear-power-2" },
    ["angels-fusion-power-1"] = { "bob-nuclear-power-3" },
  }) do
    if force.technologies[newTech] then
      for _, oldTech in pairs(oldTechs) do
        if force.technologies[oldTech] then
          force.technologies[newTech].researched = force.technologies[oldTech].researched
        end
      end
    end
  end
end

local centrifuges = { "centrifuge" }
if script.active_mods["bobassembly"] then
  for _, name in ipairs({ "bob-centrifuge-2", "bob-centrifuge-3" }) do
    if prototypes.entity[name] then centrifuges[#centrifuges + 1] = name end
  end
end

local centrifuge_recipes = {
  ["kovarex-enrichment-process"] = false, -- intentional clear, not a failed substitution
  ["bob-thorium-processing"] = "angels-thorium-processing",
  ["bob-thorium-fuel-reprocessing"] = "angels-thorium-fuel-cell-reprocessing",
  ["bob-deuterium-fuel-reprocessing"] = "angels-deuterium-fuel-cell-reprocessing",
}
if not (script.active_mods["bobrevamp"] and settings.startup["bobmods-revamp-rtg"]
    and settings.startup["bobmods-revamp-rtg"].value) then
  centrifuge_recipes["bobingabout-process"] = false
end

local function supports(centrifuge, recipe)
  local categories = centrifuge.prototype.crafting_categories or {}
  for _, category in ipairs(recipe.categories) do
    if categories[category] then return true end
  end
  return false
end

-- fix nuclear recipes
for _, surface in pairs(game.surfaces) do
  for _, centrifuge in pairs(surface.find_entities_filtered({ name = centrifuges, type = "assembling-machine" })) do
    local current = centrifuge.get_recipe()
    if current then
      local name = centrifuge_recipes[current.name]
      if name == false then
        angelsmods.migration.replace_recipes({ centrifuge }, { { current.name, nil } })
      elseif name then
        local target = centrifuge.force.recipes[name]
        if target and target.enabled and supports(centrifuge, target) then
          angelsmods.migration.replace_recipes({ centrifuge }, { { current.name, name } })
        else
          -- Leave a still-loaded assignment and its buffers alone. Moving it to a new tier is not a recipe rename.
          log("Angel's Petrochem: keeping " .. current.name .. " on " .. centrifuge.name .. "; cannot assign " .. name)
        end
      end
    end
  end
  -- replace assembler recipes
  angelsmods.migration.replace_recipes(
    surface.find_entities_filtered({
      name = {
        "assembling-machine-1",
        "assembling-machine-2",
        "assembling-machine-3",
        script.active_mods["bobassembly"] and "bob-assembling-machine-4",
        script.active_mods["bobassembly"] and "bob-assembling-machine-5",
        script.active_mods["bobassembly"] and "bob-assembling-machine-6",
      },
      type = "assembling-machine",
    }),
    {
      { "bob-thorium-plutonium-fuel-cell", nil }, -- replace with angels version, but it is in different machine, so remove recipe
      { "bob-thorium-fuel-cell", nil }, -- replace with angels version, but it is in different machine, so remove recipe
      { "bob-deuterium-fuel-cell", nil }, -- replace with angels version, but it is in different machine, so remove recipe
      { "bob-plutonium-fuel-cell", nil }, -- replace with angels version, but it is in different machine, so remove recipe
    }
  )
end

-- fix nuclear items
for _, surface in pairs(game.surfaces) do
  for chunk in surface.get_chunks() do
    angelsmods.migration.replace_item(surface.find_entities(chunk.area), {
      ["bob-empty-nuclear-fuel-cell"] = "",
      ["bob-plutonium-fuel-cell"] = "angels-mixed-oxide-cell",
      ["bob-thorium-fuel-cell"] = "angels-thorium-fuel-cell",
      ["bob-thorium-plutonium-fuel-cell"] = "angels-thorium-fuel-cell",
      ["bob-deuterium-fuel-cell"] = "angels-deuterium-fuel-cell",
      ["bob-deuterium-fuel-cell-2"] = "angels-deuterium-fuel-cell",
      ["bob-depleted-thorium-fuel-cell"] = "angels-depleted-thorium-fuel-cell",
      ["bob-depleted-deuterium-fuel-cell"] = "angels-depleted-deuterium-fuel-cell",
      ["bob-fusion-catalyst"] = "angels-muon-fusion-catalyst",
    })
  end
end

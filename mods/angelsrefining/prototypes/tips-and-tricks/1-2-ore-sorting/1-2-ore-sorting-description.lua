local description = { "", { "tips-and-tricks-description.angels-ore-sorting" } }

local function sorting_description(key)
  local ore = angelsmods.functions.get_ore_name
  return { key, ore("angels-tin-ore"), ore("angels-quartz"), ore("angels-lead-ore"), ore("angels-nickel-ore") }
end

if mods["angelssmelting"] then
  table.insert(description, sorting_description("tips-and-tricks-description.angels-ore-sorting-overhaul"))
elseif mods["bobplates"] then
  table.insert(description, sorting_description("tips-and-tricks-description.angels-ore-sorting-bobs"))
else
  table.insert(description, { "tips-and-tricks-description.angels-ore-sorting-vanilla" })
end

return description

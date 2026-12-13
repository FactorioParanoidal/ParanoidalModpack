local module_categories = {}
for _, category in pairs(data.raw["module-category"]) do
  if category.name ~= "angels-bio-yield" then
    table.insert(module_categories, category.name)
  end
end

for _, entity_category in pairs({
  "assembling-machine",
  "furnace",
  "mining-drill",
  "lab",
  "rocket-silo",
}) do
  for _, entity in pairs(data.raw[entity_category]) do
    if not angelsmods.refining.productivity_exception[entity.name] and not entity.allowed_module_categories then
      -- Dense list of names only. Keep an independent list for later overrides.
      local allowed = {}
      for i = 1, #module_categories do allowed[i] = module_categories[i] end
      entity.allowed_module_categories = allowed
    end
  end
end

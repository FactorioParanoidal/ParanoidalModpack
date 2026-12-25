local pack = "bob-advanced-logistic-science-pack"
if not bobmods.tech.advanced_logistic_science or not data.raw.tool[pack] then return end

local function add_transport(lab)
  if not lab then return end
  -- A lab cloned by another mod can still point at the same input list.
  local inputs = table.deepcopy(lab.inputs or {})
  bobmods.lib.safe_insert(inputs, pack, 5)
  lab.inputs = inputs
end

add_transport(data.raw.lab.lab)
if mods["space-age"] then add_transport(data.raw.lab.biolab) end

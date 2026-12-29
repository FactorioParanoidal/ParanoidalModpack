local labs = data.raw.lab
-- The starter lab is intentionally limited to the automation pack. AAI Industry
-- and Paranoidal normally force this optional phase off.
if settings.startup["bobmods-burnerphase"].value and labs["bob-burner-lab"] then
  labs["bob-burner-lab"].inputs = {"automation-science-pack"}
end

-- Keep Lab 2's native order, followed by extra inputs from the ordinary lab.
-- The alien lab has a separate set and is not part of this inheritance chain.
local upgraded = labs["bob-lab-2"]
if upgraded and labs.lab and labs.lab.inputs then
  local inputs = table.deepcopy(upgraded.inputs or {})
  -- Index the copy, not the source: preserve every pre-existing entry and
  -- the first occurrence of each new ItemID, even for shared input lists.
  local present = {}
  for _, name in pairs(inputs) do
    if type(name) == "string" then present[name] = true end
  end
  for _, name in ipairs(labs.lab.inputs) do
    if type(name) ~= "string" then
      bobmods.lib.safe_insert(inputs, name)
    elseif not present[name] then
      inputs[#inputs + 1] = name
      present[name] = true
    end
  end
  upgraded.inputs = inputs
end

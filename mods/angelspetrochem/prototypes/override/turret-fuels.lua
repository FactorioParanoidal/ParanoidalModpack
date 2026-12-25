-- Only edit the base turret. Other mods may already have copied its attack
-- parameters by reference, and may register the same liquid before this pass.
return function(additions, retire)
  local turret = data.raw["fluid-turret"] and data.raw["fluid-turret"]["flamethrower-turret"]
  local original = turret and turret.attack_parameters
  if not (original and original.type == "stream" and original.fluids) then return end
  local parameters, fuels, wanted = {}, {}, {}
  for key, value in pairs(original) do parameters[key] = value end
  for _, entry in ipairs(additions) do
    if data.raw.fluid[entry.type] then wanted[entry.type] = entry end
  end
  for _, entry in ipairs(original.fluids) do
    local replacement = retire and retire[entry.type]
    if not wanted[entry.type] and not (replacement and wanted[replacement]) then
      fuels[#fuels + 1] = table.deepcopy(entry)
    end
  end
  for _, entry in ipairs(additions) do
    if wanted[entry.type] == entry then fuels[#fuels + 1] = table.deepcopy(entry) end
  end
  parameters.fluids = fuels
  turret.attack_parameters = parameters
end

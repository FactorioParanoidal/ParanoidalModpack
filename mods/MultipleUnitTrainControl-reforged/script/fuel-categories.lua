-- The swap gate and the fuel pool must agree on category identity. Compare
-- names, not array positions or iteration order. Never retain LuaBurners here.
local signatures = {}
return function(prototype)
  local name = prototype.name
  local key = signatures[name]
  if key ~= nil then return key end
  local burner = prototype.burner_prototype
  if not burner then return nil end
  local labels, known = {}, {}
  for id, value in pairs(burner.fuel_categories or {}) do
    local label = type(id) == "string" and id or value
    if type(label) == "string" and value and not known[label] then
      known[label] = true
      labels[#labels + 1] = #label .. ":" .. label
    end
  end
  table.sort(labels)
  key = table.concat(labels)
  signatures[name] = key
  return key
end

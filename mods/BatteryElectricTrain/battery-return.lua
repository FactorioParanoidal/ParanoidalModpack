-- Shared by BET (its own locomotive) and the pack (other battery locomotives).
-- A mining buffer has already collected the results and grows during the event.
-- Never grant a new charged pack for the unspent fraction of the current one.
local CATEGORY = "bet-fuel-battery"
-- The active item, not the set of categories allowed by a locomotive,
-- determines the discharged result. Retain only prototype-derived names.
local returns = {}
local function discharged(fuel)
  local cached = returns[fuel.name]
  if cached ~= nil then return cached end
  local result = false
  for key, category in pairs(fuel.fuel_categories or {}) do
    if category == CATEGORY or (key == CATEGORY and category) then
      local burnt = fuel.burnt_result
      result = burnt and burnt.name ~= fuel.name and burnt.name or ""
      break
    end
  end
  returns[fuel.name] = result
  return result
end

return function(event)
  local entity = event.entity
  if not (entity and entity.valid and entity.type == "locomotive") then return end
  local burner = entity.burner
  local active = burner and burner.currently_burning
  if not active then return end
  local fuel = active.name
  local result = discharged(fuel)
  if not result then return end
  if result == "" then return "unknown-fuel", fuel.name end
  local buffer = event.buffer
  if not (buffer and buffer.valid) then return "full", fuel.name end
  local recovered = {name = result, count = 1, quality = active.quality.name}
  if buffer.insert(recovered) ~= 1 then return "full", fuel.name end
  -- Writing nil discards the remaining energy without creating another burnt result.
  burner.currently_burning = nil
end

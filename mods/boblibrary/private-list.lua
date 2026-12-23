-- List owners can be distinct even when mods assign the same Lua array to
-- several prototypes. Only copy the container here. Callers replacing a row
-- own the replacement; callers modifying a row must copy that row as well.
return function(source)
  local result = {}
  if source then
    for key, value in pairs(source) do result[key] = value end
  end
  return result
end

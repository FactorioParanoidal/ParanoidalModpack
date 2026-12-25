-- Only prototypes actually registered by this mod. Look up their current
-- tables at use time: a later data stage may have replaced a whole prototype.
-- No ownership inference from a prefix; other mods may also use replicator-*.
local catalog = {}
local entries = {}

function catalog.extend(list)
  if #list == 0 then return end
  data:extend(list)
  for _, p in ipairs(list) do
    entries[#entries + 1] = {p.type, p.name}
  end
end

function catalog.each(fn)
  local n = #entries
  for i = 1, n do
    local id = entries[i]
    local group = data.raw[id[1]]
    local proto = group and group[id[2]]
    if proto then fn(proto, id[1]) end
  end
end

return catalog

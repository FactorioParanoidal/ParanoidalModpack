-- Combinator I/O shared by transformers and power meters. Only the script's
-- own manual section may be written: a pasted group can be shared elsewhere.
local C = {}
local prototype_sets = {
  item = "item", fluid = "fluid", virtual = "virtual_signal", entity = "entity", recipe = "recipe",
  ["space-location"] = "space_location", ["asteroid-chunk"] = "asteroid_chunk", quality = "quality",
}
local operators = { [">"] = true, ["<"] = true, ["="] = true, ["≥"] = true, ["≤"] = true, ["≠"] = true }

function C.signal(sig)
  if type(sig) ~= "table" or type(sig.name) ~= "string" then return nil end
  local set = prototype_sets[sig.type or "item"]
  if not set or not prototypes[set][sig.name] then return nil end
  local q = sig.quality
  if q ~= nil and (type(q) ~= "string" or not prototypes.quality[q]) then return nil end
  return {type = sig.type, name = sig.name, quality = q}
end

local function int32(n)
  return math.max(-2147483648, math.min(2147483647, math.floor(n + 0.5)))
end

function C.condition(c)
  if type(c) ~= "table" then return nil end
  local n = tonumber(c.val)
  return {on = c.on == true, sig = C.signal(c.sig), cmp = operators[c.cmp] and c.cmp or ">",
    val = n and n == n and int32(n) or 0}
end

function C.reset(entity)
  local cb = entity.valid and entity.get_control_behavior()
  if not cb then return end
  for i = cb.sections_count, 1, -1 do cb.remove_section(i) end
  cb.enabled = true
end

-- Both callers supply already rounded values. Keep the saved cache as the same
-- dense numeric array as before; no transient values/filter tables on a cache hit.
function C.publish(record, names, sparse, a, b, c, d, e, f)
  local cache = record.sigc
  if a ~= nil then
    a, b, c, d, e = int32(a), int32(b), int32(c), int32(d), int32(e)
    if f ~= nil then f = int32(f) end
    if cache and cache[1] == a and cache[2] == b and cache[3] == c and cache[4] == d
      and cache[5] == e and cache[6] == f then return end
  elseif not cache then
    return
  end
  local cb = record.e.get_or_create_control_behavior()
  if not cb then return end
  local section = cb.sections_count > 0 and cb.get_section(1)
  if section and (not section.is_manual or section.group ~= "" or cb.sections_count > 1) then
    C.reset(record.e)
    section = nil
  end
  if not section then section = cb.add_section() end
  if not section then return end
  local values, filters = nil, {}
  if a ~= nil then
    values = {a, b, c, d, e, f}
    for i, name in ipairs(names) do
      if not sparse or values[i] ~= 0 then
        filters[#filters + 1] = {value = {type = "virtual", name = name, quality = "normal"}, min = values[i]}
      end
    end
  end
  section.filters = filters
  if not cb.enabled then cb.enabled = true end
  record.sigc = values
end

return C

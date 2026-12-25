-- One pass over the actual sorting recipes. Use the same region/tier order
-- in every language; a repeated product roll is not a second source.
local raw, sources = data.raw, {}
for _, suffix in ipairs({"beans", "corn", "leafs", "nuts", "pips", "fruit"}) do
  local name = "angels-solid-" .. suffix
  if raw.item[name] then sources[name] = {"", {"item-description.angels-crop-farm-processed"}} end
end
for _, region in ipairs({"temperate", "desert", "swamp"}) do
  for tier = 1, 5 do
    local suffix = region .. "-" .. tier
    local sorting, name = raw.recipe["angels-sorting-" .. suffix], "angels-" .. suffix
    local crop = raw.item[name]
    if crop and sorting and not sorting.hidden then
      local seen = {}
      local function add(product)
        local text = sources[product]
        if not text or seen[product] then return end
        seen[product] = true
        local label = crop.localised_name and table.deepcopy(crop.localised_name) or {"item-name." .. name}
        text[#text + 1] = {"", "\n       [img=item/" .. name .. "] ", label}
      end
      if sorting.result then add(sorting.result) end
      for _, row in ipairs(sorting.results or {}) do
        if row.type ~= "fluid" and row.independent_probability ~= 0 and row.probability ~= 0 then add(row.name or row[1]) end
      end
    end
  end
end
for name, text in pairs(sources) do
  if #text > 2 then raw.item[name].localised_description = text end
end

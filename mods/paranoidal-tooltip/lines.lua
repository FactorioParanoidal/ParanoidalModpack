-- Each card can draw from several prototypes. Suppress only the channel for
-- which a matching source is provided, never an unrelated mod's field.
local function append(proto, value, role, tooltip, pedia)
  if not tooltip and not pedia then return end
  local fields = {}
  for i, field in ipairs(proto.custom_tooltip_fields or {}) do fields[i] = field end
  fields[#fields + 1] = {
    name = role and {"entity-origin-tooltip." .. role} or "", value = value, order = 255,
    show_in_tooltip = tooltip, show_in_factoriopedia = pedia,
  }
  proto.custom_tooltip_fields = fields
end

local function describe(tech, value)
  local text = tech.localised_description
  if text == nil then text = {"technology-description." .. tech.name:gsub("%-%d+$", "")} end
  if text == "" or (type(text) == "table" and text[1] == "" and not text[2]) then
    tech.localised_description = value
  else
    tech.localised_description = {"?", {"", text, "\n", value}, value}
  end
end

local function page(proto)
  local hidden = proto.hidden_in_factoriopedia
  if hidden == nil then hidden = proto.hidden end
  return not hidden and not proto.factoriopedia_alternative
end

local function placement(item, index)
  if item.place_result then return index.entity[item.place_result] end
  if item.plant_result then return index.entity[item.plant_result] end
  if item.place_as_tile then return index.tile[item.place_as_tile.result] end
  if item.place_as_equipment_result then return index.equipment[item.place_as_equipment_result] end
end

local function main_product(recipe, index)
  -- An empty string explicitly requests a separate card, even for one product.
  local main, results = recipe.main_product, recipe.results
  if main == "" or not results then return end
  -- A sole result is the implicit main product even when the recipe has a
  -- different ID. Card identity is checked separately for Factoriopedia.
  if not main and #results ~= 1 then return end
  local found
  for _, result in ipairs(results) do
    if not main or result.name == main then
      local group = index[result.type or "item"]
      local product = group and group[result.name]
      if not product or (found and found ~= product) then return end
      found = product
    end
  end
  return found
end

return function(raw, targets, owners, labels)
  local index = {entity = {}, item = {}, equipment = {}, tile = {}, fluid = {}}
  local missing, examples = 0, {}
  for kind, group in pairs(targets) do
    for name, proto in pairs(raw[kind] or {}) do
      if not owners[kind][name] then
        missing = missing + 1
        if #examples < 5 then examples[#examples + 1] = kind .. "/" .. name end
      elseif index[group] and not proto.parameter then
        index[group][name] = proto
      end
    end
  end
  if missing > 0 then
    log("[paranoidal-tooltip] missing or inactive sources: " .. missing .. "; " .. table.concat(examples, ", "))
  end

  local function source(proto)
    return owners[proto.type][proto.name]
  end
  local placed, linked, merged, distinguish = {}, {}, {}, {}
  for name, item in pairs(index.item) do
    local target = placement(item, index)
    if target then
      placed[item], linked[target] = target, true
      if source(item) ~= source(target) then
        -- Even a base item can place a modded object. Qualify the inherited row.
        distinguish[target] = true
      elseif name == target.name and page(item) then
        merged[target] = true
      end
    end
  end

  for kind, group in pairs(targets) do
    for name, proto in pairs(raw[kind] or {}) do
      local owner = owners[kind][name]
      local value = labels[owner]
      if value and not proto.parameter then
        local pedia = page(proto)
        if group == "technology" then
          if not proto.hidden then describe(proto, value) end
        elseif group == "recipe" then
          -- Hidden recycler/refinement internals have neither a recipe nor a
          -- Factoriopedia card. A visible mixed-category recipe is not internal.
          if not proto.hidden or pedia then
            local product = main_product(proto, index)
            local same = product and source(product) == owner
            local combined = same and not product.hidden
            local separate_page = not (same and product.name == name and page(product))
            append(proto, value, product and not same and "recipe", not proto.hidden and not combined,
                   pedia and separate_page)
          end
        elseif group == "item" then
          local target = placed[proto]
          local same = target and source(target) == owner
          append(proto, value, target and not same and "item", not same, pedia)
        else
          -- A hidden but selectable machine twin still needs its hover row. A
          -- non-selectable worker is only relevant if an item actually places it.
          local tooltip = group ~= "entity" or proto.selectable_in_game ~= false or linked[proto] == true
          append(proto, value, distinguish[proto] and group, tooltip, pedia and not merged[proto])
        end
      end
    end
  end
end

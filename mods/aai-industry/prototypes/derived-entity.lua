-- Every derived machine, pole or defence here has its own one-item placement.
-- Keep the donor's visual structure and any additional mining by-products, not
-- its blueprint cost, layered icon or return item. Mining results take precedence
-- over the single-result shorthand in Factorio 2.1.
return function(source, name)
  local entity = table.deepcopy(source)
  local item = data.raw.item[name]
  entity.name = name
  entity.placeable_by = nil
  entity.localised_name, entity.localised_description = nil, nil
  entity.icon, entity.icon_size = item.icon, item.icon_size or 64
  entity.icons = item.icons and table.deepcopy(item.icons) or nil
  local mine = entity.minable
  if mine then
    if mine.results then
      mine.result = nil
      for _, row in ipairs(mine.results) do
        if (row.type or "item") == "item" and (row.name or row[1]) == source.name then
          row.name, row.type, row.amount = name, "item", row.amount or row[2]
          row[1], row[2] = nil, nil
        end
      end
    else
      mine.result = name
    end
  end
  return entity
end

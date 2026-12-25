local tnt = {} --init table

tnt.get_item_from_name = function(item_name, item_type, before, ending)
  before = before or "- "
  ending = ending or (before == "\n[font=default-bold]" and "[/font]:\n") or "\n"

  item_type = item_type or "item"
  return {
    "",
    before .. "[img=" .. item_type .. "/" .. item_name .. "] ",
    { item_type .. "-name." .. item_name },
    ending,
  }
end

tnt.get_items_from_name = function(item_name, item_type, mid_string, before, ending)
  -- One item and a one-element list must produce the same LocalisedString.
  if type(item_name) ~= "table" then item_name = { item_name } end
  before = before or "- "
  mid_string = mid_string or ""
  ending = ending or (before == "\n[font=default-bold]" and "[/font]:\n") or "\n"

  local arr = { "" }
  for i, name in ipairs(item_name) do
    arr[i + 1] = tnt.get_item_from_name(name, item_type, i == 1 and before or "", i == #item_name and ending or mid_string)
  end
  return arr
end

tnt.number_to_string = function(number, decimal_places)
  -- returns a string representation of a number, rounded to a certain amount of decimal places (default to 0)
  if decimal_places == nil then
    decimal_places = 0
  end
  local decimal_factor = 10 ^ decimal_places
  return string.format(
    (decimal_places > 0) and ("%." .. decimal_places .. "f") or "%d",
    math.floor(number * decimal_factor + 0.5) / decimal_factor
  )
end

return tnt

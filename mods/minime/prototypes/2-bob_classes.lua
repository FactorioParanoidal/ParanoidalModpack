if not mods.bobclasses then return end
local chars = data.raw.character
local properties = {
  "build_distance", "crafting_categories", "healing_per_tick", "inventory_size",
  "max_health", "mining_categories", "mining_speed", "reach_distance",
  "reach_resource_distance", "running_speed",
}
local skins, classes = {}, {}
for name, char in pairs(chars) do
  local upper = name:upper()
  if upper:find(minime.pattern, 1, true) then
    skins[#skins + 1] = char
  elseif minime.prefixed(upper, minime.bobclasses_pattern) then
    classes[#classes + 1] = char
  end
end

for _, skin in ipairs(skins) do
  skin.fast_replaceable_group = "character"
  for _, class in ipairs(classes) do
    local name = skin.name.."-"..class.name
    -- Keep an explicitly supplied variant rather than registering it twice.
    if not chars[name] then
      local variant = table.deepcopy(skin)
      variant.name = name
      local class_name = class.localised_name and table.deepcopy(class.localised_name)
        or {"entity-name."..class.name}
      variant.localised_name = variant.localised_name and
        {"minime-misc.bobclass-name", class_name, variant.localised_name} or class_name
      for _, property in ipairs(properties) do
        local value = class[property]
        if type(value) == "table" then value = table.deepcopy(value) end
        variant[property] = value
      end
      data:extend({variant})
      minime.created_msg(variant)
    end
  end
end

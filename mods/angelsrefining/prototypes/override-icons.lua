-- OV's recipe icon substitutions are simultaneous. Read from the original
-- array even if a replacement is itself a source in this phase.
local M = {}
local function filename(value)
  if type(value) == "string" then return value end
  if type(value) == "table" then return value.icon or value[1] end
end

function M.queue(aliases, old, new)
  local path = filename(old)
  if type(path) ~= "string" then return end
  if type(new) == "table" and new.icons and new.icons[1] then
    aliases[path] = {icons = table.deepcopy(new.icons)}
  else
    local replacement = filename(new)
    if type(replacement) ~= "string" then return end
    local size
    if type(new) == "table" then size = new.icon_size or new[2] end
    aliases[path] = {icon = replacement, icon_size = size}
  end
end

local function append(out, layer, replacement)
  if not replacement then
    out[#out + 1] = layer
  elseif not replacement.icons then
    local copy = table.deepcopy(layer)
    copy.icon = replacement.icon
    if replacement.icon_size then
      if copy.scale then copy.scale = copy.scale * (copy.icon_size or 64) / replacement.icon_size end
      copy.icon_size = replacement.icon_size
    end
    out[#out + 1] = copy
  elseif layer.tint then
    -- An explicitly tinted mask is not interchangeable with a whole
    -- multicolour molecule. Keep the original art in that slot.
    out[#out + 1] = layer
  else
    local factor = layer.scale and layer.scale * (layer.icon_size or 64) / 32 or 1
    local origin = layer.shift or {}
    for i, child in ipairs(replacement.icons) do
      local copy, offset = table.deepcopy(child), child.shift or {}
      copy.scale = (child.scale or 32 / (child.icon_size or 64)) * factor
      copy.shift = {
        (origin.x or origin[1] or 0) + (offset.x or offset[1] or 0) * factor,
        (origin.y or origin[2] or 0) + (offset.y or offset[2] or 0) * factor,
      }
      if layer.floating ~= nil then copy.floating = layer.floating end
      if i == 1 and layer.draw_background ~= nil then copy.draw_background = layer.draw_background end
      out[#out + 1] = copy
    end
  end
end

function M.apply(recipe, aliases)
  local original = recipe.icons
  if not (original and original[1]) then
    local replacement = aliases[recipe.icon]
    if not replacement then return end
    if replacement.icons then
      recipe.icon, recipe.icon_size = nil, nil
      recipe.icons = table.deepcopy(replacement.icons)
    else
      recipe.icon = replacement.icon
      recipe.icon_size = replacement.icon_size or recipe.icon_size
    end
    return
  end
  local layers
  for i, layer in ipairs(original) do
    local replacement = aliases[layer.icon]
    if replacement and not layers then
      layers = {}
      for j = 1, i - 1 do layers[j] = original[j] end
    end
    if layers then append(layers, layer, replacement) end
  end
  if layers then recipe.icons = layers end
end
return M

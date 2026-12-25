-- All callers pass their own deep copy. Keep the entire inherited IconData,
-- including floating and draw_background, in the original layer order.
return function(base, wide)
  local layers = {{
    icon = "__nco-InserterCranes__/graphics/" .. (wide and "icon_texture.png" or "icon_texture_gray.png"),
    icon_size = wide and 128 or 256,
  }}
  if base.icons then
    for _, layer in ipairs(base.icons) do
      layer.icon_size = layer.icon_size or base.icon_size
      layers[#layers + 1] = layer
    end
  elseif base.icon then
    layers[2] = {icon = base.icon, icon_size = base.icon_size}
  end
  base.icon, base.icon_size, base.icons = nil, nil, layers
end

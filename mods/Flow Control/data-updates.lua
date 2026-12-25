if settings.startup["flow-control-revert-to-normal-pipe"].value == false then
  -- Keep the fitting's current mining time and effects, including changes by other mods.
  for _, name in ipairs({"pipe-elbow", "pipe-junction", "pipe-straight"}) do
    local fitting = data.raw["storage-tank"][name]
    if fitting and fitting.minable then
      local minable = table.deepcopy(fitting.minable)
      if minable.result == "pipe" then minable.result = name end
      for _, product in pairs(minable.results or {}) do
        if (not product.type or product.type == "item") and product.name == "pipe" then product.name = name end
      end
      fitting.minable = minable
    end
  end
end
if settings.startup["flow-control-revert-to-normal-pipe"].value == false then
  -- The elbow inherits the ordinary pipe's mining table. Only change the fitting's drop.
  for _, name in ipairs({"pipe-elbow", "pipe-junction", "pipe-straight"}) do
    local fitting = data.raw["storage-tank"][name]
    local minable = table.deepcopy(fitting.minable)
    minable.result = name
    fitting.minable = minable
  end
end
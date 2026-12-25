-- КПД обычных котлов. Ступени KS задают свой КПД при создании позднее.
-- У копий одного донора могут быть общие таблицы источника энергии.
local private = require("__boblibrary__/private-list")
for tier, value in ipairs({0.5, 0.67, 0.8, 0.9, 0.98}) do
  local name = tier == 1 and "boiler" or "bob-boiler-" .. tier
  local boiler = data.raw.boiler[name]
  if boiler then
    if tier > 1 then boiler.localised_description = {"entity-description.boiler-" .. tier} end
    local source = private(boiler.energy_source)
    source.effectivity = value
    boiler.energy_source = source
  end
end

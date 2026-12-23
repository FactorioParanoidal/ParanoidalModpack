-- Only colours enabled by the caller need a powder chain. A third party
-- can also request one paste directly, including silver (no artifact).
local trigger = angelsmods.trigger
local function activate(metal)
  if not trigger.bio_pastes[metal] then return end
  trigger.ores[metal] = true
  trigger.smelting_products[metal].powder = true
  if metal == "cobalt" and mods.bobores then
    local ores = bobmods and bobmods.ores
    if ores and ores.cobalt then ores.cobalt.enabled = true end
  end
end
for _, family in ipairs(require("prototypes.artifact-families")) do activate(family.metal) end
activate("silver")
trigger.gas_acetone, trigger.gas_urea = true, true

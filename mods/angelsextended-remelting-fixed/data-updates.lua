if angelsmods and angelsmods.refining then
  -- Register at updates: the recipe builder resolves availability immediately.
  local mixers = require("prototypes.mixer-tiers")
  for tier in ipairs(mixers) do
    local block = tier <= 2 and "block-production-" or "block-mprocessing-"
    local choices = { { block .. tier, 1 } }
    if tier > 1 then choices[2] = { mixers[tier - 1].name } end
    angelsmods.functions.RB.set_fallback("item", "alloym-" .. tier, choices)
  end
end

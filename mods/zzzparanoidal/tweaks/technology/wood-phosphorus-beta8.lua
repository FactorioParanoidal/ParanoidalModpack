-- Beta 8: только согласованные переносы открытий, после OV и поздних правок.
-- Цены исследований, рецептуры и остальные открытия сохраняются.
local move_unlock = require("tweaks.technology.unlock-batch").move

move_unlock("angels-bio-resin-wood-reprocessing", "angels-bio-wood-processing-3", "angels-bio-wood-processing")
move_unlock("angels-wood-bricks", "angels-bio-wood-processing", "angels-bio-wood-processing-3")
move_unlock("angels-solid-tetrasodium-pyrophosphate", "phosphorus-processing-2", "phosphorus-processing-1")
move_unlock("clowns-diammonium-phosphate-fertilizer", "angels-bio-farm-2", "phosphorus-processing-1")

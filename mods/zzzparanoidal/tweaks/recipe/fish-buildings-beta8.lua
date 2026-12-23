-- Beta 8 normal: те же три роли аквариумов и цепь улучшений Extended Angels.
-- Только бетон в цене II/III; категории, оформление и характеристики не меняем.
local bill = require("tweaks.recipe.fixed-bill")
bill.replace_items("angels-bio-refugium-fish-2", {["angels-concrete-brick"] = "concrete"})
bill.replace_items("angels-bio-refugium-fish-3", {["angels-reinforced-concrete-brick"] = "refined-concrete"})

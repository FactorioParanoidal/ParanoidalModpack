-- ПР-028: у олова и свинца рецепты чисторудной плавки носят имена
-- пластин Bob. Цена и выход такие же, как у железа и меди.
local restore = require("tweaks.recipe.pure-smelting")
restore("bob-tin-plate", "bob-tin-ore", "bob-tin-plate", "angels-tin-casting", "i[angels-plate-tin]-b")
restore("bob-lead-plate", "bob-lead-ore", "bob-lead-plate", "angels-lead-casting", "k[angels-plate-lead]-b")

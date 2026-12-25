-- ПР-027: iron-plate/copper-plate заняты дроблёной цепью. Возвращаем
-- чисторудную плавку в отдельных рецептах, не меняя печи и иконки.
local restore = require("tweaks.recipe.pure-smelting")
restore("angels-iron-ore-smelting", "iron-ore", "iron-plate", "angels-iron-casting", "l[angels-plate-iron]-b")
restore("angels-copper-ore-smelting", "copper-ore", "copper-plate", "angels-copper-casting", "j[angels-plate-copper]-b")

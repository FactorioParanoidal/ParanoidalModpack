-- Container filters accept one item name, not a prototype type.
local tower = data.raw.container[require("shared").turret]
tower.inventory_size = table_size(data.raw["repair-tool"])

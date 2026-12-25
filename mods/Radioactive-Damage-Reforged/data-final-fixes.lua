-- Late placement, after the technology and menu rework of other mods.
local SUIT = "hazmat-suit"

-- Unlock with Plastics (Beta 8: aai-industry tech_lock_recipes), after the other recipe unlocks
-- so that non-recipe effects (research notes) stay last.
local unlock = require("plastics-unlock")
if not unlock(data.raw.technology.plastics, SUIT) then
	log("[Radioactive-Damage-Reforged] technology plastics is missing; " .. SUIT .. " stays locked")
end

-- Menu: right after Heavy armor, wherever the menu rework has put it (Beta 8 order "b[heavy-armor]").
local function follow(kind)
	local template, prototype = data.raw[kind]["heavy-armor"], data.raw[kind][SUIT]
	if template and prototype and template.subgroup then
		prototype.subgroup = template.subgroup
		prototype.order = (template.order or "") .. "-b[hazmat-suit]"
	end
end
follow("armor")
follow("recipe")

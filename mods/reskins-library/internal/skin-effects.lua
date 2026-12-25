-- Copyright (c) 2024 Kirazy. See LICENSE.md.
-- Track actual duplicates, not all corpses whose names end in '-remnants'.
-- Parent retirement is a pack operation. Standalone skins need no registry.
local copies = mods and mods["zzzparanoidal"] and {}
local effects = {}

function effects.extend(owner, prototype)
	data:extend({ prototype })
	if not copies then return end
	local group = copies[owner]
	if not group then group = {}; copies[owner] = group end
	group[prototype.name] = prototype
end

-- A second skin or a different mod may already have replaced a duplicate.
function effects.collect(owner, candidates)
	local group = copies and copies[owner]
	if not group then return end
	for name, prototype in pairs(group) do
		if data.raw[prototype.type][name] == prototype then candidates[name] = prototype end
	end
end

return effects

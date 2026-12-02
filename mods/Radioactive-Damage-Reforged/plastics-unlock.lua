-- Register before recycling is generated, then reconcile after the technology rework.
return function(tech, recipe)
	if not tech then return false end
	local effects = tech.effects or {}
	tech.effects = effects
	local unlock
	for i = #effects, 1, -1 do
		if effects[i].type == "unlock-recipe" and effects[i].recipe == recipe then unlock = table.remove(effects, i) end
	end
	local position = 1
	for i, effect in ipairs(effects) do
		if effect.type == "unlock-recipe" then position = i + 1 end
	end
	table.insert(effects, position, unlock or {type = "unlock-recipe", recipe = recipe})
	return true
end

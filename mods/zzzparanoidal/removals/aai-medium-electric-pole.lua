-- AAI phase 2 can transfer the pole recipe and make this an actual gate.
-- Hide only an unused stub. An arbitrary `nothing` effect is not necessarily
-- an evolution hint: it can describe a scripted reward.
local technology = data.raw.technology["medium-electric-pole"]
if not technology or technology.hidden then return end
for _, effect in ipairs(technology.effects or {}) do
	local text = effect.effect_description
	local key = type(text) == "table" and text[1]
	if effect.type ~= "nothing" or (key ~= "research-evolution-factor-effect" and key ~= "research-evolution-factor-effect-unknown") then
		return
	end
end
for _, consumer in pairs(data.raw.technology) do
	if not consumer.hidden and consumer.enabled ~= false then
		for _, name in ipairs(consumer.prerequisites or {}) do
			if name == technology.name then return end
		end
	end
end
bobmods.lib.tech.hide(technology.name)

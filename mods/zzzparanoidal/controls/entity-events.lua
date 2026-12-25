-- Static build, clone and mining subscriptions. All consumers keep their own
-- guards: the engine sees the union, not one filter per callback.
local M = {}
local slots, order = {}, {}
local E = defines.events

function M.on(id, handler, filters)
	local slot = slots[id]
	if not slot then
		slot = {handlers = {}, filters = {}}
		slots[id] = slot
		order[#order + 1] = id
	end
	slot.handlers[#slot.handlers + 1] = handler
	-- A broad subscriber (notably loader wire discovery) needs every entity.
	if not filters or not filters[1] then
		slot.filters = nil
	elseif slot.filters then
		for _, filter in ipairs(filters) do
			slot.filters[#slot.filters + 1] = filter
		end
	end
end

function M.built(handler, filters)
	for _, id in ipairs({E.on_built_entity, E.on_robot_built_entity, E.on_space_platform_built_entity,
		E.script_raised_built, E.script_raised_revive}) do
		M.on(id, handler, filters)
	end
end

function M.types(kinds, ghosts)
	local filters = {}
	for kind in pairs(kinds) do
		filters[#filters + 1] = {filter = "type", type = kind}
		if ghosts then filters[#filters + 1] = {filter = "ghost_type", type = kind} end
	end
	return filters
end

function M.install()
	for _, id in ipairs(order) do
		local slot = slots[id]
		local handlers = slot.handlers
		script.on_event(id, function(event)
			for i = 1, #handlers do handlers[i](event) end
		end, slot.filters)
	end
end

return M

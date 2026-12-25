-- BlueprintLogisticSections is not the SlotFilter[] of create_entity.
-- Translate private item requests only. Never write into a force-wide group
-- or flatten an unsupported section into a different, active request.
local requests = {}

local function convert(source)
	local result, last = {}, 0
	for _, row in ipairs(source.sections or {}) do
		if row.group and row.group ~= "" then return end
		if not row.index or row.index < 1 or result[row.index] then return end
		local filters, highest = {}, 0
		for _, slot in ipairs(row.filters or {}) do
			local index, quality = slot.index, slot.quality
			if not index or index < 1 or filters[index] or not slot.name or not prototypes.item[slot.name]
				or (slot.type and slot.type ~= "item") or (quality and not prototypes.quality[quality])
				or slot.import_from or (slot.request_from and slot.request_from ~= "planet")
				or (slot.minimum_delivery_count or 0) ~= 0 then return end
			-- A positive minimum requires an exact quality in SignalFilter.
			if slot.count ~= 0 and (not quality or (slot.comparator and slot.comparator ~= "=")) then return end
			filters[index] = {
				value = {type = "item", name = slot.name, quality = quality, comparator = slot.comparator},
				min = slot.count, max = slot.max_count,
			}
			highest = math.max(highest, index)
		end
		-- A section's filters are a positional array, unlike indexed blueprint rows.
		for i = 1, highest do if not filters[i] then filters[i] = {} end end
		result[row.index] = {active = row.active ~= false, multiplier = row.multiplier or 1, filters = filters}
		last = math.max(last, row.index)
	end
	for i = 1, last do if not result[i] then return end end
	return result
end

function requests.prepare(source, cache)
	if not source or not (source.request_from_buffers or source.trash_not_requested or next(source.sections or {})) then return end
	if cache[source] == nil then cache[source] = convert(source) or false end
	return cache[source]
end

function requests.apply(ghost, source, rows)
	if ghost.ghost_type ~= "logistic-container" then return end
	local mode = ghost.ghost_prototype.logistic_mode
	if mode ~= "requester" and mode ~= "buffer" then return end
	local point
	if source.request_from_buffers or source.trash_not_requested then
		if source.request_from_buffers and mode ~= "requester" then return end
		point = ghost.get_logistic_point(defines.logistic_member_index.logistic_container)
		if not (point and point.valid) then return end
	end
	local sections = ghost.get_logistic_sections()
	if not (sections and sections.valid) or sections.sections_count > 1 then return end
	local first = sections.get_section(1)
	if first and (not first.is_manual or first.group ~= "" or first.filters_count > 0) then return end
	-- Reserve every destination before publishing filters. Only remove sections
	-- we just added if the entity cannot accept the complete set.
	local original, targets = sections.sections_count, {}
	for i = 1, #rows do
		local section = (i == 1 and first) or sections.add_section()
		if not (section and section.valid and section.is_manual and section.group == "") then
			for j = sections.sections_count, original + 1, -1 do sections.remove_section(j) end
			return
		end
		targets[i] = section
	end
	for i, row in ipairs(rows) do
		local section = targets[i]
		section.active = row.active
		section.multiplier = row.multiplier
		section.filters = row.filters
	end
	if source.request_from_buffers then ghost.request_from_buffers = true end
	if source.trash_not_requested then point.trash_not_requested = true end
end

return requests

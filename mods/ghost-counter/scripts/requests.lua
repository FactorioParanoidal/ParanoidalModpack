-- Only a verified slot in a private, unit-weight section belongs to Ghost Counter.
local M = {}
local writes = {}

-- Keep an existing request object: the sorted view refers to that same row.
-- Only live selections need a separate contribution for later subtraction.
function M.add_count(requests, name, quality, count, contributions)
    local key = name .. "+" .. quality
    local request = requests[key]
    if request then
        request.count = request.count + count
    else
        requests[key] = {name=name, quality=quality, count=count, inventory=0, requested=0}
    end
    if contributions then
        contributions[#contributions + 1] = {name=name, quality=quality, count=count}
    end
end

local function point_of(data)
    local character = data.luaplayer.character
    if character and character.valid then return character.get_requester_point() end
end

-- A positive minimum is an exact request. Zero-minimum/range entries are not demand.
local function requested_quality(filter)
    if filter.name and (not filter.type or filter.type == 'item') and filter.count > 0
        and (filter.comparator or '=') == '=' then return filter.quality or 'normal' end
end

local function count(filters, name, quality)
    local effective = 0
    for _, filter in pairs(filters or {}) do
        if filter.name == name and requested_quality(filter) == quality and filter.count > effective then
            effective = filter.count
        end
    end
    return effective
end

local function belongs(point, section)
    if not (point and point.valid and section and section.valid and section.is_manual) then return false end
    for _, live in ipairs(point.sections) do if section == live then return true end end
    return false
end

local function private(point, section)
    return belongs(point, section) and section.group == '' and section.active and section.multiplier == 1
end

local function exact(slot, claim)
    local value = slot and slot.value
    return value and (not value.type or value.type == 'item') and value.name == claim.name and
        (value.quality or 'normal') == claim.quality and (value.comparator or '=') == '=' and
        slot.min == claim.new_min and not slot.max
end

local function legacy_section(data, point)
    for _, section in ipairs(point.sections) do
        if section.is_manual and section.group == get_logistic_section_name(data.index) then return section end
    end
end

local function owned(data, key, point, snapshot)
    local claim = data.logistic_requests[key]
    if not claim then return end
    if not point then return claim end -- suspended: no character to check
    local section = claim.section or legacy_section(data, point)
    if claim.section and section.valid and section.owner ~= point.owner then
        -- Controller swaps can park a live character. Never use the new
        -- body's inventory to fulfil or resize the old body's request.
        local owner = section.owner
        if owner and owner.valid and owner.type == 'character' then
            local holder = owner.player or owner.associated_player
            if not holder or holder == data.luaplayer then return claim end
        end
        data.logistic_requests[key] = nil -- transferred to someone else: never clear their slot
        return
    end
    local ok = claim.section and private(point, section) or (not claim.section and section and section.multiplier == 1)
    if ok and claim.new_min > 0 then
        local filters
        if snapshot and snapshot.section == section then
            filters = snapshot.rows
        else
            filters = section.filters
            if snapshot then snapshot.section, snapshot.rows = section, filters end
        end
        if exact(filters[claim.slot_index], claim) then return claim, section end
    end
    -- Disappeared, renamed, rescaled or user-edited rows are no longer ours.
    data.logistic_requests[key] = nil
end

local function writing(data, section, index, function_to_call, ...)
    writes[data.index] = {section=section, index=index}
    local ok, result = pcall(function_to_call, index, ...)
    writes[data.index] = nil
    if not ok then error(result) end
    return result
end

function M.slot_changed(data, event)
    local section, index = event.section, event.slot_index
    local write = writes[data.index]
    if write and write.section == section and write.index == index then return false end
    if event.player_index and section.valid then
        for key, claim in pairs(data.logistic_requests) do
            if claim.slot_index == index and (claim.section == section or
                (not claim.section and section.group == get_logistic_section_name(data.index))) then
                data.logistic_requests[key] = nil
            end
        end
    end
    return true
end

function M.read(data)
    local point = point_of(data)
    local effective = {}
    for _, filter in pairs(point and point.filters or {}) do
        local quality = requested_quality(filter)
        if quality then
            local key = filter.name .. '+' .. quality
            effective[key] = math.max(effective[key] or 0, filter.count)
        end
    end
    for key, request in pairs(data.job.requests) do request.requested = effective[key] or 0 end
end

function M.claimed(data, key)
    return owned(data, key, point_of(data)) ~= nil
end

local function section_for(data, point, force_new)
    local section = data.temporary_section
    if not force_new and private(point, section) then return section end
    section = point.add_section()
    if private(point, section) then
        data.temporary_section = section
        return section
    end
end

local function empty_slot(section)
    local filters = section.filters
    for i = 1, section.filters_count + 1 do
        if not (filters[i] and filters[i].value) then return i end
    end
end

local function install(data, point, key, name, quality, wanted)
    local existing = count(point.filters, name, quality)
    if point.enabled == false or wanted <= existing or wanted > 2147483647 then return end
    local section = section_for(data, point)
    if not section then return end
    local claim = {section=section, name=name, quality=quality, wanted=wanted}
    local function set(raw)
        claim.new_min = raw
        return writing(data, section, claim.slot_index, section.set_slot,
            {value={type='item', name=name, quality=quality, comparator='='}, min=raw})
    end
    claim.slot_index = empty_slot(section)
    local raw = wanted - existing
    local conflict = set(raw)
    -- set_slot can immediately raise on_entity_logistic_slot_changed.
    if not private(point, section) then return end
    if conflict then
        -- A manual row of the same signal can occupy this section. Never replace it.
        section = section_for(data, point, true)
        if not section then return end
        claim.section, claim.slot_index = section, empty_slot(section)
        if set(raw) or not private(point, section) then return end
    end
    if not exact(section.get_slot(claim.slot_index), claim) then return end -- e.g. before research
    if count(point.filters, name, quality) ~= wanted and raw ~= wanted then
        -- The engine may combine filters other than by addition. Accept only the observed
        -- effective minimum; the full target is the bounded alternative to a delta.
        set(wanted)
        if not private(point, section) then return end
    end
    if exact(section.get_slot(claim.slot_index), claim) and count(point.filters, name, quality) == wanted then
        data.logistic_requests[key] = claim
        return true
    end
    -- Clear only the provisional row we just wrote, never a conflicting/manual row.
    local slot = section.get_slot(claim.slot_index)
    if not exact(slot, claim) then claim.new_min = raw end
    if exact(slot, claim) then writing(data, section, claim.slot_index, section.clear_slot) end
end

function M.clear(data, key)
    local claim, section = owned(data, key, point_of(data))
    if not claim then return true end
    if not section then claim.cancel = true; return false end
    local index = claim.slot_index
    writing(data, section, index, section.clear_slot)
    if section.valid and exact(section.filters[index], claim) then return false end
    data.logistic_requests[key] = nil
    return true
end

function M.make(data, key)
    local point = point_of(data)
    local request = data.job.requests[key]
    if not point or not request or request.inventory >= request.count or owned(data, key, point) then return end
    return install(data, point, key, request.name, request.quality, request.count)
end

-- A poll often verifies many unchanged rows. Index the effective maximum once per
-- read-only stretch, not once per claim. Keep name and quality as separate keys.
local function demand(point, claim, snapshot)
    if not (snapshot and claim.name and claim.quality) then
        return count(point.filters, claim.name, claim.quality)
    end
    local totals = snapshot.totals
    if not totals then
        totals = {}
        for _, filter in pairs(point.filters or {}) do
            local quality = requested_quality(filter)
            if quality then
                local by_quality = totals[filter.name] or {}
                totals[filter.name] = by_quality
                by_quality[quality] = math.max(by_quality[quality] or 0, filter.count)
            end
        end
        snapshot.totals = totals
    end
    local by_quality = totals[claim.name]
    return by_quality and by_quality[claim.quality] or 0
end

function M.update(data)
    if not next(data.logistic_requests) then return end
    local point = point_of(data)
    if not point then return end
    local inventory = data.luaplayer.character.get_main_inventory()
    local keys = {}
    for key in pairs(data.logistic_requests) do keys[#keys + 1] = key end
    local snapshot
    for _, key in ipairs(keys) do
        if not snapshot and #keys > 1 then snapshot = {} end
        if not snapshot or not snapshot.totals then
            if not point.valid or point.owner ~= data.luaplayer.character then return end
        end
        local claim, section = owned(data, key, point, snapshot)
        if claim and section then
            local request = data.job.requests[key]
            local wanted = request and request.count or claim.wanted or ((claim.existing or 0) + claim.new_min)
            -- The active selection has just sampled inventory plus cursor. Claims
            -- from an earlier selection remain independent until met or cancelled.
            local held = request and request.inventory
            if held == nil then
                held = inventory and inventory.get_item_count{name=claim.name, quality=claim.quality} or 0
                local cursor = data.luaplayer.cursor_stack
                if cursor and cursor.valid_for_read and cursor.name == claim.name and cursor.quality.name == claim.quality then
                    held = held + cursor.count
                end
            end
            if claim.cancel or wanted <= 0 or held >= wanted then
                snapshot = nil -- Even a failed write may have raised synchronous slot events.
                M.clear(data, key)
            elseif point.enabled ~= false and (claim.wanted ~= wanted or demand(point, claim, snapshot) ~= wanted) then
                -- Remove only our verified contribution, then read the live permanent demand.
                snapshot = nil
                if M.clear(data, key) and point.valid and point.owner == data.luaplayer.character then
                    install(data, point, key, claim.name, claim.quality, wanted)
                end
            end
        end
    end
end

return M

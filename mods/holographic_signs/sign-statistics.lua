-- Statistics kept by the engine do not break down launches by origin. Keep the
-- existing surface-name format so old counts need neither a reset nor a rescan.
local M = {}
local events = defines.events

local function add_counts(destination, source)
    for name, count in pairs(source) do destination[name] = (destination[name] or 0) + count end
end

function M.launched(force, surface, name)
    local surfaces = storage.SA_items_launched[force.name]
    local counts = surfaces and surfaces[surface.name]
    return counts and counts[name] or 0
end

script.on_event(events.on_cargo_pod_finished_ascending, function(event)
    local pod = event.cargo_pod
    if not (event.launched_by_rocket and pod and pod.valid) then return end
    local inventory = pod.get_inventory(defines.inventory.cargo_unit)
    if not (inventory and inventory.valid and not inventory.is_empty()) then return end
    local origin = pod.cargo_pod_origin
    local surface = origin and origin.valid and origin.surface or pod.surface
    local force = pod.force.name
    local totals = storage.SA_items_launched
    local surfaces = totals[force] or {}
    local counts = surfaces[surface.name] or {}
    for _, stack in pairs(inventory.get_contents()) do
        counts[stack.name] = (counts[stack.name] or 0) + stack.count
    end
    surfaces[surface.name], totals[force] = counts, surfaces
end)

script.on_event(events.on_surface_renamed, function(event)
    for _, surfaces in pairs(storage.SA_items_launched) do
        if surfaces[event.old_name] then
            -- The destination name may have belonged to a since-deleted map.
            surfaces[event.new_name] = surfaces[event.old_name]
            surfaces[event.old_name] = nil
        end
    end
end)

script.on_event(events.on_pre_surface_deleted, function(event)
    local surface = game.get_surface(event.surface_index)
    if not surface then return end
    for _, surfaces in pairs(storage.SA_items_launched) do surfaces[surface.name] = nil end
end)

script.on_event(events.on_forces_merged, function(event)
    storage.hs_accumulators = nil
    storage.force_research[event.source_name] = nil
    storage.force_research[event.destination.name] = nil
    local totals = storage.SA_items_launched
    local source, name = totals[event.source_name], event.destination.name
    if not source or name == event.source_name then return end
    local surfaces = totals[name] or {}
    for key, counts in pairs(source) do
        if surfaces[key] then add_counts(surfaces[key], counts) else surfaces[key] = counts end
    end
    totals[name], totals[event.source_name] = surfaces, nil
end)

function M.power(entity, force, category, memo)
    local surface = entity.surface
    local pole = surface.find_entities_filtered{type='electric-pole', force=force, position=entity.position, radius=3, limit=1}[1]
    if not pole then return end
    local network = pole.electric_network_id
    local key = memo and network and (surface.index .. ':' .. force.index .. ':' .. network .. ':' .. category)
    if key and memo[key] ~= nil then return memo[key] end
    local stats = pole.electric_network_statistics
    if not (stats and stats.valid) then return end
    local groups = category == 'input' and stats.input_quality_counts or stats.output_quality_counts
    local id = {}
    local query = {category=category, name=id, precision_index=defines.flow_precision_index.five_seconds}
    local power = 0
    for quality, names in pairs(groups) do
        id.quality = quality
        for name in pairs(names) do
            id.name = name
            power = power + stats.get_flow_count(query)
        end
    end
    power = power * 60 / 1000000 -- Electrical samples are joules per tick, not per minute.
    if key then memo[key] = power end
    return power
end

local function rate(value)
    if value == 0 then return '0' end
    if value < 0.01 then return '<0.01' end
    if value < 100 then return (string.format('%.2f', value):gsub('0+$', ''):gsub('%.$', '')) end
    return my_format_number(math.floor(value + 0.5), 1000000)
end

function M.ratio(stats, name, precision)
    local query = {name=name, category='input', precision_index=precision}
    local produced = stats.get_flow_count(query)
    query.category = 'output'
    local consumed = stats.get_flow_count(query)
    local status = produced >= consumed and '[img=virtual-signal/signal-green]' or '[img=virtual-signal/signal-red]'
    local ratio = consumed > 0 and string.format('%.1f', produced / consumed) or (produced > 0 and '[img=infinity]' or '—')
    return rate(produced) .. '/' .. rate(consumed) .. ' ' .. status .. ratio
end

-- Kills are entity statistics. A string query alone counts only normal quality.
function M.kills(force, surface, name, lost, memo)
    local key = memo and ('kills:' .. surface.index .. ':' .. force.index .. (lost and ':lost:' or ':killed:') .. name)
    if key and memo[key] ~= nil then return memo[key] end
    local stats = force.get_kill_count_statistics(surface)
    local read_count = lost and stats.get_output_count or stats.get_input_count
    local total, id = 0, {name=name}
    for quality in pairs(prototypes.quality) do
        id.quality = quality
        total = total + read_count(id)
    end
    if key then memo[key] = total end
    return total
end

return M

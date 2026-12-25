-- Factorio 2.1 freeplay no longer offers the old tracked-items interface.
-- Keep this bridge for scenarios that still expose it, without emulating a
-- second victory or counting launch orders as successful deliveries.
local payloads = {
    'advanced-probe', 'space-lab', 'space-telescope', 'space-shuttle', 'spy-shuttle',
    'mining-shuttle', 'orbital-solar-collector', 'observation-satellite', 'fabricator-shuttle',
}
local tracking = prototypes.technology['satellite-tracking']
if tracking and not tracking.hidden then
    script.on_event(defines.events.on_research_finished, function(event)
        if event.research.name ~= 'satellite-tracking' then return end
        local api = remote.interfaces.silo_script
        if not (api and api.add_tracked_item) then return end
        for _, name in ipairs(payloads) do
            local item = prototypes.item[name]
            if item and not item.hidden then remote.call('silo_script', 'add_tracked_item', name) end
        end
    end)
end

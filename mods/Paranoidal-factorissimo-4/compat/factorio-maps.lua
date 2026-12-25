local function capture_api()
    local api = remote.interfaces.factoriomaps
    if api and api.get_start_capture_event_id and api.surface_set_hidden and api.link_renderbox_area then
        return api
    end
end

local function cleanup_entities_for_factoriomaps()
    if not capture_api() then return end
    print("Starting factoriomaps-factorissimo integration script")

    for surface_index, factory_list in pairs(storage.surface_factories) do
        local surface = game.get_surface(surface_index)
        if not surface then goto continue end

        remote.call("factoriomaps", "surface_set_hidden", surface.name, true)

        for _, factory in pairs(factory_list) do
            if factory.built and factory.outside_surface and factory.outside_surface.valid
                    and factory.inside_surface and factory.inside_surface.valid then
                for _, id in pairs(factory.outside_overlay_displays or {}) do
                    local object = rendering.get_object_by_id(id)
                    if object then object.destroy() end
                end
                factory.outside_overlay_displays = {}
                factory.overlay_signature = nil

                remote.call("factoriomaps", "link_renderbox_area", {
                    from = {
                        {factory.outside_x - factory.layout.outside_size / 2, factory.outside_y - factory.layout.outside_size / 2},
                        {factory.outside_x + factory.layout.outside_size / 2, factory.outside_y + factory.layout.outside_size / 2},
                        surface = factory.outside_surface.name
                    },
                    to = {
                        {factory.inside_x - factory.layout.inside_size / 2 - 1, factory.inside_y - factory.layout.inside_size / 2 - 1},
                        {factory.inside_x + factory.layout.inside_size / 2 + 1, factory.inside_y + factory.layout.inside_size / 2 + 1},
                        surface = factory.inside_surface.name
                    }
                })
            end
        end
        ::continue::
    end
end

-- The capture event id belongs to the factoriomaps mod, so it is registered directly (after the
-- dispatcher was finalized) both on a new game/configuration change and on load.
local capture_event
local function register_factoriomaps_event()
    if capture_event and script.get_event_handler(capture_event) == cleanup_entities_for_factoriomaps then
        script.on_event(capture_event, nil)
    end
    capture_event = nil
    if not capture_api() then return end
    local ok, event_id = pcall(remote.call, "factoriomaps", "get_start_capture_event_id")
    if ok and not event_id then return end
    if ok then ok, event_id = pcall(script.get_event_id, event_id) end
    if not ok or type(event_id) ~= "number" or event_id <= 0 or event_id % 1 ~= 0 then
        log("Factorissimo: invalid map capture event: " .. tostring(event_id))
        return
    end
    -- Never replace a dispatcher or treat a native event as a map capture.
    for name, id in pairs(defines.events) do
        if id == event_id and not prototypes.custom_event[name] then return end
    end
    if script.get_event_handler(event_id) then return end
    script.on_event(event_id, cleanup_entities_for_factoriomaps)
    capture_event = event_id
end

factorissimo.on_event(factorissimo.events.on_init(), register_factoriomaps_event)
factorissimo.on_event(factorissimo.events.on_load(), register_factoriomaps_event)

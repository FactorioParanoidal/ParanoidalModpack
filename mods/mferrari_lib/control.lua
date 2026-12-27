require("logic")
local registry = require("runtime.camera-registry")

-- Close cameras before Factorio removes their target surface.
script.on_event({defines.events.on_pre_surface_deleted, defines.events.on_pre_surface_cleared}, function(event)
    registry.close_cameras_from_surface(event.surface_index)
end)
script.on_event(defines.events.on_pre_player_removed, function(event)
    local player = game.get_player(event.player_index)
    local jobs = storage.mf_frame_cameras
    for i = #jobs, 1, -1 do
        local job = jobs[i]
        if job.player == player or not (job.camframe and job.camframe.valid) then table.remove(jobs, i) end
    end
end)


local function init_mod_vars()
    storage.mf_frame_cameras = storage.mf_frame_cameras or {}
end
script.on_init(init_mod_vars)
script.on_configuration_changed(init_mod_vars)

remote.add_interface("mf_lib", {
    register_camera = registry.register_camera,
    unregister_camera = registry.unregister_camera,
    close_cameras_from_surface = registry.close_cameras_from_surface,
})

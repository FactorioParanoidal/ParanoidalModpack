require "cameras"


-- Paranoidal: no "nuke-explosion" (sight and sound only, no damage) when any reactor dies. Even a cold burner
-- reactor looked like a nuclear blast; a real meltdown comes from the reactor prototype (meltdown_action).




-- open cameras was crashing the game v. 2.0.17
script.on_event({defines.events.on_pre_surface_deleted, defines.events.on_pre_surface_cleared}, function(event)
    close_all_cameras_from_surface(event.surface_index)
end)
script.on_event(defines.events.on_pre_player_removed, function(event)
    local player = game.get_player(event.player_index)
    local jobs = storage.mf_frame_cameras
    for i = #jobs, 1, -1 do
        local job = jobs[i]
        if job.player == player or not (job.camframe and job.camframe.valid) then table.remove(jobs, i) end
    end
end)



function init_mod_vars(event)
storage.mf_frame_cameras = storage.mf_frame_cameras or {}
end
script.on_init(init_mod_vars)
script.on_configuration_changed(init_mod_vars)






--INTERFACE
local interface={}
function interface.register_camera(camera)
	register_camera(camera)
end
function interface.unregister_camera(frame)
    unregister_camera(frame)
end
function interface.close_cameras_from_surface(surface)
	close_all_cameras_from_surface(surface)
end
remote.add_interface( "mf_lib", interface)

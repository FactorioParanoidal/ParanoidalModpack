-- Shared by the camera owner and mf_lib's remote registry. Both load logic
-- for del_list, but only the owner creates frames and runs camera updates.
local registry = {}

-- remote.call copies the job table, not the LuaObjects. The cached surface in
-- the registry may therefore lag behind a teleported entity or render target.
local function live(job)
    if not (job and job.camframe and job.camframe.valid and job.player and job.player.valid
        and job.camframe.player_index == job.player.index) then return false end
    local camera = job.camera
    if not camera and job.tick then
        camera = job.camframe["mf_camera" .. job.tick]
        job.camera = camera
    end
    if not (camera and camera.valid and camera.type == "camera" and camera.parent == job.camframe) then return false end
    local surface
    if job.entity and job.entity.valid then surface = job.entity.surface
    elseif job.render and job.render.valid then surface = job.render.surface
    else surface = game.get_surface(camera.surface_index) end
    if not (surface and surface.valid) then return false end
    job.surface = surface
    if camera.surface_index ~= surface.index then camera.surface_index = surface.index end
    return true
end

-- The remote registry has no player-name index. Owner and registry can both
-- see the same frame go invalid, so disposal must tolerate either order.
local function discard(jobs, index)
    local job = table.remove(jobs, index)
    local frame, player = job.camframe, job.player
    if player and player.valid and storage.active_player_cameras then
        local names = storage.active_player_cameras[player.name]
        if names then del_list(names, "mf_framecam" .. job.tick) end
    end
    if frame and frame.valid then
        if script.mod_name ~= "mferrari_lib" then
            local api = remote.interfaces.mf_lib
            if api and api.unregister_camera then remote.call("mf_lib", "unregister_camera", frame) end
        end
        frame.destroy()
    end
end

function registry.register_camera(camera)
    if not live(camera) then return end
    local jobs = storage.mf_frame_cameras
    for i = #jobs, 1, -1 do
        local job = jobs[i]
        if job.camframe == camera.camframe then jobs[i] = camera; return end
        if not (job.camframe and job.camframe.valid) then table.remove(jobs, i) end
    end
    jobs[#jobs + 1] = camera
end

-- The owner is about to destroy this frame. Only release the registry copy.
function registry.unregister_camera(frame)
    local jobs = storage.mf_frame_cameras
    for i = #jobs, 1, -1 do
        local old = jobs[i].camframe
        if old == frame or not (old and old.valid) then table.remove(jobs, i) end
    end
end

function registry.close_cameras_from_surface(surface)
    if type(surface) == "number" or type(surface) == "string" then surface = game.get_surface(surface) end
    local jobs = storage.mf_frame_cameras
    for i = #jobs, 1, -1 do
        local job = jobs[i]
        if not live(job) or job.surface == surface then discard(jobs, i) end
    end
end

registry.live = live
registry.discard = discard
return registry

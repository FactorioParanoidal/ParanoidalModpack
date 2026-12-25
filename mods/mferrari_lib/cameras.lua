-- Require from control.lua. The owning mod calls cam_on_init at init/config,
-- cam_on_tick on its update interval, and cam_on_gui_click for its controls.
-- mf_lib also keeps a cross-mod list for closing windows before surface removal.
require("__mferrari_lib__/mf_lib")

Camera_Default_Zoon = 0.65 -- public spelling
Camera_Default_Size = 230
Camera_Default_Text = mf_Camera_Default_Text or ""
Camera_Default_Icon = mf_Camera_Default_Icon or ""
Camera_Default_Time = nil -- duration in ticks; CreateCameraForPlayer takes an absolute tick
Camera_Count_Limit = 5

function cam_on_init()
    storage.mf_frame_cameras = storage.mf_frame_cameras or {}
    storage.active_player_cameras = storage.active_player_cameras or {}
    storage.disabled_player_camera = storage.disabled_player_camera or {}
    storage.enable_drag_camera = storage.enable_drag_camera or {}
    storage.camera_size = storage.camera_size or {}
end

local function root_for(player)
    if storage.enable_drag_camera[player.name] then return player.gui.screen end
    local left = player.gui.left
    return left.mf_flow_cameras or left.add{type = "flow", name = "mf_flow_cameras", direction = "horizontal"}
end

function cam_player_list_validate_cams(player)
    if not (player and player.valid) then return end
    local by_name = storage.active_player_cameras
    local names = by_name[player.name]
    if not names then names = {}; by_name[player.name] = names end
    local left, screen = player.gui.left.mf_flow_cameras, player.gui.screen
    for i = #names, 1, -1 do
        local name = names[i]
        if not (left and left[name] or screen[name]) then table.remove(names, i) end
    end
    return names
end

local function render_position(render)
    if not render.valid then return end
    local target = render.target
    if not target then return end
    if target.position then return target.position end
    local entity = target.entity
    if entity and entity.valid then
        local pos, offset = entity.position, target.offset
        if not offset then return pos end
        return {x = pos.x + (offset.x or offset[1]), y = pos.y + (offset.y or offset[2])}
    end
    -- Cursor targets have no shared world position.
end

local function resolve(object, surface)
    local final, entity, render, position
    if type(object) == "table" then
        final, render = object.final_position, object.render
        object = object.object or object.Object or object
    end
    if render then
        position = render_position(render)
        if position then surface = render.surface else render = nil end
    elseif object and object.valid then
        entity, position, surface = object, object.position, object.surface
    elseif type(object) == "table" and (object.x or object[1]) and (object.y or object[2]) then
        position = object
    end
    if not position then position, final = final, nil end
    if not position then return end
    if surface == nil then surface = game.surfaces[1]
    elseif type(surface) == "number" or type(surface) == "string" then surface = game.get_surface(surface) end
    if not (surface and surface.valid) then return end
    return {surface = surface, entity = entity, render = render, final_position = final}, position
end

local function add_title(frame, id, text, size, draggable)
    local row = frame.add{type = "table", name = "title_table", column_count = 5, draw_horizontal_lines = false}
    row.style.horizontally_stretchable = true
    for i = 1, 5 do row.style.column_alignments[i] = i < 3 and "left" or "right" end
    local badge = row.add{type = "frame", name = "title_frame", caption = Camera_Default_Icon, style = "ic_title_frame"}
    badge.ignored_by_interaction = true
    local rich = type(text) == "table" and text.text ~= nil
    local title = row.add{type = "label", caption = rich and text.text or text}
    title.style.font = "default-bold"
    title.style.maximal_width = math.max(size - 120, 50)
    if rich and text.color then title.style.font_color = text.color end
    if draggable then
        frame.auto_center = true
        title.drag_target, row.drag_target = frame, frame
    end
    local function button(action, sprite)
        row.add{type = "sprite-button", name = "mf_bt_camera" .. action .. id,
            sprite = "utility/" .. sprite, style = "shortcut_bar_button_small"}
    end
    button("zoomin", "speed_up")
    button("zoomout", "editor_speed_down")
    button("close", "close_black")
end

function CreateCameraForPlayer(player, object, surface, text, size, close_tick, zoom)
    if not (player and player.valid) or storage.disabled_player_camera[player.name] then return end
    local names = cam_player_list_validate_cams(player)
    if #names >= (storage.camera_count_limit or Camera_Count_Limit) then return end
    local job, position = resolve(object, surface)
    if not job then return end
    size = size or storage.camera_size[player.name] or Camera_Default_Size
    zoom = zoom or Camera_Default_Zoon
    if size <= 0 or zoom <= 0 then return end
    local parent = root_for(player)
    -- Two camera batches can run in a single tick. Never recycle the ID of a
    -- frame destroyed outside the owner before the next maintenance tick.
    local id = math.max(game.tick, (storage.mf_last_camera_id or -1) + 1)
    while parent["mf_framecam" .. id] or in_list(names, "mf_framecam" .. id) do id = id + 1 end
    storage.mf_last_camera_id = id
    local frame = parent.add{type = "frame", name = "mf_framecam" .. id, direction = "vertical", tags = {num = id}}
    add_title(frame, id, text or Camera_Default_Text, size, parent == player.gui.screen)
    local cam = frame.add{type = "camera", name = "mf_camera" .. id, position = position,
        surface_index = job.surface.index, zoom = zoom}
    cam.style.width, cam.style.height = size, size
    if job.entity then cam.entity = job.entity end
    job.player, job.camframe, job.tick, job.camera = player, frame, id, cam
    job.autoclosetick = close_tick or (Camera_Default_Time and game.tick + Camera_Default_Time)
    local jobs = storage.mf_frame_cameras
    jobs[#jobs + 1], names[#names + 1] = job, frame.name
    if script.mod_name ~= "mferrari_lib" then
        local api = remote.interfaces.mf_lib
        if api and api.register_camera then remote.call("mf_lib", "register_camera", job) end
    end
end

local function show(players, object, surface, text, size, seconds, zoom)
    local deadline = seconds and game.tick + seconds * 60
    for _, player in pairs(players) do CreateCameraForPlayer(player, object, surface, text, size, deadline, zoom) end
end
function CreateCameraForConnectedPlayers(...) show(game.connected_players, ...) end
function CreateCameraForForce(force, ...) show(force.connected_players, ...) end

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

function CloseAllCameras()
    local jobs = storage.mf_frame_cameras
    for i = #jobs, 1, -1 do discard(jobs, i) end
    storage.active_player_cameras = {}
end

function CloseAllCamerasForPlayer(player)
    local jobs = storage.mf_frame_cameras
    for i = #jobs, 1, -1 do
        if jobs[i].player == player then discard(jobs, i) end
    end
    if player.valid then storage.active_player_cameras[player.name] = {} end
end

function CameraClose(player, gui)
    local frame, jobs = gui.parent.parent, storage.mf_frame_cameras
    for i = #jobs, 1, -1 do
        if jobs[i].camframe == frame then discard(jobs, i); return end
    end
    -- A matching button name by itself is not authority to destroy an unknown frame.
    cam_player_list_validate_cams(player)
end

function CameraZoomIn(player, gui, id)
    local cam = gui.parent.parent["mf_camera" .. id]
    if cam and cam.zoom < 1 then cam.zoom = math.min(1, cam.zoom + 0.1) end
end
function CameraZoomOut(player, gui, id)
    local cam = gui.parent.parent["mf_camera" .. id]
    if cam and cam.zoom > 0.1 then cam.zoom = math.max(0.1, cam.zoom - 0.05) end
end
function ClickCamera(player, gui, id)
    local cam = gui.parent["mf_camera" .. id]
    if not cam then return end
    local entity = cam.entity
    local pos = entity and entity.valid and entity.position or cam.position
    local surface = entity and entity.valid and entity.surface or game.surfaces[cam.surface_index]
    if pos and surface then player.print("[gps=" .. math.floor(pos.x) .. "," .. math.floor(pos.y) .. "," .. surface.name .. "]") end
end

local actions = {close = CameraClose, zoomin = CameraZoomIn, zoomout = CameraZoomOut}
function cam_on_gui_click(event)
    local gui = event and event.element
    if not (gui and gui.valid and event.player_index == gui.player_index)
        or gui.get_mod() ~= (mf_mod_name or script.mod_name) then return end
    local player = game.get_player(event.player_index)
    if not player then return end
    local action, id = gui.name:match("^mf_bt_camera(%a+)(%d+)$")
    if actions[action] then
        local row = gui.parent
        local frame = row and row.parent
        if row and row.name == "title_table" and frame and frame.name == "mf_framecam" .. id then
            actions[action](player, gui, id)
        end
        return
    end
    id = gui.name:match("^mf_camera(%d+)$")
    if id and gui.type == "camera" and gui.parent and gui.parent.name == "mf_framecam" .. id then
        ClickCamera(player, gui, id)
    end
end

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

local function update(job, now, chart)
    if not live(job) or (job.autoclosetick and now >= job.autoclosetick) then return false end
    local cam = job.camera
    local entity, pos = job.entity
    if entity and entity.valid then
        -- An entity-bound camera follows its native target without position writes.
        if chart then pos = entity.position end
    else
        job.entity = nil
        if job.render then
            pos = render_position(job.render)
            if not pos then job.render = nil end
        end
        if not pos and job.final_position then pos, job.final_position = job.final_position, nil end
        if pos then cam.position = pos end
    end
    if chart then
        pos = pos or cam.position
        if pos then job.player.force.chart(job.surface, GetAreaAroundPos(to_table(pos), 20)) end
    end
    return true
end

function cam_on_tick(event)
    local jobs = storage.mf_frame_cameras
    if #jobs == 0 then return end
    local now = event and event.tick or game.tick
    local chart = mf_camera_chart and now % 60 == 0
    for i = #jobs, 1, -1 do
        if not update(jobs[i], now, chart) then discard(jobs, i) end
    end
end

function validate_all_cameras()
    local jobs = storage.mf_frame_cameras
    for i = #jobs, 1, -1 do
        if not live(jobs[i]) then discard(jobs, i) end
    end
end
function register_camera(camera)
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
function unregister_camera(frame)
    local jobs = storage.mf_frame_cameras
    for i = #jobs, 1, -1 do
        local old = jobs[i].camframe
        if old == frame or not (old and old.valid) then table.remove(jobs, i) end
    end
end
function close_all_cameras_from_surface(surface)
    if type(surface) == "number" or type(surface) == "string" then surface = game.get_surface(surface) end
    local jobs = storage.mf_frame_cameras
    for i = #jobs, 1, -1 do
        local job = jobs[i]
        if not live(job) or job.surface == surface then
            discard(jobs, i)
        end
    end
end

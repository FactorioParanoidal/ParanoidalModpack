require "template"

RemoteSensor = {}
local function register_local(sensor_data)
    local sensor = ValueSensor.new("remote_sensor_" .. sensor_data.name)

    sensor["mod_name"] = sensor_data.mod_name
    sensor["line"] = sensor_data.text
    sensor["display_name"] = {"sensor.remote.settings_title_format", sensor_data.mod_name, sensor_data.caption}
    sensor.color = sensor_data.color or sensor.color

    function sensor:set_line(text)
        self.line = text
    end

    function sensor:get_line(player)
        return self.line
    end

    ValueSensor.register(sensor)
end

function RemoteSensor.new(sensor_data)
    register_local(sensor_data)
    if not storage.remote_sensors then
        storage.remote_sensors = {}
    end

    -- store sensor data for global serialization
    storage.remote_sensors[sensor_data.name] = sensor_data
    for _, player in pairs(game.players) do EvoUi.refresh_settings_sensors(player) end
end

function RemoteSensor.get_by_name(name)
    return ValueSensor.get_by_name("remote_sensor_" .. name)
end

-- Rebuild the Lua-side view of the saved registrations before any post-load remote call.
-- No game, GUI or storage writes on load (including when a client joins).
function RemoteSensor.restore()
    for _, sensor_data in pairs(storage.remote_sensors or {}) do
        if script.active_mods[sensor_data.mod_name] and not RemoteSensor.get_by_name(sensor_data.name) then
            register_local(sensor_data)
        end
    end
end

return RemoteSensor

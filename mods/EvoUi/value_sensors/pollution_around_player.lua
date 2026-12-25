require "template"

local sensor = ValueSensor.new("pollution_around_player")
local reported_error = false

local function status(player, samples)
    -- Two labels share a sample only during one synchronous display pass.
    -- A later popup in the same tick may see a new character or surface.
    local cache = samples and samples.toxic_status
    if cache and cache[player.index] ~= nil then return cache[player.index] end
    local api = ValueSensor.status_interface("toxic_pollution", samples)
    local result = false
    if api and api.get_player_status then
        local ok, value = pcall(remote.call, "toxic_pollution", "get_player_status", player.index)
        if ok and type(value) == "table" then
            result = value
        elseif not reported_error then
            log("EvoUi: toxic_pollution.get_player_status failed")
            reported_error = true
        end
    end
    if samples then
        if not cache then cache = {}; samples.toxic_status = cache end
        cache[player.index] = result
    end
    return result
end

function sensor:get_line(player, samples)
    local pollution = player.surface.get_pollution(player.position)
    local amount = tostring(math.floor(pollution + 0.5))
    self.color = { r = 255, g = 255, b = 255 }
    self.tooltip = { "sensor.pollution_around_player.environment" }
    local sample = status(player, samples)
    if sample and sample.description then
        self.tooltip = { "", { "sensor.pollution_around_player.personal" }, "\n", sample.description }
    elseif sample and sample.availability == "no_character" then
        self.tooltip = { "sensor.pollution_around_player.no_character" }
    end
    return { self.format_key, amount }
end

-- Only this sensor needs the detailed tooltip; leave other sensors' update paths untouched.
function sensor:update_ui(owner, samples)
    local player = game.players[owner.player_index]
    local label = owner[self.name]
    label.caption = self:get_line(player, samples)
    label.tooltip = self.tooltip
    label.style.font_color = self.color
end

ValueSensor.register(sensor)

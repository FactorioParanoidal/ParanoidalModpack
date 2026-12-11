-- Only share the provider's read-only data within one synchronous refresh.
-- A failed read is not a snapshot: the next row may retry and each keeps its own fallback.
local function snapshot(samples)
    if samples and samples.calendar ~= nil then return samples.calendar end
    local api = ValueSensor.status_interface("NightBrightness", samples)
    local state = false
    if api and api.get_state then
        local ok, value = pcall(remote.call, "NightBrightness", "get_state")
        if ok and type(value) == "table" then state = value end
    end
    if samples and state then samples.calendar = state end
    return state
end

return snapshot

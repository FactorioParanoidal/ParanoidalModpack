require "evoUI"

if not EvoUi then EvoUi = {} end

function EvoUi.log(message)
    if game then
        for i, p in pairs(game.players) do
            p.print(message)
        end
    else
        error(serpent.dump(message, {compact = false, nocode = true, indent = ' '}))
    end
end


function EvoUi.format_number(n) -- credit http://richard.warburton.it
    local left,num,right = string.match(n,'^([^%d]*%d)(%d*)(.-)$')
    return left..(num:reverse():gsub('(%d%d%d)','%1,'):reverse())..right
end

function string.starts_with(haystack, needle)
    return string.sub(haystack, 1, string.len(needle)) == needle
end


local octant_names = {
    [0] = {"direction.east"},
    [1] = {"direction.southeast"},
    [2] = {"direction.south"},
    [3] = {"direction.southwest"},
    [4] = {"direction.west"},
    [5] = {"direction.northwest"},
    [6] = {"direction.north"},
    [7] = {"direction.northeast"},
}

function EvoUi.get_octant_name(vector)
    local radians = math.atan2(vector.y, vector.x)
    local octant = math.floor( 8 * radians / (2*math.pi) + 8.5 ) % 8

    return octant_names[octant]
end


script.on_event(defines.events.on_player_created, function(event)
    local status, err = pcall(EvoUi.new_player, event)
    if err then EvoUi.log({"err_generic", "on_player_created", err}) end
end)

-- A persistent error is reported once, not every update (it used to be printed to every player each tick).
local last_error
local function report(context, err)
    local text = tostring(err)
    if last_error == text then return end
    last_error = text
    EvoUi.log({"err_generic", context, err})
end

local function update(event)
    -- Also retain the legacy modulo contract for fractional/out-of-range delays.
    local settings_table = storage.settings
    local delay = settings_table and settings_table.update_delay or 60
    if delay < 1 or (event.tick % delay) ~= 0 then return end
    if not storage.remote_registry_checked then
        -- Repair pre-fix settings rows on a writable update, never on a client join.
        local ok, err = pcall(EvoUi.validate_sensors)
        if not ok then report("on_tick:remote_reconcile", err) end
    end
    local status, err = pcall(EvoUi.update_gui, event)
    if not status then report("on_tick:update_gui", err) end
end

local registered_interval
function EvoUi.update_interval()
    if registered_interval then script.on_nth_tick(registered_interval, nil) end
    registered_interval = nil
    script.on_event(defines.events.on_tick, nil)
    local delay = storage.settings and storage.settings.update_delay or 60
    -- Exact positive integers only; do not round or rewrite saved/user-entered delays.
    if type(delay) == "number" and delay >= 1 and delay <= 9007199254740991 and delay == math.floor(delay) then
        registered_interval = delay
        script.on_nth_tick(delay, update)
    elseif type(delay) ~= "number" or not (delay < 1) then
        script.on_event(defines.events.on_tick, update)
    end
end

script.on_init(function()
    EvoUi.mod_init()
    EvoUi.update_interval()
end)
script.on_configuration_changed(function(event)
    EvoUi.mod_update(event)
    EvoUi.update_interval()
end)
script.on_load(function()
    RemoteSensor.restore()
    EvoUi.update_interval()
end)

local last_clicked = nil
local last_checked = nil

local function raise_on_click(event)
    local status, err = pcall(EvoUi.on_gui_click, event)

    if err then
        if event.element.valid then
            EvoUi.log({"err_specific", "on_gui_click", event.element.name, err})
        else
            EvoUi.log({"err_generic", "on_gui_click", err})
        end
    end
end

script.on_event(defines.events.on_gui_checked_state_changed, function(event)
    last_checked = event.element.name

    raise_on_click(event)
end)

script.on_event(defines.events.on_gui_click, function(event)
    -- prevent raising on_click twice for the same element
    if last_checked ~= nil and last_checked == event.element.name then
        return
    end
    last_clicked = event.element.name

    raise_on_click(event)
end)

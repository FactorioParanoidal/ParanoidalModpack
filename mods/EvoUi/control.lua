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
    if not status then EvoUi.log({"err_generic", "on_player_created", err}) end
end)

-- A persistent error is reported once, not every update (it used to be printed to every player each tick).
function EvoUi.report(context, err)
    -- This decision changes chat output. It must survive a save or a client
    -- join, and a LocalisedString must compare by content, not table identity.
    local errors = storage.evo_errors or {}
    local text = type(err) == "table" and serpent.line(err, {comment=false, nocode=true, sortkeys=true}) or tostring(err)
    if errors[context] == text then return end
    storage.evo_errors = errors
    errors[context] = text
    EvoUi.log({"err_generic", context, err})
end

function EvoUi.update_delay()
    local delay = storage.settings and storage.settings.update_delay
    if type(delay) == "number" and delay > -math.huge and delay < math.huge then return delay end
    return 60
end

local function update(event)
    -- Also retain the legacy modulo contract for fractional/out-of-range delays.
    local delay = EvoUi.update_delay()
    if delay < 1 or (event.tick % delay) ~= 0 then return end
    if not storage.remote_registry_checked then
        -- Repair pre-fix settings rows on a writable update, never on a client join.
        local ok, err = pcall(EvoUi.validate_sensors)
        if not ok then EvoUi.report("on_tick:remote_reconcile", err) end
    end
    local status, err = pcall(EvoUi.update_gui, event)
    if not status then EvoUi.report("on_tick:update_gui", err) end
end

local registered_interval
function EvoUi.update_interval()
    if registered_interval then script.on_nth_tick(registered_interval, nil) end
    registered_interval = nil
    script.on_event(defines.events.on_tick, nil)
    local delay = EvoUi.update_delay()
    -- Exact positive integers only; do not round or rewrite saved/user-entered delays.
    if delay >= 1 and delay <= 9007199254740991 and delay == math.floor(delay) then
        registered_interval = delay
        script.on_nth_tick(delay, update)
    elseif delay >= 1 then
        script.on_event(defines.events.on_tick, update)
    end
end

script.on_init(function()
    EvoUi.mod_init()
    EvoUi.update_interval()
end)
script.on_configuration_changed(function(event)
    storage.evo_errors = nil
    EvoUi.mod_update(event)
    EvoUi.update_interval()
end)
script.on_load(function()
    RemoteSensor.restore()
    EvoUi.update_interval()
end)

local function raise_on_click(event)
    local element = event.element
    if not (element and element.valid and string.starts_with(element.name, "EvoUi_")
        and element.get_mod() == script.mod_name) then return end
    -- Checkboxes have their own event. Never use a previous player's last
    -- click (or a module local lost on load) as a dispatch condition.
    if element.type == "checkbox" and event.name ~= defines.events.on_gui_checked_state_changed then return end
    local name = element.name
    local status, err = pcall(EvoUi.on_gui_click, event)
    if not status then EvoUi.report("on_gui_click:"..name, err) end
end
script.on_event({defines.events.on_gui_checked_state_changed, defines.events.on_gui_click}, raise_on_click)

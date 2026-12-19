local events = require('utils/events')

local function measure(event)
    if event.item ~= 'picker-tape-measure' then return end
    local player = game.get_player(event.player_index)
    local digits = player.mod_settings['picker-tape-measure-clamp'].value
    local a, b = event.area.left_top, event.area.right_bottom
    local x1, y1, x2, y2 = a.x, a.y, b.x, b.y
    if event.name == defines.events.on_player_alt_selected_area then
        x1, y1, x2, y2 = math.floor(x1), math.floor(y1), math.ceil(x2), math.ceil(y2)
    end
    local width, height = math.abs(x2 - x1), math.abs(y2 - y1)
    local scale, format = 10 ^ digits, '%.' .. digits .. 'f'
    local function number(value, size)
        if digits == 10 then return tostring(value) end
        if digits == 0 and size then return tostring(math.ceil(value)) end
        local text = string.format(format, math.floor(value * scale + 0.5) / scale)
        if digits == 0 then return text end
        return (text:gsub('0+$', ''):gsub('%.$', ''))
    end
    player.print{'picker-measure.coordinates', number(x1), number(y1), number(x2), number(y2),
        number((x1 + x2) / 2), number((y1 + y2) / 2)}
    player.print{'picker-measure.size', number(width * height, true), number(width, true), number(height, true)}
end

events.on({defines.events.on_player_selected_area, defines.events.on_player_alt_selected_area}, measure)

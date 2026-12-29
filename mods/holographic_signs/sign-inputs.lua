local statistics = require('sign-statistics')
local settings_io = require('sign-settings')
local M = {}
local active = script.active_mods
local format = util.format_number
local wire = defines.wire_connector_id
local precision = defines.flow_precision_index

M.groups = {
    'hs_hologram_image', 'hs_signal', 'hs_logistic', 'hs_production_m', 'hs_consumption_m',
    'hs_research', 'hs_rockets', 'hs_players', 'hs_enemy_evolution', 'hs_kill_count',
    'hs_timers', 'hs_pollution', 'hs_charge',
}
M.children = {
    hs_research = {'hs_research_progress', 'hs_research_time_remaining'},
    hs_timers = {'hs_total_time', 'hs_day_time', 'hs_time_from_last_death'},
    hs_rockets = {'hs_rockets_launched', 'hs_item_launched', 'hs_item_launched_here'},
    hs_production_m = {'hs_production', 'hs_production_f', 'hs_production_p', 'hs_production_ratio', 'hs_production_ratio_f'},
    hs_consumption_m = {'hs_consumption', 'hs_consumption_f', 'hs_consumption_p'},
    hs_players = {'hs_player_casualties', 'hs_connected_players'},
}
local warp = {
    hs_wdm_warping_in = 'get_ship_warp_time', hs_wdm_time_on_planet = 'get_ship_planet_time',
    hs_native_evolution = 'get_planet_natives_evolution', hs_planet_image = 'get_planet_image',
}
if active['Warp-Drive-Machine'] then
    M.groups[#M.groups+1] = 'hs_warpdrive'
    M.children.hs_warpdrive = {'hs_wdm_warping_in', 'hs_wdm_time_on_planet', 'hs_native_evolution', 'hs_planet_image'}
end
if active.WindSpeedChanging or active.nullius or active['windturbines-redux'] or active['Warp-Drive-Machine'] then
    M.groups[#M.groups+1] = 'hs_wind_speed'
end
local selectable = {}
for _, group in ipairs(M.groups) do
    if M.children[group] then
        for _, name in ipairs(M.children[group]) do selectable[name] = true end
    else selectable[group] = true end
end

local item = active.quality and 'item-with-quality' or 'item'
M.selector = {
    hs_signal='signal', hs_hologram_image='signal', hs_logistic=item,
    hs_production=item, hs_consumption=item, hs_production_ratio=item,
    hs_item_launched='item', hs_item_launched_here='item', hs_kill_count='entity',
    hs_production_f='fluid', hs_consumption_f='fluid', hs_production_ratio_f='fluid',
}
M.field = {signal='input_signal', item='input_item', ['item-with-quality']='input_item', fluid='input_fluid', entity='input_entity'}
M.item_type = item
M.periods = {
    {precision.five_seconds, 'hs_period_seconds', 5}, {precision.one_minute, 'hs_period_minutes', 1},
    {precision.ten_minutes, 'hs_period_minutes', 10}, {precision.one_hour, 'hs_period_hours', 1},
    {precision.fifty_hours, 'hs_period_hours', 50}, {precision.one_thousand_hours, 'hs_period_hours', 1000},
}
M.options = {}
for i, period in ipairs(M.periods) do M.options[i] = {'', '[img=utility/time_editor_icon] ', {period[2], period[3]}} end

function M.is_ratio(input)
    return input == 'hs_production_ratio' or input == 'hs_production_ratio_f'
end

function M.valid(name)
    if not selectable[name] then return false end
    if not warp[name] then return true end
    local api = remote.interfaces.WDM
    return api and api[warp[name]] ~= nil
end

local function has_selection(data)
    local kind = M.selector[data.input]
    return not kind or data.input == 'hs_signal' or data[M.field[kind]] ~= nil
end

function M.complete(data)
    if not data.input then return true end
    if not M.valid(data.input) then return false end
    return has_selection(data)
end

function M.copy(source)
    -- copy already checked the provider. Only the sanitised selector may still be missing.
    local data = settings_io.copy(source, M.valid)
    if data and data.input and not has_selection(data) then data.input = nil end
    return data
end

local function eta(force)
    local research = force.current_research
    if not research then
        storage.force_research[force.name] = nil
        return '[img=infinity]'
    end
    local sample = storage.force_research[force.name]
    local progress, tick = force.research_progress, game.tick
    if not sample or sample.force ~= force or sample.technology ~= research.name or sample.level ~= research.level
        or progress < sample.progress then
        storage.force_research[force.name] = {force=force, technology=research.name, level=research.level,
            progress=progress, tick=tick, duration_text='…'}
        return '…'
    end
    local elapsed = tick - sample.tick
    if elapsed > 60 then
        local delta = progress - sample.progress
        sample.duration_text = delta > 0 and format_t((1-progress) * elapsed / delta) or '[img=infinity]'
        sample.progress, sample.tick = progress, tick
    end
    return sample.duration_text
end

local function one_decimal(n) return string.format('%.1f', n) end

-- Value, display-only icon, projected image and its scale. Reading a signal
-- must not replace the configured fallback icon or leak into a blueprint.
function M.read(data, entity, force, memo, charge, sprite_path)
    local name = data.input
    if name == 'hs_signal' then
        if data.input_signal then return format(entity.get_signal(data.input_signal, wire.circuit_green, wire.circuit_red)) end
        local signals = entity.get_signals(wire.circuit_green, wire.circuit_red)
        local signal = signals and signals[1]
        if signal then return format(signal.count), signal.signal end
    elseif name == 'hs_hologram_image' then
        return nil, nil, sprite_path(data.input_signal), 2
    elseif name == 'hs_logistic' then
        local network = entity.surface.find_logistic_network_by_position(entity.position, force)
        if network and data.input_item then return format(network.get_item_count(data.input_item)) end
    elseif name == 'hs_item_launched' or name == 'hs_item_launched_here' then
        local selection = data.input_item
        local id = type(selection) == 'table' and selection.name or selection
        if not id then return end
        return format(name == 'hs_item_launched' and force.get_item_launched(id) or statistics.launched(force, entity.surface, id))
    elseif M.is_ratio(name) then
        local fluid = name == 'hs_production_ratio_f'
        local selection = fluid and data.input_fluid or data.input_item
        if not selection then return end
        local surface = entity.surface
        local stats = fluid and force.get_fluid_production_statistics(surface) or force.get_item_production_statistics(surface)
        return statistics.ratio(stats, selection, (M.periods[data.sub_option] or M.periods[2])[1])
    elseif name == 'hs_production' or name == 'hs_consumption' then
        if not data.input_item then return end
        local stats = force.get_item_production_statistics(entity.surface)
        return format(name == 'hs_production' and stats.get_input_count(data.input_item) or stats.get_output_count(data.input_item))
    elseif name == 'hs_production_f' or name == 'hs_consumption_f' then
        if not data.input_fluid then return end
        local stats = force.get_fluid_production_statistics(entity.surface)
        local count = name == 'hs_production_f' and stats.get_input_count(data.input_fluid) or stats.get_output_count(data.input_fluid)
        return my_format_number(math.floor(count), 1000000)
    elseif name == 'hs_production_p' or name == 'hs_consumption_p' then
        local power = statistics.power(entity, force, name == 'hs_production_p' and 'output' or 'input', memo)
        if power then return one_decimal(power) .. ' MW' end
    elseif name == 'hs_charge' then
        local current, capacity = charge(entity.surface, force, memo)
        return one_decimal(current / 1e6) .. ' / ' .. one_decimal(capacity / 1e6) .. ' MJ'
    elseif name == 'hs_research_progress' then return one_decimal(force.research_progress * 100)
    elseif name == 'hs_research_time_remaining' then return eta(force)
    elseif name == 'hs_rockets_launched' then return format(force.rockets_launched)
    elseif name == 'hs_connected_players' then return #force.connected_players
    elseif name == 'hs_player_casualties' then return format(statistics.kills(force, entity.surface, 'character', true, memo))
    elseif name == 'hs_enemy_evolution' then return format_force_evolution(game.forces.enemy, entity.surface)
    elseif name == 'hs_kill_count' and data.input_entity then return format(statistics.kills(force, entity.surface, data.input_entity, false, memo))
    elseif name == 'hs_wind_speed' then return one_decimal(entity.surface.wind_speed * 100)
    elseif name == 'hs_day_time' then return getDayTimeString(entity.surface)
    elseif name == 'hs_total_time' then return format_time_hour(game.tick)
    elseif name == 'hs_time_from_last_death' then return format_time_from_tick(storage.last_death_tick)
    elseif name == 'hs_pollution' then
        local surface = entity.surface
        return d_format_number(surface.pollutant_type and surface.get_pollution(entity.position) or 0)
    elseif warp[name] and M.valid(name) then
        local value = remote.call('WDM', warp[name], force.name)
        if name == 'hs_planet_image' then return nil, nil, value, 0.3 end
        return value
    end
end

return M

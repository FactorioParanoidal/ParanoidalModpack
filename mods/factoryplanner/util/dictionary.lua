-- Factory Planner's private flib translator. Dictionaries are built after the
-- planner's own prototype pass; no external flib dependency or progress GUI.
if helpers.stage ~= "runtime" then return {} end

--[[
MIT License

Copyright (c) 2020 raiguard

Permission is hereby granted, free of charge, to any person obtaining a copy
of this software and associated documentation files (the "Software"), to deal
in the Software without restriction, including without limitation the rights
to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
copies of the Software, and to permit persons to whom the Software is
furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all
copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
SOFTWARE.
]]

---@alias flib.Dictionary table<string, LocalisedString>
---@alias flib.TranslatedDictionary table<string, string>
---@class flib_dictionary
local translator = {}
translator.on_player_dictionaries_ready = script.generate_event_name()
local timeout = 60 * 5

local function get_data(initializing)
    local data = storage.__flib and storage.__flib.dictionary
    if not data then
        error("Модуль словарей неправильно инициализирован — убедитесь, что обрабатываются все события жизненного цикла.")
    end
    if initializing and data.init_ran then error("После инициализации словари изменять нельзя.") end
    return data
end

-- These two events are owned by this module, not by the general UI dispatcher.
-- The first tick freezes the raw dictionaries. A drained queue needs no polling.
local function subscribe(active)
    script.on_event(defines.events.on_tick, active and translator.on_tick or nil)
    script.on_event(defines.events.on_string_translated, active and translator.on_string_translated or nil)
end

function translator.on_load()
    local data = storage.__flib and storage.__flib.dictionary
    if data and (not data.init_ran or data.wip or data.to_translate[1]) then subscribe(true) end
end

local function player_for(language)
    for _, player in pairs(game.players) do
        if player.connected and player.locale == language then return player end
    end
end

local function queue_language(data, language)
    if data.wip and data.wip.language == language then return end
    for _, queued in ipairs(data.to_translate) do
        if queued == language then return end
    end
    data.to_translate[#data.to_translate + 1] = language
end

local function begin_language(data, language, player)
    local dicts = {}
    for name in pairs(data.raw) do dicts[name] = {} end
    local wip = {
        language = language, translator = player, dict = next(data.raw), dicts = dicts,
        received_count = 0, requests = {}, request_tick = 0, finished = false,
    }
    data.wip = wip
    return wip
end

local function can_translate(wip)
    local player = wip.translator
    return player.valid and player.connected and player.locale == wip.language
end

local function request_batch(raw, wip)
    if wip.finished then return false end
    local dict, key = wip.dict, wip.key
    local strings, requests = {}, {}
    local limit = game.is_multiplayer() and 5 or 50
    while dict and #strings < limit do
        local message
        key, message = next(raw[dict], key)
        if key == nil then
            dict = next(raw, dict)
        else
            local index = #strings + 1
            strings[index] = message
            requests[index] = { dict = dict, key = key }
        end
    end
    if #strings == 0 then return false end
    -- Keep the start of the batch until all of its IDs have replied. The
    -- cursor of an unsubmitted final batch must never mark a locale ready.
    wip.last_batch_end = {
        language = wip.language, dict = wip.dict, key = wip.key, received_count = wip.received_count,
    }
    wip.request_tick = game.tick
    local ids = wip.translator.request_translations(strings)
    if not ids or #ids ~= #strings then return true end -- Retry after timeout.
    for i, id in ipairs(ids) do wip.requests[id] = requests[i] end
    wip.dict, wip.key, wip.finished = dict, key, dict == nil
    return true
end

local function ready(index)
    script.raise_event(translator.on_player_dictionaries_ready, { player_index = index })
end

local function advance(data)
    while true do
        local wip = data.wip
        if not wip then
            if not data.to_translate[1] then
                subscribe(false)
                return
            end
            local language = table.remove(data.to_translate, 1)
            local player = player_for(language)
            if player then wip = begin_language(data, language, player) end
        end
        if wip then
            if not can_translate(wip) then wip.translator = player_for(wip.language) end
            if not wip.translator then
                data.wip = nil
            elseif request_batch(data.raw, wip) then
                return
            else
                data.wip = nil
                data.translated[wip.language] = wip.dicts
                for index, player in pairs(game.players) do
                    if player.locale == wip.language then ready(index) end
                end
                if storage.__flib.dictionary ~= data or data.wip then return end
            end
        end
    end
end

local function retry(data, wip)
    local cursor = wip.last_batch_end
    if cursor and cursor.received_count ~= nil then
        wip.dict, wip.key, wip.received_count = cursor.dict, cursor.key, cursor.received_count
        wip.requests, wip.finished = {}, false
    else
        -- Old checkpoints did not store progress. A restart is confined to
        -- the one interrupted locale, not the already published dictionaries.
        begin_language(data, wip.language, wip.translator)
    end
    advance(data)
end

function translator.on_init()
    storage.__flib = storage.__flib or {}
    local data = { init_ran = false, raw = {}, raw_count = 0, to_translate = {}, translated = {} }
    storage.__flib.dictionary = data
    for _, player in pairs(game.players) do
        if player.connected then queue_language(data, player.locale) end
    end
    subscribe(true)
end

translator.on_configuration_changed = translator.on_init

function translator.on_tick()
    local data = get_data()
    if not data.init_ran then data.init_ran = true end
    local wip = data.wip
    if not wip then
        advance(data)
    elseif game.tick - wip.request_tick > timeout then
        retry(data, wip)
    end
end

function translator.on_string_translated(event)
    local data = get_data()
    local wip = data.wip
    local request = wip and wip.requests[event.id]
    if not request then return end
    if not can_translate(wip) then
        retry(data, wip)
        return
    end
    if event.player_index ~= wip.translator.index then return end
    wip.requests[event.id] = nil
    wip.received_count = wip.received_count + 1
    wip.dicts[request.dict][request.key] = event.translated and event.result or nil
    if not next(wip.requests) then advance(data) end
end

function translator.on_player_joined_game(event)
    local player = game.get_player(event.player_index)
    if not player then return end
    local data = get_data()
    if data.translated[player.locale] then
        ready(player.index)
        return
    end
    queue_language(data, player.locale)
    if not data.wip and data.init_ran then
        subscribe(true)
        advance(data)
    end
end

translator.on_player_locale_changed = translator.on_player_joined_game

-- Keep the embedded library's optional event API for standalone consumers.
translator.events = {
    [defines.events.on_player_joined_game] = translator.on_player_joined_game,
    [defines.events.on_player_locale_changed] = translator.on_player_locale_changed,
    [defines.events.on_string_translated] = translator.on_string_translated,
    [defines.events.on_tick] = translator.on_tick,
}

function translator.handle_events()
    for id, handler in pairs(translator.events) do
        if not script.get_event_handler(id) then script.on_event(id, handler) end
    end
end

function translator.new(name, initial_strings)
    local data = get_data(true)
    if data.raw[name] then error("Попытка создать словарь '" .. name .. "' повторно.") end
    local raw = {}
    if initial_strings then
        for key, message in pairs(initial_strings) do raw[key] = message end
        data.raw_count = data.raw_count + table_size(raw)
    end
    data.raw[name] = raw
end

function translator.add(dict_name, key, message)
    local data = get_data(true)
    local raw = data.raw[dict_name]
    if not raw then error("Словарь '" .. dict_name .. "' не существует.") end
    if raw[key] == nil and message ~= nil then data.raw_count = data.raw_count + 1 end
    if raw[key] ~= nil and message == nil then data.raw_count = data.raw_count - 1 end
    raw[key] = message
end

function translator.get_all(player_index)
    local player = game.get_player(player_index)
    if player then return get_data().translated[player.locale] end
end

function translator.get(player_index, dict_name)
    local data = get_data()
    if not data.raw[dict_name] then error("Словарь '" .. dict_name .. "' не существует.") end
    local player = game.get_player(player_index)
    local dictionaries = player and data.translated[player.locale]
    return dictionaries and dictionaries[dict_name]
end

return translator

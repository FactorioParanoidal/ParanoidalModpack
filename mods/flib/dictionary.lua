local flib_array = require("__flib__.array")
local flib_gui = require("__flib__.gui")
local mod_gui = require("__core__.lualib.mod-gui")

--- @alias flib.Dictionary table<string, LocalisedString>
--- Failed translations are absent. Use a locale fallback group when a value is required.
--- @alias flib.TranslatedDictionary table<string, string>
--- @class flib.DictionaryStorage
--- @field init_ran boolean
--- @field raw table<string, flib.Dictionary>
--- @field raw_count integer
--- @field to_translate string[]
--- @field translated table<string, table<string, flib.TranslatedDictionary>>
--- @field wip flib.DictionaryWipData?
--- @class flib.DictionaryWipData
--- @field dict string?
--- @field dicts table<string, flib.TranslatedDictionary>
--- @field finished boolean
--- @field key string?
--- @field last_batch_end {language: string, dict: string, key: string?, received_count: integer?}?
--- @field language string
--- @field received_count integer
--- @field requests table<uint, flib.DictionaryTranslationRequest>
--- @field request_tick uint
--- @field translator LuaPlayer
--- @class flib.DictionaryTranslationRequest
--- @field dict string
--- @field key string

--- Utilities for creating dictionaries of localised string translations.
--- @class flib_dictionary : event_handler
local flib_dictionary = {}
local request_timeout_ticks = 60 * 5

flib_dictionary.on_player_dictionaries_ready = script.generate_event_name()
--- @class flib.on_player_dictionaries_ready: EventData
--- @field player_index uint

--- @return flib.DictionaryStorage
local function get_data(init_only)
  local flib = storage.__flib
  local data = flib and flib.dictionary
  if not data then
    error("Модуль словарей неправильно инициализирован: убедитесь, что обрабатываются все события жизненного цикла.")
  end
  if init_only and data.init_ran then error("После инициализации словари изменять нельзя.") end
  return data
end

local function get_translator(language)
  for _, player in pairs(game.players) do
    if player.connected and player.locale == language then return player end
  end
end

local function can_translate(player, language)
  return player.valid and player.connected and player.locale == language
end

-- The window belongs to all mods using this library; only our row is ours.
local function progress_row(flow, window)
  if not window then
    local _, created = flib_gui.add(flow, {
      type = "frame", name = "flib_translation_progress", style = mod_gui.frame_style, direction = "vertical",
      {
        type = "label", style = "frame_title",
        caption = { "gui.flib-translating-dictionaries" },
        tooltip = { "gui.flib-translating-dictionaries-description" },
      },
      {
        type = "frame", name = "pane", style = "inside_shallow_frame_with_padding",
        style_mods = { top_padding = 8 }, direction = "vertical",
      },
    })
    window = created
  end
  local pane = window.pane
  local row = pane[script.mod_name]
  if row then return row end
  local _, created = flib_gui.add(pane, {
    type = "flow", name = script.mod_name,
    style_mods = { vertical_align = "center", top_margin = 4, horizontal_spacing = 8 },
    {
      type = "label", style = "caption_label", style_mods = { minimal_width = 130 },
      caption = { "?", { "mod-name." .. script.mod_name }, script.mod_name }, ignored_by_interaction = true,
    },
    { type = "empty-widget", style = "flib_horizontal_pusher" },
    { type = "label", name = "language", style = "bold_label", ignored_by_interaction = true },
    { type = "progressbar", name = "bar", style_mods = { top_margin = 1, width = 100 }, ignored_by_interaction = true },
    {
      type = "label", name = "percentage", style = "bold_label",
      style_mods = { width = 24, horizontal_align = "right" }, ignored_by_interaction = true,
    },
  })
  return created
end

local function update_gui(data, only_player)
  local wip = data.wip
  if not wip or data.raw_count == 0 then
    -- Also remove rows of players who disconnected mid-translation.
    for _, player in pairs(game.players) do
      local flow = player.gui.left.mod_gui_frame_flow
      local window = flow and flow.flib_translation_progress
      if window and window.pane then
        local row = window.pane[script.mod_name]
        if row then row.destroy() end
        if #window.pane.children == 0 then window.destroy() end
      end
    end
    return
  end
  local progress = math.min(1, wip.received_count / data.raw_count)
  local percentage = tostring(math.min(math.floor(progress * 100), 99)) .. "%"
  local tooltip = { "", wip.dict or { "gui.flib-finishing" }, "\n" .. wip.received_count .. " / " .. data.raw_count }
  for _, player in pairs(only_player and { only_player } or game.connected_players) do
    local flow = mod_gui.get_frame_flow(player)
    local row = progress_row(flow, flow.flib_translation_progress)
    row.language.caption = wip.language
    row.bar.value = progress
    row.percentage.caption = percentage
    row.tooltip = tooltip
  end
end

local function start_language(data, language, player)
  local dicts = {}
  for name in pairs(data.raw) do dicts[name] = {} end
  data.wip = {
    language = language, translator = player, dict = next(data.raw), dicts = dicts,
    received_count = 0, requests = {}, request_tick = 0, finished = false,
  }
  return data.wip
end

-- Advance a local cursor first. Neither a rejected request nor a missing
-- translator can turn an unsubmitted final batch into a completed language.
local function submit(data, wip)
  if wip.finished then return false end
  local dict, key = wip.dict, wip.key
  local messages, requests = {}, {}
  local limit = game.is_multiplayer() and 5 or 50
  while dict and #messages < limit do
    local message
    key, message = next(data.raw[dict], key)
    if key == nil then
      dict = next(data.raw, dict)
    else
      local index = #messages + 1
      messages[index] = message
      requests[index] = { dict = dict, key = key }
    end
  end
  if not messages[1] then return false end
  wip.last_batch_end = {
    language = wip.language, dict = wip.dict, key = wip.key, received_count = wip.received_count,
  }
  wip.request_tick = game.tick
  local ids = wip.translator.request_translations(messages)
  if not ids or #ids ~= #messages then return true end -- Leave the checkpoint for timeout recovery.
  for i = 1, #ids do wip.requests[ids[i]] = requests[i] end
  wip.dict, wip.key, wip.finished = dict, key, dict == nil
  return true
end

local function publish(data, wip)
  data.translated[wip.language] = wip.dicts
  data.wip = nil
  for index, player in pairs(game.players) do
    if player.locale == wip.language then
      script.raise_event(flib_dictionary.on_player_dictionaries_ready, { player_index = index })
      -- Ready listeners run synchronously. A listener that replaced storage
      -- has also withdrawn the dictionaries for the remaining subscribers.
      if not storage.__flib or storage.__flib.dictionary ~= data then return end
    end
  end
end

-- Called only at a batch boundary. Empty dictionaries need no engine event.
-- An invalidated translator either hands off to the same locale or cancels.
local function advance(data)
  while true do
    local wip = data.wip
    if not wip then
      if not data.to_translate[1] then break end
      local language = table.remove(data.to_translate, 1)
      local player = get_translator(language)
      if player then wip = start_language(data, language, player) end
    end
    if wip then
      if not can_translate(wip.translator, wip.language) then
        wip.translator = get_translator(wip.language)
      end
      if not wip.translator then
        data.wip = nil
      elseif submit(data, wip) then
        break
      else
        publish(data, wip)
        -- A ready listener can reinitialize the module or start another locale.
        if not storage.__flib or storage.__flib.dictionary ~= data or data.wip then return end
      end
    end
  end
  update_gui(data)
end

-- Old saves can contain a checkpoint without an entry count. Only that
-- one-time recovery needs to walk frozen dictionaries in next() order.
local function legacy_progress(raw, cursor)
  if cursor.key == nil then return 0 end
  local count = 0
  for name, strings in pairs(raw) do
    if name == cursor.dict then
      for key in pairs(strings) do
        count = count + 1
        if key == cursor.key then return count end
      end
      return nil
    end
    count = count + table_size(strings)
  end
end

local function retry(data, wip)
  local checkpoint = wip.last_batch_end
  local count = checkpoint and (checkpoint.received_count or legacy_progress(data.raw, checkpoint))
  if count then
    wip.dict, wip.key, wip.received_count = checkpoint.dict, checkpoint.key, count
    wip.requests, wip.finished = {}, false
  else
    start_language(data, wip.language, wip.translator)
  end
  advance(data)
end

function flib_dictionary.on_init()
  storage.__flib = storage.__flib or {}
  local previous = storage.__flib.dictionary
  local data = { init_ran = false, raw = {}, raw_count = 0, to_translate = {}, translated = {} }
  storage.__flib.dictionary = data
  if previous then update_gui(data) end
  local queued = {}
  for _, player in pairs(game.players) do
    if player.connected then
      local language = player.locale
      if not queued[language] then
        queued[language] = true
        data.to_translate[#data.to_translate + 1] = language
      end
    end
  end
end

flib_dictionary.on_configuration_changed = flib_dictionary.on_init

function flib_dictionary.on_tick()
  local data = get_data()
  if not data.init_ran then data.init_ran = true end
  local wip = data.wip
  if wip then
    if game.tick - wip.request_tick > request_timeout_ticks then retry(data, wip) end
  elseif data.to_translate[1] and next(data.raw) then
    advance(data)
  end
end

--- @param e EventData.on_string_translated
function flib_dictionary.on_string_translated(e)
  local data = get_data()
  local wip = data.wip
  local request = wip and wip.requests[e.id]
  if not request then return end
  if not can_translate(wip.translator, wip.language) then
    retry(data, wip)
    return
  end
  if e.player_index ~= wip.translator.index then return end
  wip.requests[e.id] = nil
  wip.received_count = wip.received_count + 1
  wip.dicts[request.dict][request.key] = e.translated and e.result or nil
  if not next(wip.requests) then advance(data) end
end

--- @param e EventData.on_player_joined_game
function flib_dictionary.on_player_joined_game(e)
  local player = game.get_player(e.player_index)
  if not player then return end
  local data, language = get_data(), player.locale
  if data.translated[language] then
    script.raise_event(flib_dictionary.on_player_dictionaries_ready, { player_index = e.player_index })
    if not storage.__flib or storage.__flib.dictionary ~= data or not player.valid then return end
  elseif not (data.wip and data.wip.language == language) and not flib_array.contains(data.to_translate, language) then
    data.to_translate[#data.to_translate + 1] = language
  end
  if data.wip then
    if not can_translate(data.wip.translator, data.wip.language) then
      retry(data, data.wip)
    else
      update_gui(data, player)
    end
  elseif data.init_ran and data.to_translate[1] and next(data.raw) then
    advance(data)
  end
end

flib_dictionary.on_player_locale_changed = flib_dictionary.on_player_joined_game

function flib_dictionary.on_player_left_game(e)
  local data = get_data()
  local wip = data.wip
  if wip and (not wip.translator.valid or wip.translator.index == e.player_index) then
    -- Keep full batches; resubmit only the uncommitted batch to a peer of
    -- this locale, or yield immediately to the next waiting language.
    retry(data, wip)
  end
end

--- Do not replace custom event handlers. Call the matching module handlers from them.
function flib_dictionary.handle_events()
  for id, handler in pairs(flib_dictionary.events) do
    if not script.get_event_handler(id) then script.on_event(id, handler) end
  end
end

flib_dictionary.events = {
  [defines.events.on_player_joined_game] = flib_dictionary.on_player_joined_game,
  [defines.events.on_player_left_game] = flib_dictionary.on_player_left_game,
  [defines.events.on_player_locale_changed] = flib_dictionary.on_player_locale_changed,
  [defines.events.on_string_translated] = flib_dictionary.on_string_translated,
  [defines.events.on_tick] = flib_dictionary.on_tick,
}

--- Create a dictionary before the first tick. Its name must be unique.
--- @param name string
--- @param initial_strings flib.Dictionary?
--- @param take_ownership boolean? Pass true only for a fresh plain table the caller will no longer use.
function flib_dictionary.new(name, initial_strings, take_ownership)
  local data = get_data(true)
  if data.raw[name] then error("Попытка создать словарь '" .. name .. "' повторно.") end
  local entries = take_ownership == true and initial_strings or {}
  if initial_strings then
    if entries ~= initial_strings then
      for key, value in pairs(initial_strings) do entries[key] = value end
    end
    data.raw_count = data.raw_count + table_size(entries)
  end
  data.raw[name] = entries
end

--- @param dict_name string
--- @param key string
--- @param localised LocalisedString
function flib_dictionary.add(dict_name, key, localised)
  local data = get_data(true)
  local raw = data.raw[dict_name]
  if not raw then error("Словарь '" .. dict_name .. "' не существует.") end
  if raw[key] == nil then
    if localised ~= nil then data.raw_count = data.raw_count + 1 end
  elseif localised == nil then
    data.raw_count = data.raw_count - 1
  end
  raw[key] = localised
end

--- Returns the shared read-only dictionaries for this locale, or nil until ready.
--- @param player_index uint
--- @return table<string, flib.TranslatedDictionary>?
function flib_dictionary.get_all(player_index)
  local player = game.get_player(player_index)
  if player then return get_data().translated[player.locale] end
end

--- @param player_index uint
--- @param dict_name string
--- @return flib.TranslatedDictionary?
function flib_dictionary.get(player_index, dict_name)
  local data = get_data()
  if not data.raw[dict_name] then error("Словарь '" .. dict_name .. "' не существует.") end
  local player = game.get_player(player_index)
  local translated = player and data.translated[player.locale]
  return translated and translated[dict_name]
end

return flib_dictionary

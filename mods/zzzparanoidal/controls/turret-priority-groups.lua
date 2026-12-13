-- Приоритет турели по группам врагов (ПР-072, решение пользователя 2026-11-06): панель справа от окна турели,
-- свёрнута по умолчанию, раскрытие запоминается у каждого игрока. Фильтры «Тип врага» (категории вкладки «Враги»:
-- tweaks/custom/enemies-tab.lua и ряды robotarmy-citadel) и «Фракция» (фракции Rampant, стихии Bob) работают вместе;
-- «Добавить в приоритет», «Убрать», «Очистить список» меняют список приоритетных целей самой турели (его переносят
-- копирование настроек, чертежи и смена ранга HeroTurretRedux). Копии вожаков и боссов Paranoidal-Rampant (скрытые
-- прототипы) идут вместе со своим врагом. «Не стрелять по летунам»: летуны уходят из списка, все остальные враги
-- добавляются, включается «Стрелять только по приоритетным целям»; повторное нажатие возвращает как было (записи,
-- добавленные после этого вручную, остаются).
-- Нагрузка: только окно турели, кнопки панели, копирование настроек и замена ранга; без on_tick.
local M = {}

local PREFIX = "pd_tpg_"
local TYPES = {["ammo-turret"] = true, ["electric-turret"] = true, ["fluid-turret"] = true}
-- Категории вкладки «Враги» (буква подгруппы paranoidal-enemies-<буква>-NNN).
local CATEGORIES = {"a", "b", "c", "d", "e", "f", "g", "h", "i"}
local FLYERS = "c"
-- Фракции Rampant в порядке Paranoidal-Rampant, затем стихии Bob без пары у Rampant.
local FACTIONS = {"neutral", "acid", "laser", "fire", "inferno", "wasp", "spawner", "electric", "physical", "troll",
	"poison", "suicide", "nuclear", "energy-thief", "fast", "juggernaut", "arachnids", "piercing", "explosive"}
local RAMPANT_KINDS = {"super-hive", "biter-spawner", "spitter-spawner", "hive", "biter", "spawn", "spitter", "flyer",
	"worm"}
local BOB_ELEMENTS = {"piercing", "electric", "acid", "explosive", "poison", "fire"}

---------------------------------------------------------------------------------------------------
-- Группы: только из прототипов, поэтому кэш вне storage одинаков у всех участников мультиплеера.

local groups = nil

local function escape(s)
	return (s:gsub("%-", "%%-"))
end

local function faction_of(name, category)
	for _, kind in ipairs(RAMPANT_KINDS) do
		local faction = name:match("^(.-)%-" .. escape(kind) .. "%-v%d+%-t%d+%-rampant$")
		if faction then return faction end
	end
	local source = name:match("^(.-)%-%a+%-v%d+%-t%d+%-drone%-rampant$")
	if source then return source:match("^(.-)%-worm$") or source end
	if name:match("^crystal%-v%d+%-drain%-rampant$") then return "energy-thief" end
	if (category == "a" or category == "b" or category == "d" or category == "e")
		and not (name:sub(1, 3) == "maf" or name:sub(1, 3) == "bm-" or name:sub(1, 3) == "bm_") then
		for _, element in ipairs(BOB_ELEMENTS) do
			if name:find("-" .. element .. "-", 1, true) then return element end
		end
		return "neutral"
	end
	return nil
end

local function load_groups()
	if groups then return groups end
	local entries, by_name = {}, {}
	for name, prototype in pairs(prototypes.entity) do
		local subgroup = (not prototype.hidden) and prototype.subgroup
		local category = subgroup and subgroup.name:match("^paranoidal%-enemies%-(%a)%-%d+$")
		if category then
			local entry = {name = name, category = category, faction = faction_of(name, category), copies = {},
				key = subgroup.order .. "|" .. (prototype.order or "") .. "|" .. name}
			entries[#entries + 1] = entry
			by_name[name] = entry
		end
	end
	table.sort(entries, function(a, b) return a.key < b.key end)
	for name, prototype in pairs(prototypes.get_entity_filtered({{filter = "type", type = "unit"}})) do
		local base = prototype.hidden and (name:match("^(.+)%-champion%-from%-") or name:match("^(.+)%-hour%-boss%-from%-"))
		local entry = base and by_name[base]
		if entry then entry.copies[#entry.copies + 1] = name end
	end
	local categories, factions = {}, {}
	for _, entry in ipairs(entries) do
		table.sort(entry.copies)
		categories[entry.category] = true
		if entry.faction then factions[entry.faction] = true end
	end
	local present_categories, present_factions = {}, {}
	for _, c in ipairs(CATEGORIES) do if categories[c] then present_categories[#present_categories + 1] = c end end
	for _, f in ipairs(FACTIONS) do if factions[f] then present_factions[#present_factions + 1] = f end end
	groups = {entries = entries, categories = present_categories, factions = present_factions}
	return groups
end

-- Записи под выбор игрока: {names = имена в порядке вкладки (враг, затем его копии), enemies, copies}.
local function matching(choice, predicate)
	local names, enemies, copies = {}, 0, 0
	for _, entry in ipairs(load_groups().entries) do
		local ok
		if predicate then
			ok = predicate(entry)
		else
			ok = (not next(choice.categories) or choice.categories[entry.category])
				and (not next(choice.factions) or (entry.faction and choice.factions[entry.faction]))
		end
		if ok then
			names[#names + 1] = entry.name
			enemies = enemies + 1
			for _, copy in ipairs(entry.copies) do
				names[#names + 1] = copy
				copies = copies + 1
			end
		end
	end
	return {names = names, enemies = enemies, copies = copies}
end

local function flyers()
	return matching(nil, function(entry) return entry.category == FLYERS end).names
end

local function not_flyers()
	return matching(nil, function(entry) return entry.category ~= FLYERS end).names
end

local function set_of(names)
	local set = {}
	for _, name in ipairs(names) do set[name] = true end
	return set
end

---------------------------------------------------------------------------------------------------
-- Список приоритетов турели.

local function state()
	local s = storage.turret_priority_groups
	if not s then
		s = {players = {}, air = {}}
		storage.turret_priority_groups = s
	end
	return s
end

local function is_turret(entity)
	return entity and entity.valid and TYPES[entity.type] and entity.unit_number ~= nil
end

local function read_list(turret)
	local names = {}
	for i, prototype in ipairs(turret.priority_targets) do names[i] = prototype.name end
	return names
end

-- Записывает список: записи с первого отличия снимаются с конца и пишутся заново (без повторов по ходу записи).
local function write_list(turret, names)
	local old = read_list(turret)
	local first = 1
	while first <= #names and names[first] == old[first] do first = first + 1 end
	for i = #old, first, -1 do turret.set_priority_target(i, nil) end
	for i = first, #names do turret.set_priority_target(i, names[i]) end
end

local function without(list, set)
	local result = {}
	for _, name in ipairs(list) do
		if not set[name] then result[#result + 1] = name end
	end
	return result
end

local function append(list, names)
	local present = set_of(list)
	local added = {}
	for _, name in ipairs(names) do
		if not present[name] then
			present[name] = true
			list[#list + 1] = name
			added[#added + 1] = name
		end
	end
	return added
end

local function add_names(turret, names)
	local list = read_list(turret)
	local added = append(list, names)
	write_list(turret, list)
	local record = state().air[turret.unit_number]
	if record and #added > 0 then
		-- A ground target the player removes and adds back is now their own entry.
		local ground, kept = set_of(not_flyers()), set_of(record.kept)
		for _, name in ipairs(added) do
			if ground[name] and not kept[name] then record.kept[#record.kept + 1] = name end
		end
	end
end

local function remove_names(turret, names)
	write_list(turret, without(read_list(turret), set_of(names)))
end

local function forget_air(turret)
	state().air[turret.unit_number] = nil
end

local function copy_names(list)
	if not list then return nil end
	local copy = {}
	for i, name in ipairs(list) do copy[i] = name end
	return copy
end

-- Each turret owns its undo record, including after paste or a script replacement.
local function remember_air(turret, record)
	state().air[turret.unit_number] = {
		original = copy_names(record.original), kept = copy_names(record.kept),
		removed = copy_names(record.removed), ignore = record.ignore,
	}
	script.register_on_object_destroyed(turret)
end

-- `original` records the order before the toggle; `kept` distinguishes player ground
-- entries from those added by the toggle. The large generated target list is not stored.
-- Включено: есть запись или (после чертежа) список без летунов, со всеми остальными врагами, и галка.
local function air_on(turret, present)
	if state().air[turret.unit_number] then return true end
	if not turret.ignore_unprioritised_targets then return false end
	local list = present or set_of(read_list(turret))
	for _, name in ipairs(flyers()) do if list[name] then return false end end
	for _, name in ipairs(not_flyers()) do if not list[name] then return false end end
	return true
end

local function undo_air(list, record)
	local added = set_of(not_flyers())
	for _, name in ipairs(record.kept) do added[name] = nil end
	local remaining = without(list, added)
	local removed = {}
	for _, name in ipairs(record.removed) do
		if prototypes.entity[name] then removed[#removed + 1] = name end
	end
	append(remaining, removed)
	if not record.original then return remaining end -- old saves did not store the order

	local present, result = set_of(remaining), {}
	for _, name in ipairs(record.original) do
		if present[name] then result[#result + 1] = name end
	end
	append(result, remaining)
	return result
end

local function toggle_air(turret)
	local s = state()
	if air_on(turret) then
		local record = s.air[turret.unit_number]
		local list = read_list(turret)
		if record then
			write_list(turret, undo_air(list, record))
			turret.ignore_unprioritised_targets = record.ignore
		else
			write_list(turret, without(list, set_of(not_flyers())))
			turret.ignore_unprioritised_targets = false
		end
		forget_air(turret)
	else
		local original = read_list(turret)
		local flying = set_of(flyers())
		local removed = {}
		for _, name in ipairs(original) do if flying[name] then removed[#removed + 1] = name end end
		local list = without(original, flying)
		local ground = set_of(not_flyers())
		local kept = {}
		for _, name in ipairs(list) do if ground[name] then kept[#kept + 1] = name end end
		append(list, not_flyers())
		write_list(turret, list)
		remember_air(turret, {original = original, kept = kept, removed = removed, ignore = turret.ignore_unprioritised_targets})
		turret.ignore_unprioritised_targets = true
	end
end

---------------------------------------------------------------------------------------------------
-- Панель.

local function player_state(index)
	local s = state()
	local p = s.players[index]
	if not p then
		p = {expanded = false, categories = {}, factions = {}}
		s.players[index] = p
	end
	return p
end

local function opened_turret(player)
	local entity = player.opened
	if player.opened_gui_type == defines.gui_type.entity and is_turret(entity) then return entity end
	return nil
end

local function frame_of(player)
	return player.gui.relative[PREFIX .. "frame"]
end

local function find(element, name)
	if element.name == name then return element end
	for _, child in pairs(element.children) do
		local found = find(child, name)
		if found then return found end
	end
	return nil
end

local WIDTH, GAP = 364, 8
local HALF = (WIDTH - GAP) / 2
local LOCALE = "paranoidal-turret-groups."

local function filter_table(parent, name, keys, label_prefix)
	local tooltip = {LOCALE .. name .. "-tooltip"}
	parent.add({type = "label", name = PREFIX .. name .. "_heading", style = "caption_label", tooltip = tooltip})
	local t = parent.add({type = "table", name = PREFIX .. name, column_count = 2})
	t.style.horizontal_spacing = GAP
	t.style.vertical_spacing = 2
	local function checkbox(key, caption)
		local box = t.add({type = "checkbox", name = PREFIX .. name .. "_" .. (key or "all"),
			caption = {LOCALE .. caption}, tooltip = tooltip, state = false, tags = {group = name, key = key}})
		box.style.width = HALF - 10 -- место под прокрутку на небольшом экране
		box.style.height = 22
	end
	checkbox(nil, "all")
	for _, key in ipairs(keys) do checkbox(key, label_prefix .. key) end
end

local function update_filter(parent, name, keys, chosen)
	local t = parent[PREFIX .. name]
	local function mark(key, checked)
		local box = t[PREFIX .. name .. "_" .. key]
		box.state = checked
		box.style.font_color = checked and {1, 0.81, 0.49} or {1, 1, 1}
	end
	local count = 0
	for _, key in ipairs(keys) do
		mark(key, chosen[key] == true)
		if chosen[key] then count = count + 1 end
	end
	-- «Все» снимает ограничение, в том числе для врагов без фракции.
	mark("all", count == 0)
	local title = {LOCALE .. name}
	parent[PREFIX .. name .. "_heading"].caption = count == 0 and title or {LOCALE .. "selection", title, count, #keys}
end

local function update(player, ask_clear)
	local frame = frame_of(player)
	if not (frame and frame.valid) then return end
	local p = player_state(player.index)
	local turret = opened_turret(player)
	frame.visible = turret ~= nil
	if not turret then return end
	local title = frame[PREFIX .. "title"]
	title.caption = {LOCALE .. (p.expanded and "title-expanded" or "title-collapsed")}
	local body = frame[PREFIX .. "body"]
	body.visible = p.expanded
	local confirm = body[PREFIX .. "confirmation"]
	confirm.visible = false
	if not p.expanded then return end
	local g = load_groups()
	local filters = body[PREFIX .. "filters"]
	update_filter(filters, "who", g.categories, p.categories)
	update_filter(filters, "faction", g.factions, p.factions)

	local m = matching(p)
	local list = read_list(turret)
	local present = set_of(list)
	local remove = 0
	for _, name in ipairs(m.names) do if present[name] then remove = remove + 1 end end
	local add = #m.names - remove
	body[PREFIX .. "count"].caption = #m.names == 0 and {LOCALE .. "empty"}
		or {LOCALE .. "count", #m.names, m.enemies, m.copies}
	local actions = body[PREFIX .. "actions"]
	actions[PREFIX .. "add"].caption = {LOCALE .. "add", add}
	actions[PREFIX .. "add"].enabled = add > 0
	actions[PREFIX .. "remove"].caption = {LOCALE .. "remove", remove}
	actions[PREFIX .. "remove"].enabled = remove > 0
	local status = body[PREFIX .. "status"]
	status[PREFIX .. "size"].caption = {LOCALE .. "size", #list}
	status[PREFIX .. "clear"].enabled = #list > 0
	confirm.visible = ask_clear == true and #list > 0
	status.visible = not confirm.visible
	if confirm.visible then
		confirm.tags = {unit = turret.unit_number, size = #list}
		confirm[PREFIX .. "confirm"].caption = {LOCALE .. "confirm", #list}
	end
	body[PREFIX .. "air"].toggled = air_on(turret, present)
end

local function build(player)
	local old = frame_of(player)
	if old then old.destroy() end
	local frame = player.gui.relative.add({type = "frame", name = PREFIX .. "frame", direction = "vertical",
		anchor = {gui = defines.relative_gui_type.turret_gui, position = defines.relative_gui_position.right}})
	frame.add({type = "button", name = PREFIX .. "title", caption = {"paranoidal-turret-groups.title-collapsed"},
		tooltip = {"paranoidal-turret-groups.title-tooltip"}})
	local body = frame.add({type = "flow", name = PREFIX .. "body", direction = "vertical"})
	body.style.width = WIDTH
	body.style.vertical_spacing = 6
	local filters = body.add({type = "scroll-pane", name = PREFIX .. "filters", style = "naked_scroll_pane",
		horizontal_scroll_policy = "never", vertical_scroll_policy = "auto"})
	filters.style.width = WIDTH
	local g = load_groups()
	filter_table(filters, "who", g.categories, "cat-")
	filters.add({type = "line"})
	filter_table(filters, "faction", g.factions, "fac-")
	body.add({type = "line"})
	local count = body.add({type = "label", name = PREFIX .. "count"})
	count.style.width = WIDTH
	count.style.single_line = false
	local function row(name)
		local flow = body.add({type = "flow", name = PREFIX .. name, direction = "horizontal"})
		flow.style.horizontal_spacing = GAP
		return flow
	end
	local function button(parent, name, width, style, dynamic)
		local b = parent.add({type = "button", name = PREFIX .. name, style = style,
			caption = not dynamic and {LOCALE .. name} or nil})
		if name ~= "confirm" and name ~= "cancel" then b.tooltip = {LOCALE .. name .. "-tooltip"} end
		b.style.width = width
	end
	local actions = row("actions")
	button(actions, "add", HALF, nil, true)
	button(actions, "remove", HALF, nil, true)
	body.add({type = "line"})
	local status = row("status")
	status.add({type = "label", name = PREFIX .. "size", style = "caption_label"}).style.width = 110
	button(status, "refresh", 98)
	button(status, "clear", WIDTH - 208 - 2 * GAP)
	-- На месте очистки появляется отмена: двойной щелчок не стирает список.
	local confirm = row("confirmation")
	button(confirm, "confirm", HALF, "red_button", true)
	button(confirm, "cancel", HALF)
	button(body, "air", WIDTH)
end

local function ensure(player)
	local frame = frame_of(player)
	local body = frame and frame.valid and frame[PREFIX .. "body"]
	-- В сохранении могла остаться прежняя панель с кнопками.
	if body and body[PREFIX .. "filters"] then return true end
	build(player)
	return false
end

function M.on_checked(event)
	local element = event.element
	if not (element and element.valid and element.type == "checkbox") or element.name:sub(1, #PREFIX) ~= PREFIX then return end
	local player = game.get_player(event.player_index)
	if not opened_turret(player) then return end
	local p = player_state(player.index)
	local tags = element.tags
	local chosen = tags.group == "who" and p.categories or p.factions
	if tags.key then
		chosen[tags.key] = element.state or nil
	else
		for key in pairs(chosen) do chosen[key] = nil end
	end
	update(player)
end

function M.on_click(event)
	local element = event.element
	if not (element and element.valid and element.type == "button") or element.name:sub(1, #PREFIX) ~= PREFIX then return end
	local player = game.get_player(event.player_index)
	local turret = opened_turret(player)
	if not turret then return end
	if not ensure(player) then update(player) return end
	local p = player_state(player.index)
	local name = element.name:sub(#PREFIX + 1)
	if name == "title" then
		p.expanded = not p.expanded
	elseif name == "add" then
		add_names(turret, matching(p).names)
	elseif name == "remove" then
		remove_names(turret, matching(p).names)
	elseif name == "confirm" then
		local confirm = element.parent
		local tags = confirm.tags
		if p.expanded and confirm.visible and tags.unit == turret.unit_number and tags.size == #turret.priority_targets then
			write_list(turret, {})
			forget_air(turret)
		end
	elseif name == "air" then
		toggle_air(turret)
	end
	-- Обновление и отмена только пересчитывают состояние панели, без опроса на каждом тике.
	update(player, name == "clear")
end

-- Окно турели другого вида (если движок тоже покажет панель) получает её скрытой.
function M.on_opened(event)
	if event.gui_type ~= defines.gui_type.entity then return end
	local player = game.get_player(event.player_index)
	if is_turret(event.entity) then ensure(player) end
	update(player)
end

-- Копирование настроек (Shift+ПКМ/ЛКМ, copy_settings): список и галку движок переносит сам, также между турелями
-- разных типов (пулемётная → лазерная, огнемётная; автотест enemies-panel); запись кнопки «летуны» переходит здесь.
function M.on_pasted(event)
	local source, destination = event.source, event.destination
	if not (is_turret(source) and is_turret(destination)) then return end
	local record = state().air[source.unit_number]
	if record then
		remember_air(destination, record)
	else
		forget_air(destination)
	end
end

-- HeroTurretRedux меняет ранг, пересоздавая турель в том же вызове (script_raised_destroy, затем
-- script_raised_built на том же месте): запись кнопки «летуны» переходит на новую турель.
-- Только между этими двумя событиями одного тика, поэтому не в storage: устаревшее значение с другим тиком
-- не применяется (у подключившегося игрока его нет).
local moving = nil

function M.on_script_destroy(event)
	local entity = event.entity
	if not is_turret(entity) then return end
	local record = state().air[entity.unit_number]
	if record then
		moving = {tick = event.tick, surface = entity.surface.index, x = entity.position.x, y = entity.position.y,
			record = record}
	end
end

function M.on_script_built(event)
	local entity = event.entity
	local m = moving
	moving = nil
	if not (m and m.tick == event.tick and is_turret(entity)) then return end
	if entity.surface.index == m.surface and entity.position.x == m.x and entity.position.y == m.y then
		remember_air(entity, m.record)
	end
end

function M.on_destroyed(event)
	if event.type == defines.target_type.entity and event.useful_id then
		local s = storage.turret_priority_groups
		if s then s.air[event.useful_id] = nil end
	end
end

function M.on_configuration_changed()
	groups = nil
	for _, player in pairs(game.players) do
		local frame = frame_of(player)
		if frame then frame.destroy() end
	end
	local s = storage.turret_priority_groups
	if s then
		-- выбор, которого больше нет в сборке, сбрасывается
		local g = load_groups()
		local categories, factions = set_of(g.categories), set_of(g.factions)
		for _, p in pairs(s.players) do
			for key in pairs(p.categories) do if not categories[key] then p.categories[key] = nil end end
			for key in pairs(p.factions) do if not factions[key] then p.factions[key] = nil end end
		end
	end
end

function M.on_player_removed(event)
	local s = storage.turret_priority_groups
	if s then s.players[event.player_index] = nil end
end

-- Сохранить ранее зарегистрированные обработчики zzz, как в соседних модулях.
local function on(event, callback)
	local previous = script.get_event_handler(event)
	script.on_event(event, function(e)
		if previous then previous(e) end
		callback(e)
	end)
end

function M.install()
	on(defines.events.on_gui_click, M.on_click)
	on(defines.events.on_gui_checked_state_changed, M.on_checked)
	on(defines.events.on_gui_opened, M.on_opened)
	on(defines.events.on_entity_settings_pasted, M.on_pasted)
	on(defines.events.script_raised_destroy, M.on_script_destroy)
	on(defines.events.script_raised_built, M.on_script_built)
	on(defines.events.on_object_destroyed, M.on_destroyed)
	on(defines.events.on_player_removed, M.on_player_removed)
	-- Крючок диагностического мода локальных тестов: события GUI скрипт не вызывает, тест зовёт те же обработчики
	-- с настоящими элементами. Регистрируется только при активном моде pd-port21-diag.
	if script.active_mods["pd-port21-diag"] then
		remote.add_interface("paranoidal-turret-groups-test", {
			open = function(index, entity)
				local player = game.get_player(index)
				player.opened = entity
				M.on_opened({player_index = index, gui_type = defines.gui_type.entity, entity = entity})
				return frame_of(player) ~= nil and frame_of(player).visible
			end,
			why = function(index)
				local player = game.get_player(index)
				local opened = player.opened
				return {opened = opened and opened.object_name == "LuaEntity" and opened.name or tostring(opened),
					gui_type = player.opened_gui_type, controller = player.controller_type,
					surface = player.surface.name, connected = player.connected, frame = frame_of(player) ~= nil}
			end,
			click = function(index, name)
				local frame = frame_of(game.get_player(index))
				local element = frame and find(frame, PREFIX .. name)
				if not element then return false end
				local event = {element = element, player_index = index}
				if element.type == "checkbox" then
					element.state = not element.state
					M.on_checked(event)
				else
					M.on_click(event)
				end
				return true
			end,
			caption = function(index, name)
				local frame = frame_of(game.get_player(index))
				local element = frame and find(frame, PREFIX .. name)
				return element and {visible = element.visible, toggled = element.type == "checkbox" and element.state
					or element.type == "button" and element.toggled or nil,
					caption = element.caption} or nil
			end,
			groups = function()
				local g = load_groups()
				local copies = 0
				for _, entry in ipairs(g.entries) do copies = copies + #entry.copies end
				return {entries = #g.entries, copies = copies, categories = g.categories, factions = g.factions,
					flyers = #flyers(), not_flyers = #not_flyers()}
			end,
			list = function(turret) return read_list(turret) end,
			air_record = function(turret)
				local record = state().air[turret.unit_number]
				return record and {kept = #record.kept, removed = #record.removed, ignore = record.ignore} or nil
			end,
		})
	end
end

return M

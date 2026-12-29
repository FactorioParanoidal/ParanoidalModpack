-- Приоритет турели по группам врагов (ПР-072, решение пользователя 2026-11-06): панель справа от окна турели,
-- свёрнута по умолчанию, раскрытие запоминается у каждого игрока. Фильтры «Тип врага» (категории вкладки «Враги»:
-- tweaks/custom/enemies-tab.lua и ряды robotarmy-citadel) и «Фракция» (фракции Rampant, стихии Bob) работают вместе;
-- «Добавить в приоритет», «Убрать», «Очистить список» меняют список приоритетных целей самой турели (его переносят
-- копирование настроек, чертежи и смена ранга HeroTurretRedux). Копии вожаков и боссов Paranoidal-Rampant (скрытые
-- прототипы) идут вместе со своим врагом. «Не стрелять по летунам»: летуны уходят из списка, все остальные враги
-- добавляются, включается «Стрелять только по приоритетным целям»; повторное нажатие возвращает как было (записи,
-- добавленные после этого вручную, остаются).
-- Именованные шаблоны команды: явная публикация, перенос по событиям, без on_tick.
local M = {}
local presets = require("controls.turret-priority-presets")
local picker = require("controls.turret-priority-picker")

local PREFIX = "pd_tpg_"
local TYPES = {["ammo-turret"] = true, ["electric-turret"] = true, ["fluid-turret"] = true}
-- Категории вкладки «Враги» (буква подгруппы paranoidal-enemies-<буква>-NNN).
local symbols = require("prototypes.turret-priority-symbols")
local CATEGORIES, FACTIONS = symbols.categories, symbols.factions
local FLYERS = "c"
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
	-- One immutable bucket per type/faction pair. A hidden copy belongs to its base enemy's bucket.
	local categories, factions, cells, by_pair = {}, {}, {}, {}
	local flying, ground = {}, {}
	for _, entry in ipairs(entries) do
		table.sort(entry.copies)
		local pair = entry.category .. ":" .. (entry.faction or "")
		local cell = by_pair[pair]
		if not cell then
			cell = {category = entry.category, faction = entry.faction, enemies = 0, copies = 0}
			by_pair[pair] = cell
			cells[#cells + 1] = cell
		end
		cell.enemies = cell.enemies + 1
		cell.copies = cell.copies + #entry.copies
		local list = entry.category == FLYERS and flying or ground
		list[#list + 1] = entry.name
		by_name[entry.name] = cell
		for _, copy in ipairs(entry.copies) do
			list[#list + 1] = copy
			by_name[copy] = cell
		end
		categories[entry.category] = true
		if entry.faction then factions[entry.faction] = true end
	end
	local present_categories, present_factions = {}, {}
	for _, c in ipairs(CATEGORIES) do if categories[c] then present_categories[#present_categories + 1] = c end end
	for _, f in ipairs(FACTIONS) do if factions[f] then present_factions[#present_factions + 1] = f end end
	groups = {entries = entries, categories = present_categories, factions = present_factions,
		cells = cells, by_name = by_name, flying = flying, ground = ground}
	return groups
end

-- Only mutations need the ordered names. Never concatenate buckets: the tab can interleave them.
local function matching_names(choice)
	local names = {}
	local any_type, any_faction = not next(choice.categories), not next(choice.factions)
	for _, entry in ipairs(load_groups().entries) do
		if (any_type or choice.categories[entry.category]) and (any_faction or choice.factions[entry.faction]) then
			names[#names + 1] = entry.name
			for _, copy in ipairs(entry.copies) do names[#names + 1] = copy end
		end
	end
	return names
end

local function flyers()
	return load_groups().flying
end

local function not_flyers()
	return load_groups().ground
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
	if not (entity and entity.valid) then return false end
	local kind = entity.type
	if kind == "entity-ghost" then kind = entity.ghost_type end
	return TYPES[kind] and entity.unit_number ~= nil
end

local function native_list(turret)
	return turret.priority_targets
end

local function targets(turret)
	if turret.type ~= "entity-ghost" then return native_list(turret) end
	-- Some ghosts only expose indexed access (same fallback as HeroTurretRedux).
	local ok, list = pcall(native_list, turret)
	if ok and list then return list end
	list = {}
	while true do
		local found, target = pcall(turret.get_priority_target, #list + 1)
		if not found or not target then return list end
		list[#list + 1] = target
	end
end

local function read_list(turret, list)
	local names = {}
	for i, prototype in ipairs(list or targets(turret)) do names[i] = prototype.name end
	return names
end

-- Записывает список: записи с первого отличия снимаются с конца и пишутся заново (без повторов по ходу записи).
local function write_list(turret, names, old)
	old = old or read_list(turret)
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
	local size = #list
	local added = append(list, names)
	if #added == 0 then return end
	for i, name in ipairs(added) do turret.set_priority_target(size + i, name) end
	local record = state().air[turret.unit_number]
	if record then
		-- A ground target the player removes and adds back is now their own entry.
		local ground, kept = set_of(not_flyers()), set_of(record.kept)
		for _, name in ipairs(added) do
			if ground[name] and not kept[name] then record.kept[#record.kept + 1] = name end
		end
		presets.refresh_undo_tag(turret)
	end
end

local function remove_names(turret, names)
	local list = read_list(turret)
	write_list(turret, without(list, set_of(names)), list)
end

local function forget_air(turret)
	state().air[turret.unit_number] = nil
	presets.refresh_undo_tag(turret)
end

local function copy_names(list)
	if not list then return nil end
	local copy = {}
	for i, name in ipairs(list) do copy[i] = name end
	return copy
end

-- Each turret owns its undo record, including after paste or a script replacement.
local function copy_air(record)
	if not record then return nil end
	return {original = copy_names(record.original), kept = copy_names(record.kept),
		removed = copy_names(record.removed), ignore = record.ignore}
end

local function remember_air(turret, record)
	state().air[turret.unit_number] = copy_air(record)
	if record then script.register_on_object_destroyed(turret) end
	presets.refresh_undo_tag(turret)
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
	local record = state().air[turret.unit_number]
	local original = read_list(turret)
	if record or (turret.ignore_unprioritised_targets and air_on(turret, set_of(original))) then
		if record then
			write_list(turret, undo_air(original, record), original)
			turret.ignore_unprioritised_targets = record.ignore
		else
			write_list(turret, without(original, set_of(not_flyers())), original)
			turret.ignore_unprioritised_targets = false
		end
		forget_air(turret)
	else
		local flying = set_of(flyers())
		local removed = {}
		for _, name in ipairs(original) do if flying[name] then removed[#removed + 1] = name end end
		local list = without(original, flying)
		local ground = set_of(not_flyers())
		local kept = {}
		for _, name in ipairs(list) do if ground[name] then kept[#kept + 1] = name end end
		append(list, not_flyers())
		write_list(turret, list, original)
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
	if player.opened_gui_type == defines.gui_type.entity and is_turret(entity) and entity.force == player.force then
		return entity
	end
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

local WIDTH, COMPACT, GAP = 364, 232, 8
local HALF = (WIDTH - GAP) / 2
local LOCALE = "paranoidal-turret-groups."

local function totals()
	return {enemies = 0, copies = 0, present = 0}
end

local function include(total, cell, present)
	total.enemies = total.enemies + cell.enemies
	total.copies = total.copies + cell.copies
	total.present = total.present + present
end

-- These counts belong to the turret. The filters and tooltips below belong to a viewer.
local function count_targets(g, names)
	local seen, counts = {}, {}
	for _, name in ipairs(names) do
		local cell = g.by_name[name]
		if cell and not seen[name] then
			seen[name] = true
			counts[cell] = (counts[cell] or 0) + 1
		end
	end
	return seen, counts
end

local function summarize(g, p, counts)
	local total, types, factions = totals()
	if p.symbols then
		types, factions = {all = totals()}, {all = totals()}
		for _, key in ipairs(g.categories) do types[key] = totals() end
		for _, key in ipairs(g.factions) do factions[key] = totals() end
	end
	local any_type, any_faction = not next(p.categories), not next(p.factions)
	for _, cell in ipairs(g.cells) do
		local n = counts[cell] or 0
		local type_ok = any_type or p.categories[cell.category]
		local faction_ok = any_faction or p.factions[cell.faction]
		if type_ok and faction_ok then include(total, cell, n) end
		if types and faction_ok then
			include(types.all, cell, n)
			if types[cell.category] then include(types[cell.category], cell, n) end
		end
		if factions and type_ok then
			include(factions.all, cell, n)
			if factions[cell.faction] then include(factions[cell.faction], cell, n) end
		end
	end
	return total, types, factions
end

local function filter_table(parent, name, keys, label_prefix, icons)
	local tooltip = {LOCALE .. name .. "-tooltip"}
	parent.add({type = "label", name = PREFIX .. name .. "_heading", style = "caption_label", tooltip = tooltip})
	local t = parent.add({type = "table", name = PREFIX .. name, column_count = icons and 5 or 2})
	t.style.horizontal_spacing = icons and 2 or GAP
	t.style.vertical_spacing = 2
	local function option(key)
		local caption = key and label_prefix .. key or "all"
		local id = PREFIX .. (icons and "icon_" or "") .. name .. "_" .. (key or "all")
		local tags = {group = name, key = key}
		if icons then
			t.add({type = "sprite-button", name = id, style = "slot_button", sprite = symbols.sprite(caption),
				mouse_button_filter = {"left"}, tags = tags})
		else
			local box = t.add({type = "checkbox", name = id, caption = {LOCALE .. caption},
				tooltip = tooltip, state = false, tags = tags})
			box.style.width = HALF - 10
			box.style.height = 22
		end
	end
	option(nil)
	for _, key in ipairs(keys) do option(key) end
end

local function layout(body, g, icons)
	local width = icons and COMPACT or WIDTH
	local half = (width - GAP) / 2
	local filters, grid = body[PREFIX .. "filters"], body[PREFIX .. "grid"]
	filters.visible, grid.visible = not icons, icons
	local pane = icons and grid or filters
	if not pane[PREFIX .. "who"] then
		pane.style.width = width
		filter_table(pane, "who", g.categories, "cat-", icons)
		pane.add({type = "line"})
		filter_table(pane, "faction", g.factions, "fac-", icons)
	end
	body.style.width = width
	body[PREFIX .. "count"].style.width = width
	body[PREFIX .. "air"].style.width = width
	local actions, confirm = body[PREFIX .. "actions"], body[PREFIX .. "confirmation"]
	actions[PREFIX .. "add"].style.width = half
	actions[PREFIX .. "remove"].style.width = half
	confirm[PREFIX .. "confirm"].style.width = half
	confirm[PREFIX .. "cancel"].style.width = half
	local status = body[PREFIX .. "status"]
	status[PREFIX .. "refresh"].visible = not icons
	status[PREFIX .. "refresh_icon"].visible = icons
	status[PREFIX .. "size"].style.width = icons and 100 or 110
	status[PREFIX .. "clear"].style.width = icons and 88 or 140
	status[PREFIX .. "clear"].caption = {LOCALE .. (icons and "clear-short" or "clear")}
end

local function description(group, key)
	if group == "who" then
		if key == "all" then return "all-types" end
		if key == FLYERS then return "flyer-info" end
		if key == "f" or key == "g" or key == "h" then return "no-faction" end
		return "type-info"
	end
	if key == "all" then return "all-factions" end
	if key == "piercing" or key == "explosive" then return "bob-info" end
	for _, element in ipairs(BOB_ELEMENTS) do if key == element then return "combined-info" end end
	return "rampant-info"
end

local function update_filter(parent, name, keys, chosen, stats)
	local t = parent[PREFIX .. name]
	local prefix = PREFIX .. (stats and "icon_" or "") .. name .. "_"
	local function mark(key, checked)
		local box = t[prefix .. key]
		if stats then
			local n = stats[key]
			local count = n.enemies + n.copies
			local caption = key == "all" and "all" or (name == "who" and "cat-" or "fac-") .. key
			local action = key == "all" and "reset" or (checked and "deselect" or "select")
			box.toggled = checked
			box.tooltip = {LOCALE .. "symbol-tip", {LOCALE .. caption}, {LOCALE .. (checked and "selected" or "unselected")},
				{LOCALE .. description(name, key)}, {LOCALE .. "count", count, n.enemies, n.copies},
				n.present, count - n.present, {LOCALE .. action}}
		else
			box.state = checked
			box.style.font_color = checked and {1, 0.81, 0.49} or {1, 1, 1}
		end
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

-- Native slot and checkbox changes raise no mod GUI event. Keep a snapshot only
-- for expanded, open panels, never for every turret or every preset member.
local function stop_watching(event)
	local s = storage.turret_priority_groups
	if s and s.watching then s.watching[event.player_index] = nil end
end

local function update(player, ask_clear, current_list, redraws)
	local frame = frame_of(player)
	if not (frame and frame.valid) then return end
	local p = player_state(player.index)
	local turret = opened_turret(player)
	local s = state()
	s.watching = s.watching or {}
	if not turret or not p.expanded then s.watching[player.index] = nil end
	frame.visible = turret ~= nil
	if not turret then return end
	picker.close(frame)
	local title = frame[PREFIX .. "title"]
	title.caption = {LOCALE .. (p.expanded and "title-expanded" or "title-collapsed")}
	local body = frame[PREFIX .. "body"]
	body.visible = p.expanded
	local confirm = body[PREFIX .. "confirmation"]
	confirm.visible = false
	if not p.expanded then return end
	local g = load_groups()
	local icons = p.symbols == true
	local filters = body[PREFIX .. (icons and "grid" or "filters")]
	if not filters.visible then layout(body, g, icons) end
	local unit = turret.unit_number
	local cached = redraws and redraws[unit]
	local list, present, counts
	if cached then
		-- A later confirmation can replace just one player's watch. Keep its list private.
		list, present, counts = copy_names(cached.list), cached.present, cached.counts
	else
		list = read_list(turret, current_list)
		present, counts = count_targets(g, list)
		if redraws then redraws[unit] = {list = list, present = present, counts = counts} end
	end
	local group = presets.for_unit(unit, turret.force.index)
	local watch = {unit = unit, list = list, ignore = turret.ignore_unprioritised_targets,
		id = group and group.id, version = group and group.version, members = group and table_size(group.members)}
	s.watching[player.index] = watch
	picker.update(body, icons and COMPACT or WIDTH, group, watch)
	local m, types, factions = summarize(g, p, counts)
	update_filter(filters, "who", g.categories, p.categories, types)
	update_filter(filters, "faction", g.factions, p.factions, factions)
	local count = m.enemies + m.copies
	local remove, add = m.present, count - m.present
	body[PREFIX .. "count"].caption = count == 0 and {LOCALE .. "empty"}
		or {LOCALE .. "count", count, m.enemies, m.copies}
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
		confirm[PREFIX .. "confirm"].caption = {LOCALE .. (icons and "confirm-short" or "confirm"), #list}
	end
	body[PREFIX .. "air"].toggled = air_on(turret, present)
end

local function changed(watch, turret, list)
	local group = presets.current(turret)
	if watch.unit ~= turret.unit_number or watch.id ~= (group and group.id)
		or watch.version ~= (group and group.version) or watch.members ~= (group and table_size(group.members))
		or watch.ignore ~= turret.ignore_unprioritised_targets
		or #watch.list ~= #list then return true end
	for i, prototype in ipairs(list) do
		if watch.list[i] ~= prototype.name then return true end
	end
	return false
end

local function confirm_order(player, turret, remember)
	local watching = state().watching
	local watch = watching and watching[player.index]
	if not watch or watch.unit ~= turret.unit_number then return false end
	if remember then
		-- A native edit can precede the next refresh by up to 20 ticks.
		watch.list, watch.ignore = read_list(turret), turret.ignore_unprioritised_targets
		watch.members = table_size(presets.current(turret).members)
		return true
	end
	return not changed(watch, turret, targets(turret))
end

local function refresh_open_panels()
	presets.restore_legacy_ghosts()
	local s = storage.turret_priority_groups
	local first = s and s.watching and next(s.watching)
	if not first then return end
	local shared = next(s.watching, first) and {}
	local redraws
	for index, watch in pairs(s.watching) do
		local player = game.get_player(index)
		local turret = player and player.connected and opened_turret(player)
		local frame = turret and frame_of(player)
		if not (frame and frame.valid and frame.visible) then
			s.watching[index] = nil
		elseif frame[PREFIX .. "body"].visible then
			local unit = turret.unit_number
			local list = shared and shared[unit] or targets(turret)
			if shared then shared[unit] = list end
			if changed(watch, turret, list) then
				if shared and not redraws then redraws = {} end
				update(player, false, list, redraws)
			end
		end
	end
end

local function build(player)
	local old = frame_of(player)
	if old then old.destroy() end
	local frame = player.gui.relative.add({type = "frame", name = PREFIX .. "frame", direction = "vertical",
		anchor = {gui = defines.relative_gui_type.turret_gui, position = defines.relative_gui_position.right}})
	frame.add({type = "button", name = PREFIX .. "title", caption = {"paranoidal-turret-groups.title-collapsed"},
		tooltip = {"paranoidal-turret-groups.title-tooltip"}})
	local body = frame.add({type = "flow", name = PREFIX .. "body", direction = "vertical"})
	body.style.vertical_spacing = 6
	body.add({type = "checkbox", name = PREFIX .. "symbols", caption = {LOCALE .. "symbols"},
		tooltip = {LOCALE .. "symbols-tooltip"}, state = player_state(player.index).symbols == true})
	picker.build(frame, body)
	-- Build a view's controls only when first shown. Keep its scroll position across switches.
	for _, name in ipairs({"filters", "grid"}) do
		body.add({type = "scroll-pane", name = PREFIX .. name, style = "naked_scroll_pane", visible = false,
			horizontal_scroll_policy = "never", vertical_scroll_policy = "auto"})
	end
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
	status.add({type = "sprite-button", name = PREFIX .. "refresh_icon", style = "tool_button",
		sprite = "utility/refresh", tooltip = {LOCALE .. "refresh-tooltip"}})
	button(status, "clear", 140)
	-- На месте очистки появляется отмена: двойной щелчок не стирает список.
	local confirm = row("confirmation")
	button(confirm, "confirm", HALF, "red_button", true)
	button(confirm, "cancel", HALF)
	button(body, "air", WIDTH)
end

local function ensure(player)
	local frame = frame_of(player)
	local body = frame and frame.valid and frame[PREFIX .. "body"]
	-- Existing saves may still have the old panel.
	if body and frame[PREFIX .. "preset_picker"] then return true end
	build(player)
	return false
end

local function choose(p, tags, checked)
	local chosen = tags.group == "who" and p.categories or p.factions
	if tags.key then
		if checked == nil then checked = not chosen[tags.key] end
		chosen[tags.key] = checked or nil
	else
		for key in pairs(chosen) do chosen[key] = nil end
	end
end

function M.on_checked(event)
	local element = event.element
	if not (element and element.valid and element.type == "checkbox") or element.name:sub(1, #PREFIX) ~= PREFIX then return end
	local player = game.get_player(event.player_index)
	if not opened_turret(player) then return end
	local p = player_state(player.index)
	if element.name == PREFIX .. "symbols" then
		p.symbols = element.state
	else
		choose(p, element.tags, element.state)
		ensure(player)
	end
	update(player)
end

function M.on_click(event)
	local element = event.element
	if not (element and element.valid) or element.name:sub(1, #PREFIX) ~= PREFIX then return end
	if element.type ~= "button" and element.type ~= "sprite-button" then return end
	if element.name:find(PREFIX .. "preset_", 1, true) == 1 then return end
	local player = game.get_player(event.player_index)
	local turret = opened_turret(player)
	if not turret then return end
	if not ensure(player) then update(player) return end
	local p = player_state(player.index)
	local name = element.name:sub(#PREFIX + 1)
	if name == "title" then
		p.expanded = not p.expanded
	elseif name:sub(1, 5) == "icon_" then
		choose(p, element.tags)
	elseif name == "add" then
		add_names(turret, matching_names(p))
	elseif name == "remove" then
		remove_names(turret, matching_names(p))
	elseif name == "confirm" then
		local confirm = element.parent
		local tags = confirm.tags
		if p.expanded and confirm.visible and tags.unit == turret.unit_number and confirm_order(player, turret) then
			write_list(turret, {}, state().watching[player.index].list)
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
	if is_turret(event.entity) and event.entity.force == player.force then
		presets.track_ghost(event.entity)
		ensure(player)
	end
	update(player)
end

-- До on_object_destroyed в конце тика старая запись и связь с шаблоном ещё доступны.
-- Hero сообщает номер именно заменяемой турели. Сопоставление по месту оставляем
-- только для старого интерфейса Hero.
local moving = nil

function M.on_script_destroy(event)
	local entity = event.entity
	if not is_turret(entity) or entity.type == "entity-ghost" then return end
	local hero = remote.interfaces.HeroTurretRedux
	if hero and hero.replacement_source then return end
	local record, group = state().air[entity.unit_number], presets.current(entity)
	if record or group then
		moving = {tick = event.tick, surface = entity.surface.index, x = entity.position.x, y = entity.position.y,
			force = entity.force.index, record = record, group = group}
	end
end

function M.on_script_built(event)
	local entity = event.entity
	if not is_turret(entity) or entity.type == "entity-ghost" then return end
	local hero = remote.interfaces.HeroTurretRedux
	if hero and hero.replacement_source then
		local s, links = storage.turret_priority_groups, storage.turret_priority_presets
		if not ((s and next(s.air)) or (links and next(links.links))) then return end
		local source = remote.call("HeroTurretRedux", "replacement_source", entity.unit_number)
		if not source then return end
		local record = s and s.air[source]
		if record then remember_air(entity, record) end
		local group = presets.for_unit(source, entity.force.index)
		if group then presets.assign(entity, group, true) end
		return
	end
	local m = moving
	if m and m.tick == event.tick and entity.surface.index == m.surface and entity.force.index == m.force
		and entity.position.x == m.x and entity.position.y == m.y then
		moving = nil
		remember_air(entity, m.record)
		if m.group then presets.assign(entity, m.group, true) end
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
	presets.sync()
	for _, player in pairs(game.players) do
		local frame = frame_of(player)
		if frame then frame.destroy() end
	end
	local s = storage.turret_priority_groups
	if s then
		s.watching = nil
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
	stop_watching(event)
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
	on(defines.events.on_gui_closed, function(e)
		if e.gui_type == defines.gui_type.entity then stop_watching(e) end
	end)
	on(defines.events.on_player_left_game, stop_watching)
	script.on_nth_tick(20, refresh_open_panels)
	presets.install(on, {is_turret = is_turret, types = TYPES, read = read_list, write = write_list,
		air = function(turret) return copy_air(state().air[turret.unit_number]) end,
		air_for_unit = function(unit)
			local s = storage.turret_priority_groups
			return s and s.air[unit]
		end, restore_air = remember_air})
	picker.install(on, opened_turret, frame_of, update, confirm_order)
	on(defines.events.script_raised_destroy, M.on_script_destroy)
	local entities = require("controls.entity-events")
	entities.on(defines.events.script_raised_built, M.on_script_built, entities.types(TYPES))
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
					or (element.type == "button" or element.type == "sprite-button") and element.toggled or nil,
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

-- Развёртывание турелей: только что построенная турель игрока несколько секунд не стреляет
-- (disabled_by_script), её уже можно зарядить и её уже бьют враги. Против «крепости за секунду»
-- в центре гнезда. Действует на постройку руками, роботами, наноботами и скриптами.
-- Нагрузка: обработчик постройки только для турелей; включение — корзины по тикам, раз в STEP
-- тиков читается одна запись. Индикатор — кольцо из дуг, которые по очереди гаснут; их удаляет сам
-- движок по time_to_live (и вместе с турелью), скрипт их не обновляет.
local M = {}

local STEP = 15 -- шаг корзин включения, тиков; 60 занят burner-pump-status
local SEGMENTS = 8
local GAP = 0.1 -- радиан между дугами
local START = 1.5 * math.pi -- первая дуга начинается сверху, кольцо гаснет по часовой стрелке
local COLOR = {r = 0.9, g = 0.6, b = 0, a = 0.9}
local SETTING_TURRET = "paranoidal-turret-deploy-delay"
local SETTING_ARTILLERY = "paranoidal-artillery-deploy-delay"
local SETTING_INDICATOR = "paranoidal-turret-deploy-indicator"
local TYPES = {["ammo-turret"] = true, ["electric-turret"] = true, ["fluid-turret"] = true,
	["artillery-turret"] = true}
local STATUS = {diode = defines.entity_status_diode.yellow, label = {"paranoidal-turret-deploy.status"}}

-- Радиус кольца по имени прототипа; false — турель не задерживается (скрытые и служебные части
-- без "player-creation", например bi-arboretum-area). Зависит только от прототипов, поэтому
-- кэш вне storage одинаков у всех участников мультиплеера.
local radius_by_name = {}
local function ring_radius(entity)
	local name = entity.name
	local radius = radius_by_name[name]
	if radius == nil then
		local prototype = entity.prototype
		radius = false
		-- ранги HeroTurretRedux с встроенным боеприпасом скрыты только ради подсказок исследований
		if (not prototype.hidden or name:find("^hero%-turret%-%d+%-for%-")) and prototype.has_flag("player-creation") then
			local box = prototype.selection_box
			local size = math.max(box.right_bottom.x - box.left_top.x, box.right_bottom.y - box.left_top.y)
			radius = math.max(0.35, size * 0.28)
		end
		radius_by_name[name] = radius
	end
	return radius
end

-- Замена работающей турели: исключение живёт только в стеке вызова.
-- Старый протокол передавал лишь имя; новый отличает вложенные постройки.
local skip_name, skip_tick, skip_units = nil, nil, {}
local equivalent_turn

local function state()
	local s = storage.turret_deploy
	if not s then
		s = {}
		storage.turret_deploy = s
	end
	return s
end

-- Keep the existing buckets in saves. Index them once for old saves and
-- resolve any duplicate unit to its last pending deadline, irrespective of order.
local function deadlines()
	local index = storage.turret_deploy_due
	if not index then
		index = {}
		for due, bucket in pairs(storage.turret_deploy or {}) do
			for unit in pairs(bucket) do
				if not index[unit] or index[unit] < due then index[unit] = due end
			end
		end
		storage.turret_deploy_due = index
	end
	return index
end

local function owns_status(status)
	local label = status and status.label
	return type(label) == "table" and label[1] == STATUS.label[1]
end

local function draw(entity, ticks, radius)
	local seg = 2 * math.pi / SEGMENTS
	local arc = {color = COLOR, min_radius = radius * 0.72, max_radius = radius, angle = seg - GAP,
		start_angle = 0, target = entity, surface = entity.surface, time_to_live = 1}
	for k = 1, SEGMENTS do
		arc.start_angle = (START + (k - 1) * seg + GAP / 2) % (2 * math.pi)
		arc.time_to_live = math.ceil(ticks * k / SEGMENTS)
		rendering.draw_arc(arc)
	end
end

-- Турель включается на тике due (кратен STEP).
local function hold(entity, due, radius, inherited)
	local unit, index = entity.unit_number, deadlines()
	if not unit or index[unit] then return end -- duplicate delivery is not a second build
	if entity.disabled_by_script and not (inherited and (not entity.custom_status or owns_status(entity.custom_status))) then return end
	local s = state()
	local bucket = s[due]
	if not bucket then
		bucket = {}
		s[due] = bucket
	end
	bucket[unit], index[unit] = entity, due
	entity.disabled_by_script = true
	entity.custom_status = STATUS
	if settings.global[SETTING_INDICATOR].value then draw(entity, due - game.tick, radius) end
end

local function activate(entity)
	-- Захват логовом или другой скрипт может заменить нашу блокировку.
	if not owns_status(entity.custom_status) then return end
	entity.disabled_by_script = false
	entity.custom_status = nil
end

local function on_built(e)
	local entity = e.entity
	if not (entity and entity.valid and TYPES[entity.type]) then return end
	local unit = entity.unit_number
	if unit and skip_units[unit] == entity.name then
		skip_units[unit] = nil
		return
	end
	if skip_name == entity.name and skip_tick == game.tick then skip_name = nil; return end
	local radius = ring_radius(entity)
	if not radius then return end
	local setting = entity.type == "artillery-turret" and SETTING_ARTILLERY or SETTING_TURRET
	local ticks = math.floor(settings.global[setting].value * 60 + 0.5)
	if ticks <= 0 then return end
	hold(entity, math.ceil((game.tick + ticks) / STEP) * STEP, radius)
end

-- Скрипты создают и чужие турели (руины, стражи): задержка только для сил с игроками.
local function on_script_built(e)
	local entity = e.entity
	if not (entity and entity.valid and TYPES[entity.type]) then return end
	if not entity.force.players[1] then return end
	local turn = equivalent_turn
	if turn and not turn.source.valid and entity.name == turn.name and entity.force == turn.force
		and entity.surface == turn.surface and entity.quality == turn.quality and entity.direction == turn.direction then
		local p = entity.position
		if p.x == turn.position.x and p.y == turn.position.y then
			-- A verified Hero replacement is observable by clone handlers before
			-- turn() returns. Give that exact unit the remaining delay now.
			local hero = remote.interfaces.HeroTurretRedux
			if hero and hero.replacement_source and remote.call("HeroTurretRedux", "replacement_source", entity.unit_number) == turn.unit then
				turn.bucket[turn.unit], deadlines()[turn.unit] = nil, nil
				if turn.due > game.tick then hold(entity, turn.due, ring_radius(entity), true) else activate(entity) end
			else
				turn.builds[#turn.builds + 1] = entity
			end
			return
		end
	end
	on_built(e)
end

-- Only the accepted, same-body operation takes the old deadline. A different
-- script build observed during the remote call still gets its ordinary delay.
function M.turn(source, direction, replace)
	local unit = source.unit_number
	local due = unit and source.disabled_by_script and owns_status(source.custom_status) and deadlines()[unit]
	local bucket = due and state()[due]
	if not bucket or bucket[unit] ~= source then return replace(source, direction) end
	local prior = equivalent_turn
	local turn = {source = source, unit = unit, due = due, bucket = bucket,
		name = source.name, force = source.force, surface = source.surface,
		position = source.position, quality = source.quality, direction = direction, builds = {}}
	equivalent_turn = turn
	local ok, turned = pcall(replace, source, direction)
	equivalent_turn = prior
	for _, entity in ipairs(turn.builds) do
		if entity.valid then
			if ok and entity == turned then
				bucket[unit], deadlines()[unit] = nil, nil
				if due > game.tick then hold(entity, due, ring_radius(entity), true) else activate(entity) end
			else
				on_built({entity = entity})
			end
		end
	end
	if not ok then error(turned, 0) end
	return turned
end

-- Копия разворачивающейся турели получает остаток её отсчёта; работающая копируется работающей.
local function on_cloned(e)
	local source, destination = e.source, e.destination
	if not (destination and destination.valid and TYPES[destination.type]) then return end
	if not (source and source.valid and source.disabled_by_script and source.unit_number) then return end
	local radius = ring_radius(destination)
	if not radius then return end
	local unit = source.unit_number
	local due = deadlines()[unit]
	local bucket = due and state()[due]
	if bucket and bucket[unit] == source and owns_status(source.custom_status) then
		if due > game.tick then hold(destination, due, radius, true) else activate(destination) end
	end
end

local function on_step(e)
	local s = storage.turret_deploy
	local bucket = s and s[e.tick]
	if not bucket then return end
	local index = deadlines()
	s[e.tick] = nil
	for unit, entity in pairs(bucket) do
		if index[unit] == e.tick then
			index[unit] = nil
			if entity.valid then activate(entity) end
		end
	end
end

-- on_init / on_configuration_changed: корзины, которые уже не попадут на шаг (смена STEP в новой
-- версии), включаются сразу — турель не остаётся выключенной навсегда.
function M.sync()
	local s = state()
	local tick = game.tick
	storage.turret_deploy_due = nil
	local index = deadlines()
	local stale = {}
	for due in pairs(s) do
		if due <= tick or due % STEP ~= 0 then stale[#stale + 1] = due end
	end
	for _, due in ipairs(stale) do
		for unit, entity in pairs(s[due]) do
			if index[unit] == due then
				index[unit] = nil
				if entity.valid then activate(entity) end
			end
		end
		s[due] = nil
	end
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
	remote.add_interface("paranoidal_turret_deploy", {
		skip_next = function(name, unit)
			if unit then skip_units[unit] = name else skip_name, skip_tick = name, game.tick end
		end,
	})
	on(defines.events.on_built_entity, on_built)
	on(defines.events.on_robot_built_entity, on_built)
	on(defines.events.on_space_platform_built_entity, on_built)
	on(defines.events.script_raised_built, on_script_built)
	on(defines.events.script_raised_revive, on_script_built)
	on(defines.events.on_entity_cloned, on_cloned)
	script.on_nth_tick(STEP, on_step)
end

return M

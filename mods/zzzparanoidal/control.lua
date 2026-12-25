require("controls.heroturrets_script") -- скрипт разжалования турелей
require("controls.spilled_items") -- высыпание содержимого сущности при разрушении (настройка item-drop)
local sync_air_filter_beta8 = require("controls.air-filter-beta8")
local burner_pump_status = require("controls.burner-pump-status")
local loader_shells = require("controls.loader-shells")
local automatic_cursed_fmd = require("controls.automatic-cursed-fmd")
local gas_reservoir = require("features.gas-reservoir.control")
local lab_productivity = require("controls.lab-productivity")
local rail_support_power = require("controls.rail-support-power")
rail_support_power.install() -- Кабель в опорах эстакадных рельсов (только с elevated-rails).
require("controls.battery-locomotive-return").install() -- Аккумулятор BET при разборке MU-и hiend-локомотивов.
require("controls.torch-no-loot") -- Разобранный факел пропадает целиком.
local turret_deploy = require("controls.turret-deploy")
turret_deploy.install() -- Построенная турель включается через несколько секунд (настройки карты).
local turret_priority_groups = require("controls.turret-priority-groups")
turret_priority_groups.install() -- Панель «Приоритет по группам» у окна турели (ПР-072).
local flamethrower_fuels = require("features.flamethrower-fuels.control")
require("controls.turret-rotate").install() -- R / Shift+R поворачивают стоящую турель с сектором обстрела.
local rocket_victory = require("controls.rocket-victory")
rocket_victory.install() -- Победа за первую ракету со своим текстом (без SpaceX).
local fluid_output_wake = require("controls.fluid-output-wake")
fluid_output_wake.install() -- Будит манипуляторы машин «предметы → жидкость» после пробки на выходе (ошибка движка).
-- Открытие карты вокруг цели артиллерии (из AtomicArtillery2): последним в цепочке on_entity_died,
-- гнёзда и черви идут только в него.
require("controls.artillery-reveal").install()
-- Install after loader-shells chains the SpilledItems handler; neither consumer
-- handles these inventory/grid-less types. Keep every other type, including modded containers.
-- Spawners and worms pass the filter for artillery-reveal only (it does not hand them on).
if script.get_event_handler(defines.events.on_entity_died) then
	local death_filters = {}
	for _, entity_type in ipairs({"unit", "tree", "fish", "cliff", "simple-entity"}) do
		death_filters[#death_filters + 1] = {filter = "type", type = entity_type, invert = true, mode = "and"}
	end
	script.set_event_filter(defines.events.on_entity_died, death_filters)
end
-- ###############################################################################################
-- from some corpse marker
script.on_event(defines.events.on_pre_player_died, function(event)
	local player = game.get_player(event.player_index)
	if not player then return end
	local name = player.name
	local minutes = math.floor(event.tick / 3600)
	-- The viewed surface and camera can be far from the dying character.
	player.force.add_chart_tag(player.physical_surface, {
		position = player.physical_position,
		text = (name ~= "" and "Труп: " .. name or "Труп") .. string.format("; Время: %d:%02d", math.floor(minutes / 60), minutes % 60),
		icon = {
			type = "virtual",
			name = "signal-info",
		},
	})
end)

local function off_evo() --удаление эволюции
	game.map_settings.enemy_evolution.enabled = false
end

-- Богатство основных ресурсов на новых чанках Наувиса. Размер жил задаёт RSO.
local resourceNames = {
	"angels-ore1",
	"angels-ore2",
	"coal",
	"angels-ore3",
	"angels-ore4",
	"angels-ore5",
	"angels-ore6",
	"angels-natural-gas",
	"crude-oil",
}

-- Только существующие прототипы: фильтр движка вместо перебора всех сущностей чанка (деревья, декор).
local resourceFilter = {}
for _, name in ipairs(resourceNames) do
	if prototypes.entity[name] then
		resourceFilter[#resourceFilter + 1] = name
	end
end

if settings.startup["newbie_resourse"].value == true and resourceFilter[1] then
	script.on_event(defines.events.on_chunk_generated, function(event)
		if event.surface.name ~= "nauvis" then return end
		local area = event.area
		local lo, hi = area.left_top, area.right_bottom
		for _, entity in pairs(event.surface.find_entities_filtered{
			area = area, type = "resource", name = resourceFilter,
		}) do
			-- A large deposit can intersect more than one query. Only its centre owns the multiplier.
			local p = entity.position
			if p.x >= lo.x and p.x < hi.x and p.y >= lo.y and p.y < hi.y then
				entity.amount = math.min(entity.amount * 5, 4294967294)
			end
		end
	end)
end

local function evo_and_dolly() --выключаем эволюцию
	if (settings.global["paranoidal-disable-vanilla-evolution"] or {}).value then
		off_evo()
	end
end


local function disable_obsolete_basic_logistics()
	if not (script.active_mods["aai-industry"] and script.active_mods["boblogistics"]) then
		return
	end
	for _, force in pairs(game.forces) do
		local basic_logistics = force.technologies["basic-logistics"]
		-- Не отключать восстановленную видимую basic-logistics Beta 8.
		if basic_logistics and basic_logistics.prototype.hidden and force.technologies["logistics-0"] then
			basic_logistics.enabled = false
		end
	end
end

script.on_init(function() --наш любимый init, запрещаем двигать наши насосы
	evo_and_dolly()
	disable_obsolete_basic_logistics()
	sync_air_filter_beta8()
	burner_pump_status.init()
	loader_shells.init()
	rail_support_power.sync()
	turret_deploy.sync()
	flamethrower_fuels.sync()
	automatic_cursed_fmd.sync()
	rocket_victory.sync()
	fluid_output_wake.sync()
	fluid_output_wake.register_dolly()
	gas_reservoir.sync()
end)

script.on_load(function() --без дропа эволюции потому что game недоступен
	fluid_output_wake.register_dolly()
	lab_productivity.on_load()
end)

-- Пожарные турели переехали в paranoidal-flammable-fluids (он рисует свои стволы): убрать старые стволы
-- и состояние модуля controls/fire-safety.lua из сохранений.
local function drop_old_fire_safety()
	local old = storage.fire_safety
	if not old then return end
	for _, rec in pairs(old.turrets or {}) do
		if type(rec) == "table" and rec.render and rec.render.valid then rec.render.destroy() end
	end
	storage.fire_safety = nil
end

script.on_configuration_changed(function() --фикс эволюции при загрузке игры, если галочка была убрана и поставлена вновь
	evo_and_dolly()
	disable_obsolete_basic_logistics()
	sync_air_filter_beta8()
	burner_pump_status.init()
	loader_shells.init()
	rail_support_power.sync()
	drop_old_fire_safety()
	turret_deploy.sync()
	turret_priority_groups.on_configuration_changed()
	flamethrower_fuels.sync()
	automatic_cursed_fmd.sync()
	rocket_victory.sync()
	fluid_output_wake.sync()
	fluid_output_wake.register_dolly()
	gas_reservoir.sync()
	lab_productivity.sync()
end)

script.on_event(defines.events.on_player_joined_game, disable_obsolete_basic_logistics)

-- Стартовое сообщение бортового компьютера показывает zzzparanoidal-start-bnl (весь старт в одном моде).

-- Пресет вех Paranoidal для paranoidal-achievements (бывший Milestones; remote-интерфейс paranoidal_milestones).
require("controls.milestones-preset").install()

-- Цветные пинги: кольцо и ник цветом игрока у GPS-ссылки в чате.
require("controls.ping-color").install()

-- Bind the shared entity events only after the last consumer supplies its filters.
local entity_events = require("controls.entity-events")
automatic_cursed_fmd.install()
gas_reservoir.install(entity_events.on)
lab_productivity.install()
entity_events.install()

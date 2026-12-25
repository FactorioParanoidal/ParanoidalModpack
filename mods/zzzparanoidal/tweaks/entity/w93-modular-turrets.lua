-- W93 Modular Turrets: поздние исправления сборки, в том числе для исходной версии мода.
-- Подключается после ammo-stats-1_1: копия дробинки берёт её урон 1.1.
if not mods["scattergun_turret"] then
	return
end

-- Предметы W93 содержат числа из автономного мода. В сборке и сектор, и скорость
-- иные. Пишем параметры основания, а не значения после улучшений HeroTurretRedux.
local special = {
	["w93-scattergun-turret"] = "scattergun",
	["w93-beam-turret"] = "line",
	["w93-beam-turret2"] = "electric",
}
local function describe(turret)
	if not turret then return end
	local item = data.raw.item[turret.name]
	local attack = turret.attack_parameters
	if not (item and item.place_result == turret.name and attack and attack.turn_range and turret.rotation_speed) then return end
	if item.localised_description then return end
	local arc = math.floor(attack.turn_range * 3600 + 0.5) / 10
	local speed = math.floor(turret.rotation_speed * 360 * 60 * 10 + 0.5) / 10
	local details = { "paranoidal-w93.targeting", tostring(arc), tostring(speed) }
	local role = special[turret.name]
	item.localised_description = role and { "", { "paranoidal-w93." .. role }, "\n", details } or details
end
describe(data.raw["ammo-turret"]["w93-scattergun-turret"])

-- Улучшение MK1 -> MK2 без петли: у импульсного лазера MK1 вёл сам в себя, у остальных пар
-- MK2 возвращал к MK1, радары тоже были закольцованы.
for _, pair in ipairs({
	{ "ammo-turret", "w93-hmg-turret" },
	{ "ammo-turret", "w93-gatling-turret" },
	{ "ammo-turret", "w93-lcannon-turret" },
	{ "ammo-turret", "w93-dcannon-turret" },
	{ "ammo-turret", "w93-hcannon-turret" },
	{ "ammo-turret", "w93-rocket-turret" },
	{ "electric-turret", "w93-plaser-turret" },
	{ "electric-turret", "w93-tlaser-turret" },
	{ "electric-turret", "w93-beam-turret" },
	{ "radar", "w93-radar-turret" },
}) do
	local prototypes = data.raw[pair[1]]
	local mk1, mk2 = prototypes[pair[2]], prototypes[pair[2] .. "2"]
	describe(mk1)
	describe(mk2)
	if mk1 and mk2 then
		mk1.next_upgrade = mk2.name
		if mk2.next_upgrade == mk1.name or mk2.next_upgrade == mk2.name then mk2.next_upgrade = nil end
	elseif mk1 and (mk1.next_upgrade == mk1.name or mk1.next_upgrade == pair[2] .. "2") then
		mk1.next_upgrade = nil
	elseif mk2 and mk2.next_upgrade == pair[2] then
		mk2.next_upgrade = nil
	end
end

-- Корпус турелей 2,4 → 2,1 клетки, как у плазменной турели Bob: повёрнутый на 45° корпус 2,4 занимает 4×4 клетки
-- вместо 3×3 и стоит на другой сетке (сдвиг на полклетки), поэтому поворот на 1/8 (controls/turret-rotate.lua)
-- двигал турель. Все турели одной группы быстрой замены (MK1 → MK2) получают один размер; ранги HeroTurretRedux
-- создаются позже из этих прототипов. Радары и дробовая турель не меняются.
for _, prototype_type in ipairs({ "ammo-turret", "electric-turret" }) do
	for name, turret in pairs(data.raw[prototype_type]) do
		local box = turret.collision_box
		local low = box and (box.left_top or box[1])
		local high = box and (box.right_bottom or box[2])
		if name:find("^w93%-") and low and high and (low.x or low[1]) == -1.2 and (low.y or low[2]) == -1.2
			and (high.x or high[1]) == 1.2 and (high.y or high[2]) == 1.2 then
			turret.collision_box = { { -1.05, -1.05 }, { 1.05, 1.05 } }
		end
	end
end

-- Лучевая турель MK2: разряд вокруг цели бил и замедлял свои стены, турели и игроков,
-- а 25 искр на каждый объект в радиусе давали основную нагрузку на обсчёт частиц.
local beam = data.raw.beam["w93-electric-beam"]
if beam then
	local function visit(node)
		if type(node) ~= "table" then
			return
		end
		if node.type == "area" then
			node.force = "not-same"
		elseif node.type == "create-particle" and node.particle_name == "pole-spark-particle" then
			node.repeat_count = 4
		end
		for _, value in pairs(node) do
			visit(value)
		end
	end
	beam.action = table.deepcopy(beam.action)
	visit(beam.action)
end

-- Осколочный снаряд: удар и осколки не задевают своих, как и сам снаряд (force_condition = "not-same").
local fragmentation = data.raw.projectile["w93-fragmentation-cannon-projectile"]
local pellet = data.raw.projectile["shotgun-pellet"]
if fragmentation and pellet then
	local own_pellet = table.deepcopy(pellet)
	own_pellet.name = "paranoidal-w93-fragmentation-pellet"
	own_pellet.force_condition = "not-same"
	own_pellet.hidden = true
	data:extend({ own_pellet })

	local function visit(node)
		if type(node) ~= "table" then
			return
		end
		if node.type == "area" then
			node.force = "not-same"
		elseif node.type == "projectile" and node.projectile == "shotgun-pellet" then
			node.projectile = own_pellet.name
		end
		for _, value in pairs(node) do
			visit(value)
		end
	end
	if fragmentation.action then fragmentation.action = table.deepcopy(fragmentation.action) end
	if fragmentation.final_action then fragmentation.final_action = table.deepcopy(fragmentation.final_action) end
	visit(fragmentation.action)
	visit(fragmentation.final_action)
end

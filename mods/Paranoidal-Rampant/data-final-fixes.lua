local vanillaBuildings = require("prototypes/buildings/UpdatesVanilla")
local immunityUpdates = require("prototypes/utils/UpdateImmunities")	


-- if settings.startup["rampantFixed--removeBloodParticles"].value then
    -- local explosions = data.raw["explosion"]

    -- for k,v in pairs(explosions) do
        -- if string.find(k, "blood") then
            -- v["created_effect"] = nil
        -- end
    -- end
-- end

--------- assign flying_layer to projectiles
local function table_contains(table, check)
  for k,v in pairs(table) do if v == check then return true end end
  return false
end

-- local collision_mask_util_extended = require("collision-mask-util-extended/data/collision-mask-util-extended")		
-- flying_layer = collision_mask_util_extended.get_make_named_collision_mask("flying-layer")

-- for _, prototype in pairs(data.raw.projectile) do	
	-- if prototype.collision_box then
		-- if not prototype.hit_collision_mask then
			-- prototype.hit_collision_mask = collision_mask_util_extended.get_default_hit_mask("projectile")
		-- else
			-- if not table_contains(prototype.hit_collision_mask, flying_layer) then
			  -- table.insert(prototype.hit_collision_mask, flying_layer)
			-- end		
		-- end
	-- end	
-- end

if settings.startup["rampantFixed--newEnemies"].value then
	if data.raw["damage-type"]["bob-plasma"] then
		immunityUpdates.setPlasmaImmunities()
	end	
	if data.raw["damage-type"]["bob-pierce"] then
		immunityUpdates.setPierceImmunities()
	end	
	immunityUpdates.setArmorLaserElectricImmunities()
	immunityUpdates.setResistanceToUnknownDamageTypes()	
end

if settings.startup["rampantFixed--fireSafety-flamethrower"].value then
    local flamethrowerStream = data.raw["stream"]["handheld-flamethrower-fire-stream"]
	flamethrowerStream.action[1].action_delivery.target_effects[1].sticker = "safe-fire-sticker-rampant"
	local action_delivery = flamethrowerStream.action[1].action_delivery 
	if action_delivery.target_effects[2] and (action_delivery.target_effects[2].type == "damage") and (action_delivery.target_effects[2].damage.type == "fire") then
		action_delivery.target_effects[2].damage.amount = (action_delivery.target_effects[2].damage.amount or 0) + 4
		action_delivery.target_effects[2].apply_damage_to_trees = true
	else	
		action_delivery.target_effects[#action_delivery.target_effects+1] = {
              type = "damage",
              damage = { amount = 6, type = "fire" },
              apply_damage_to_trees = true
	}
	end
	if flamethrowerStream.action[2] then
		table.remove(flamethrowerStream.action, 2)
	end	
	
	-- for i, action in pairs (flamethrowerStream.action)  do
		-- if action.action_delivery and action.action_delivery.target_effects then
			-- for u, target_effect in pairs (action.action_delivery.target_effects) do
				-- if target_effect.entity_name and (target_effect.entity_name == "fire-flame") then
					-- target_effect.type = "damage"
					-- target_effect.damage = { amount = 40, type = "fire" }
					-- target_effect.apply_damage_to_trees = true
					-- target_effect.entity_name = nil	--"safe-fire-flame-rampant"					
				-- end
			-- end
		-- end
	-- end
	
	
    local napalmStream = data.raw["stream"]["napalm-handheld-stream-rampant-arsenal"]
	if napalmStream then
		local flameFound = false
		for i, action in pairs (napalmStream.action)  do
			if action.action_delivery and action.action_delivery.target_effects then
				for u, target_effect in pairs (action.action_delivery.target_effects) do
					if target_effect.entity_name and (target_effect.entity_name == "fire-flame") then
						table.remove(action.action_delivery.target_effects, u)
						flameFound = true
					end	
				end	
			end			
		end
		if flameFound then
			for i, action in pairs (napalmStream.action)  do
				if action.action_delivery and action.action_delivery.target_effects then
					for u, target_effect in pairs (action.action_delivery.target_effects) do
						if (target_effect.type == "damage") and target_effect.damage and (target_effect.damage.type == "fire") then
							target_effect.damage.amount = (target_effect.damage.amount or 0) + 8
							target_effect.apply_damage_to_trees = true
						end
					end
				end			
			end
		end	
		local napalmSticker = data.raw["sticker"]["small-fire-sticker-rampant-arsenal"]
		if napalmSticker and napalmSticker.spread_fire_entity then	
			napalmSticker.spread_fire_entity = "safe-fire-flame-on-tree-rampant"
		end
	end
	
end

local function rebalanceFlamethrowerTurret()
    local raw = data.raw
    local turrets = raw["fluid-turret"]
    local turret = turrets and turrets["flamethrower-turret"]
    local attack = turret and turret.attack_parameters
    local ammoAction = attack and attack.ammo_type and attack.ammo_type.action
    local delivery = ammoAction and ammoAction.action_delivery
    if not (delivery and delivery.type == "stream") then return end

    local fire = raw.fire and raw.fire["fire-flame"]
    local stream = raw.stream and raw.stream["flamethrower-fire-stream"]
    local actions = stream and stream.action
    local impact = actions and actions[1] and actions[1].action_delivery
    local ground = actions and actions[2] and actions[2].action_delivery
    local damage = impact and impact.target_effects and impact.target_effects[2]
    local flame = ground and ground.target_effects and ground.target_effects[1]
    -- Skip the vanilla rebalance if a mod replaced or removed any of its inputs.
    if not (fire and damage and damage.type == "damage" and damage.damage and flame and flame.type == "create-fire") then return end

    local shortFire = table.deepcopy(fire)
    shortFire.name = "fire-flame-shortlife-rampant"
    shortFire.maximum_damage_multiplier = 7
    shortFire.damage_multiplier_increase_per_added_fuel = 3
    shortFire.damage_multiplier_decrease_per_tick = 0.01
    shortFire.lifetime_increase_by = 150
    shortFire.maximum_lifetime = 300
    shortFire.lifetime_increase_cooldown = 12

    local shortStream = table.deepcopy(stream)
    shortStream.name = "flamethrower-fire-stream2"
    shortStream.action[1].action_delivery.target_effects[2].damage.amount = 4
    shortStream.action[2].action_delivery.target_effects[1].entity_name = shortFire.name
    data:extend({shortFire, shortStream})

    attack.cooldown = 12
    attack.fluid_consumption = 0.6
    attack.gun_barrel_length = 0.6
    delivery.stream = shortStream.name
end

if settings.startup["rampantFixed--flamethrowerTurretsRebalance"].value then
    rebalanceFlamethrowerTurret()
end
	-- -- debug
	
	
    -- local biterTest = table.deepcopy(data.raw["unit"]["small-biter"])
	-- biterTest.max_health = 100000
	-- biterTest.name = "BiterTest"
	-- data:extend({biterTest})	
	-- ---------------

if settings.startup["rampantFixed--unitSpawnerBreath"].value then
    for _, unitSpawner in pairs(data.raw["unit-spawner"]) do
        if (string.find(unitSpawner.name, "hive") or string.find(unitSpawner.name, "biter") or
            string.find(unitSpawner.name, "spitter")) then
            if not unitSpawner.flags then
                unitSpawner.flags = {}
            end
            unitSpawner.flags[#unitSpawner.flags+1] = "breaths-air"
        end
    end
end


for k, unit in pairs(data.raw["unit"]) do
    if (string.find(k, "biter") or string.find(k, "spitter")) and unit.collision_box then
        if settings.startup["rampantFixed--enableSwarm"].value then
            unit.collision_box = {
                {unit.collision_box[1][1] * 0.20, unit.collision_box[1][2] * 0.20},
                {unit.collision_box[2][1] * 0.20, unit.collision_box[2][2] * 0.20}
            }
        end

        -- Other mods can opt their units out of attacks or provide extra AI flags.
        local ai = unit.ai_settings
        if not ai or ai.destroy_when_commands_fail ~= false or ai.allow_try_return_to_spawner ~= true then
            ai = ai and table.deepcopy(ai) or {}
            ai.destroy_when_commands_fail = false
            ai.allow_try_return_to_spawner = true
            unit.ai_settings = ai
        end
    end
end

if settings.startup["rampantFixed--enableShrinkNestsAndWorms"].value then
    for k, unit in pairs(data.raw["unit-spawner"]) do
        if (string.find(k, "biter") or string.find(k, "spitter") or string.find(k, "hive")) and unit.collision_box then
			local minDxDy = math.min(unit.collision_box[2][1] - unit.collision_box[1][1], unit.collision_box[2][2] - unit.collision_box[1][2]) 
			if minDxDy >= 3 then
				local k = minDxDy * 0.5 / 3
				if k > 1 then
					unit.collision_box = {
						{unit.collision_box[1][1] * 0.50, unit.collision_box[1][2] * 0.50},
						{unit.collision_box[2][1] * 0.50, unit.collision_box[2][2] * 0.50}
					}
				elseif k > 0 then
					unit.collision_box = {
						{math.ceil(unit.collision_box[1][1] * 5 / k) / 10, math.ceil(unit.collision_box[1][2] * 5 / k) / 10},
						{math.ceil(unit.collision_box[2][1] * 5 / k) / 10, math.ceil(unit.collision_box[2][2] * 5 / k) / 10}
					}					
				end	
			-- else
				-- local k = 1 - (0.5 * minDxDy / 3)
				-- unit.collision_box = {
					-- {unit.collision_box[1][1] * k, unit.collision_box[1][2] * k},
					-- {unit.collision_box[2][1] * k, unit.collision_box[2][2] * k}
				-- }				
			end
			
        end
    end

    for k, unit in pairs(data.raw["turret"]) do
        if string.find(k, "worm") and unit.collision_box then
            unit.collision_box = {
                {unit.collision_box[1][1] * 0.70, unit.collision_box[1][2] * 0.70},
                {unit.collision_box[2][1] * 0.70, unit.collision_box[2][2] * 0.70}
            }
        end
    end
end

if settings.startup["rampantFixed--enableFadeTime"].value then
    for k, corpse in pairs(data.raw["corpse"]) do
        if (string.find(k, "biter") or string.find(k, "spitter") or string.find(k, "hive") or
            string.find(k, "worm") or string.find(k, "spawner")) then
			if string.sub(k, 1, 13) == "spawner-spawn" then 
				corpse.time_before_removed = 60
			else
				corpse.time_before_removed = settings.startup["rampantFixed--unitAndSpawnerFadeTime"].value * 60
			end
		end	
    end
end

if data.raw["item"]["kr-biomass"] then
    for k, corpse in pairs(data.raw["corpse"]) do
        if (string.find(k, "spawner") or string.find(k, "hive")) and string.find(k, "rampant") then
			if (string.sub(k, 1, 13) == "spawner-spawn") or (string.sub(k, 1, 15) == "spawner-spitter") or (string.find(k, "worm")) then 
			else
				corpse.minable = {
					  mining_time = 1,
					  results = { { type = "item", name = "kr-biomass", amount_min = 1, amount_max = 5 } },
					}
				corpse.selectable_in_game = true	
			end
		end		
	end
end

if settings.startup["rampantFixed--addWallResistanceAcid"].value then
    vanillaBuildings.addWallResistance()
end

-- Paranoidal: super-hives (libs/SuperHives.lua) also drop Bob artifacts: small ones by the tier and a chance of a big
-- one of each of the six colours (the colours of the champions). Here because the Bob items may load after this mod
do
    local items = data.raw["item"]
    local colours = {"red", "orange", "yellow", "green", "blue", "purple"}
    local count = 0
    for name, spawner in pairs(data.raw["unit-spawner"]) do
        local tier = string.match(name, "%-super%-hive%-v%d+%-t(%d+)%-rampant$")
        if tier then
            tier = tonumber(tier)
            local loot = spawner.loot or {}
            if items["bob-alien-artifact"] then
                loot[#loot + 1] = {type = "item", name = "bob-alien-artifact", amount_min = 2 * tier, amount_max = 4 * tier, independent_probability = 1}
            end
            for _, colour in pairs(colours) do
                local item = "bob-alien-artifact-" .. colour
                if items[item] then
                    loot[#loot + 1] = {type = "item", name = item, amount_min = 1, amount_max = 1 + math.floor(tier / 3), independent_probability = 0.3}
                end
            end
            if #loot > 0 then
                spawner.loot = loot
            end
            count = count + 1
        end
    end
    log("Paranoidal-Rampant: super-hive prototypes: " .. count)
end

-- Paranoidal: unit prototypes of champions and hour bosses (last: copies take the final resistances)
require("prototypes/ChampionUnits")

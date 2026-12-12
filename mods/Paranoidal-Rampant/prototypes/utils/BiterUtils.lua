local biterFunctions = {}

local sounds = require("__base__.prototypes.entity.sounds")
local enemyAutoplace = require("__base__.prototypes.entity.enemy-autoplace-utils")
local unitSpawnerUtils = require("UnitSpawnerUtils")
local unitUtils = require("UnitUtils")
local wormUtils = require("WormUtils")
local particleUtils = require("ParticleUtils")


local spitter_alternative_attacking_animation_sequence = unitUtils.spitter_alternative_attacking_animation_sequence
local biter_water_reflection = unitUtils.biter_water_reflection
local spitter_water_reflection = unitUtils.spitter_water_reflection
local math3d = require "math3d"	-- + !КДА 2021.11
-- + !КДА 2021.11
local fireUtils = require("FireUtils")
fireUtils.makeAcidFireStream()	
-- - !КДА 2021.11
local makeDamagedParticle = particleUtils.makeDamagedParticle

local function makeSpitterCorpse(attributes)
    local name = attributes.name .. "-corpse-rampant"

    local corpse = {
        type = "corpse",
        name = name,
        icon = "__base__/graphics/icons/big-biter-corpse.png",
        icon_size = 64,
        icon_mipmaps = 4,
        selectable_in_game = false,
        selection_box = {{-1, -1}, {1, 1}},
        subgroup="corpses",
        order = "c[corpse]-b[spitter]-a[small]",
        flags = {"placeable-neutral", "placeable-off-grid", "building-direction-8-way", "not-on-map"},
    }

    corpse.animation = unitUtils.spitterdyinganimation(attributes.scale, attributes.tint, attributes.tint2 or attributes.tint)
    corpse.dying_speed = 0.04
    corpse.time_before_removed = 15 * 60 * 60
    corpse.direction_shuffle = { { 1, 2, 3, 16 }, { 4, 5, 6, 7 }, { 8, 9, 10, 11 }, { 12, 13, 14, 15 } }
    corpse.shuffle_directions_at_frame = 4
    corpse.final_render_layer = "lower-object-above-shadow"

    corpse.ground_patch_render_layer = "decals" -- "transport-belt-integration"
    corpse.ground_patch_fade_in_delay = 1 / 0.02 --  in ticks; 1/dying_speed to delay the animation until dying animation finishes
    corpse.ground_patch_fade_in_speed = 0.002
    corpse.ground_patch_fade_out_start = 50 * 60
    corpse.ground_patch_fade_out_duration = 20 * 60

    local a = 1
    local d = 0.9
    corpse.ground_patch =
        {
            sheet = util.sprite_load("__base__/graphics/entity/biter/blood-puddle-var-main",
				{
				flags = { "low-object" },
				variation_count = 4,
				scale = attributes.scale * 0.75,
				tint = attributes.tint2 or attributes.tint or {r = 0.6 * d * a, g = 0.1 * d * a, b = 0.6 * d * a, a = a},
				multiply_shift = attributes.scale,
				allow_forced_downscale = true,
				}
			)
        }

    data:extend(
        {
            corpse
    })
    return name
end

local function makeBiterCorpse(attributes)
    local name = attributes.name .. "-corpse-rampant"

    local corpse = {
        type = "corpse",
        name = name,
        icon = "__base__/graphics/icons/small-biter-corpse.png",
        icon_size = 64,
        icon_mipmaps = 4,
        selection_box = {{-0.8, -0.8}, {0.8, 0.8}},
        selectable_in_game = false,
        subgroup="corpses",
        order = "c[corpse]-a[biter]-a[small]",
        flags = {"placeable-neutral", "placeable-off-grid", "building-direction-8-way", "not-repairable", "not-on-map"}
    }

    corpse.animation = unitUtils.biterdieanimation(attributes.scale, attributes.tint, attributes.tint2 or attributes.tint, attributes.altBiter)
    corpse.dying_speed = 0.04
    corpse.time_before_removed = 15 * 60 * 60
    corpse.direction_shuffle = { { 1, 2, 3, 16 }, { 4, 5, 6, 7 }, { 8, 9, 10, 11 }, { 12, 13, 14, 15 } }
    corpse.shuffle_directions_at_frame = 7
    corpse.final_render_layer = "lower-object-above-shadow"

    corpse.ground_patch_render_layer = "decals" -- "transport-belt-integration"
    corpse.ground_patch_fade_in_delay = 1 / 0.02 --  in ticks; 1/dying_speed to delay the animation until dying animation finishes
    corpse.ground_patch_fade_in_speed = 0.002
    corpse.ground_patch_fade_out_start = 50 * 60
    corpse.ground_patch_fade_out_duration = 20 * 60

    local a = 1
    local d = 0.9
    corpse.ground_patch =
        {
           sheet = util.sprite_load("__base__/graphics/entity/biter/blood-puddle-var-main",
				{
				flags = { "low-object" },
				variation_count = 4,
				scale = attributes.scale * 0.75,
				tint = attributes.tint2 or attributes.tint or {r = 0.6 * d * a, g = 0.1 * d * a, b = 0.6 * d * a, a = a},
				multiply_shift = attributes.scale,
				allow_forced_downscale = true,
				}
			)
        }

    data:extend({
            corpse
    })
    return name
end

local function makeUnitSpawnerCorpse(attributes)
    local name = attributes.name .. "-corpse-rampant"
    data:extend({
            {
                type = "corpse",
                name = name,
				localised_name = {
					"",
					{"rampant.hiveCorpse"}
				},
                flags = {"placeable-neutral", "placeable-off-grid", "not-on-map"},
                icon = "__base__/graphics/icons/biter-spawner-corpse.png",
                icon_size = 64,
                icon_mipmaps = 4,
                collision_box = {{-2, -2}, {2, 2}},
                selection_box = {{-2, -2}, {2, 2}},
                selectable_in_game = false,
                dying_speed = 0.04,
                time_before_removed = 15 * 60 * 60,
                subgroup="corpses",
                order = "c[corpse]-c[spitter-spawner]",
                final_render_layer = "remnants",
                animation =
                    {
                        unitSpawnerUtils.spawner_die_animation(0, attributes.tint, attributes.scale, attributes.tint2),
                        unitSpawnerUtils.spawner_die_animation(1, attributes.tint, attributes.scale, attributes.tint2),
                        unitSpawnerUtils.spawner_die_animation(2, attributes.tint, attributes.scale, attributes.tint2),
                        unitSpawnerUtils.spawner_die_animation(3, attributes.tint, attributes.scale, attributes.tint2)
                    }
            }
    })
    return name
end

local function makeWormCorpse(attributes)
    local name = attributes.name .. "-corpse-rampant"
    data:extend({
            {
                type = "corpse",
                name = name,
                icon = "__base__/graphics/icons/medium-worm-corpse.png",
                icon_size = 64,
                icon_mipmaps = 4,
                selection_box = {{-0.8, -0.8}, {0.8, 0.8}},
                selectable_in_game = false,
                subgroup="corpses",
                order = "c[corpse]-c[worm]-b[medium]",
                flags = {"placeable-neutral", "placeable-off-grid", "building-direction-8-way", "not-repairable", "not-on-map"},
                dying_speed = 0.01,
                time_before_removed = 15 * 60 * 60,
                final_render_layer = "lower-object-above-shadow",
                animation = wormUtils.wormDieAnimation(attributes.scale, attributes.tint, attributes.tint2 or attributes.tint),
                ground_patch =
                    {
                        sheet = worm_integration(attributes.scale)
                    }
            }
    })
    return name
end

-- + !КДА 2021.11
function biterFunctions.addTrigger_effect(trigger, addTrigger)
	if not trigger then
		return {addTrigger}
	end
	if not (type(trigger)=="table") then
		return {addTrigger}	
	end
	if not addTrigger then
		return trigger		
	end
	
	local returnValue = {}
	if trigger["type"] then	-- this is not array of triggers, we need {trigger1, trigger2, trigger}
		returnValue = {trigger}
	else
		for i = 1, #trigger do
			returnValue[i] = trigger[i]
		end	
	end
	returnValue[#returnValue+1] = addTrigger
	return returnValue
end
-- - !КДА 2021.11

function setIcons(entityTable, attributes)
	local iconName
	if attributes.tier < 10 then
		iconName = "__Paranoidal-Rampant__/graphics/icons/signal/signal_"..attributes.tier..".png"
	else
		iconName = "__Paranoidal-Rampant__/graphics/icons/signal/signal_A.png"
	end
	entityTable.icons = {{icon = entityTable.icon, icon_size = entityTable.icon_size, tint = attributes.tint}}
	entityTable.icons[#entityTable.icons+1] = 
	  {
	    icon = iconName,
		tint = attributes.labelTint,
		scale = 0.25,
		icon_size = 64,
		shift = {5, -10}
	  }	
end

function biterFunctions.makeBiter(attributes)
    local resistances = {}
    for k,v in pairs(attributes.resistances) do
        v.type = k
        resistances[#resistances+1] = v
    end
    --    print(name .. " " .. biterAttributes.health)
	local collisionBoxRange = (attributes.collisionModifier or 1)
	if not (collisionBoxRange == 0) then
		collisionBoxRange = math.max(collisionBoxRange, 0.1)
	end
				
    local entity = {
        type = "unit",
        name = attributes.name .. "-rampant",
		localised_name = {
            "",
            {"rampant."..attributes.faction},
            {"rampant."..attributes.unitName},
            {"rampant.t"..attributes.tier}
        },
        icon = "__base__/graphics/icons/small-biter.png",
        icon_size = 64,
        icon_mipmaps = 4,
        flags = attributes.flags or {"placeable-player", "placeable-enemy", "placeable-off-grid", "not-repairable", "breaths-air"},
        max_health = attributes.health or 1,
        order = "b-b-a",
        subgroup="enemies",
        healing_per_tick = attributes.healing or 0,
        damaged_trigger_effect = attributes.damaged_trigger_effect,		
        water_reflection = biter_water_reflection(attributes.scale),
        resistances = resistances,
		light = attributes.light,
        collision_box = {
            {-0.4 * collisionBoxRange, -0.4 * collisionBoxRange},
            {0.4 * collisionBoxRange, 0.4 * collisionBoxRange}
        },
        selection_box = {
            {-0.7 * attributes.scale, -1.5 * attributes.scale},
            {0.7 * attributes.scale, 0.3 * attributes.scale}
        },
        sticker_box = {
            {-0.6 * attributes.scale, -0.8 * attributes.scale},
            {0.6 * attributes.scale, 0}
        },
        attack_parameters = attributes.attack,
        vision_distance = attributes.vision or 30,
        movement_speed = attributes.movement,
        loot = attributes.loot,
        spawning_time_modifier = attributes.spawningTimeModifer or nil,
        distance_per_frame = attributes.distancePerFrame or 0.1,
        absorptions_to_join_attack = {pollution = (attributes.pollutionToAttack or 200)},
        distraction_cooldown = attributes.distractionCooldown or 300,
        corpse = makeBiterCorpse(attributes),
--        dying_explosion = attributes.explosion,
        dying_trigger_effect = attributes.dyingEffect,
        enemy_map_color = ((not settings.startup["rampantFixed--oldRedEnemyMapColor"].value) and attributes.tint2) or nil,
        affected_by_tiles = false,
        dying_sound = sounds.biter_dying(0.3 + (0.05 * attributes.effectiveLevel)),
        working_sound =  sounds.biter_calls(0.2 + (0.05 * attributes.effectiveLevel)),
        running_sound_animation_positions = {2,},
        run_animation = unitUtils.biterrunanimation(attributes.scale, attributes.tint, attributes.tint2 or attributes.tint, attributes.altBiter),
        ai_settings = { destroy_when_commands_fail = false, allow_try_return_to_spawner = true }
    }
    if attributes.overkill_fraction then
        entity.overkill_fraction = attributes.overkill_fraction
    end
	if attributes.additionalFlags then
		for i = 1, #attributes.additionalFlags do
			entity.flags[#entity.flags+1] = attributes.additionalFlags[i]
		end
	end
    if attributes.collisionMask then
        entity.collision_mask = attributes.collisionMask
    end
	
	if not settings.startup["rampantFixed--removeBloodParticles"].value then
		entity.damaged_trigger_effect = biterFunctions.addTrigger_effect(entity.damaged_trigger_effect, makeDamagedParticle(attributes))
	end
	setIcons(entity, attributes)
    return entity
end

-- Flyers do not collide with walls, water, cliffs, buildings or units. They still have one layer of their own:
-- area triggers (explosions, fire, clouds) only affect entities whose collision mask matches theirs.
local FLYER_COLLISION_LAYER = "rampantFixed-flyer"

function biterFunctions.makeFlyer(attributes)
    if not data.raw["collision-layer"] or not data.raw["collision-layer"][FLYER_COLLISION_LAYER] then
        data:extend({{type = "collision-layer", name = FLYER_COLLISION_LAYER}})
    end

    local entity = biterFunctions.makeBiter(attributes)
    local size = unitUtils.flyerSizeFactor(attributes.scale)

    entity.icon = unitUtils.FLYER_ICON
    setIcons(entity, attributes)
    entity.collision_mask = {layers = {[FLYER_COLLISION_LAYER] = true}, not_colliding_with_itself = true}
    if settings.startup["rampantFixed--enableSwarm"].value then
        -- same footprint as Rampant biters after data-final-fixes
        entity.collision_box = {
            {entity.collision_box[1][1] * 0.20, entity.collision_box[1][2] * 0.20},
            {entity.collision_box[2][1] * 0.20, entity.collision_box[2][2] * 0.20}
        }
    end
    -- covers the body both in flight and while sitting
    entity.selection_box = {{-1.0 * size, -4.0 * size}, {1.0 * size, 0.5 * size}}
    entity.sticker_box = {{-0.8 * size, -2.5 * size}, {0.8 * size, -0.5 * size}}
    entity.render_layer = "air-object"
    entity.water_reflection = nil
    entity.running_sound_animation_positions = nil
    entity.distance_per_frame = unitUtils.flyerDistancePerFrame(entity.movement_speed)
    entity.alternative_attacking_frame_sequence = unitUtils.flyer_alternative_attacking_animation_sequence()
    entity.attack_parameters.warmup = unitUtils.FLYER_LANDING_TICKS

    local corpse = data.raw["corpse"][entity.corpse]
    corpse.icon = unitUtils.FLYER_ICON
    corpse.direction_shuffle = nil
    corpse.shuffle_directions_at_frame = nil
    corpse.dying_speed = 1 / 40
    corpse.ground_patch_fade_in_delay = 40
    if settings.startup["rampantFixed--enableFadeTime"].value then
        -- data-final-fixes only shortens corpses with biter/spitter in the name
        corpse.time_before_removed = settings.startup["rampantFixed--unitAndSpawnerFadeTime"].value * 60
    end

    return entity
end

function biterFunctions.makeSpitter(attributes)
    local resistances = {}
    for k,v in pairs(attributes.resistances) do
        v.type = k
        resistances[#resistances+1] = v
    end
    --    print(name .. " " .. biterAttributes.health)
    local entity = {
        type = "unit",
        name = attributes.name .. "-rampant",
		localised_name = {
            "",
            {"rampant."..attributes.faction},
            {"rampant."..attributes.unitName},
            {"rampant.t"..attributes.tier}
        },
        icon = "__base__/graphics/icons/small-spitter.png",
        icon_size = 64,
        icon_mipmaps = 4,
        flags = attributes.flags or {"placeable-player", "placeable-enemy", "placeable-off-grid", "not-repairable", "breaths-air"},
        max_health = attributes.health,
        order = "b-b-a",
        subgroup="enemies",
        healing_per_tick = attributes.healing,
        damaged_trigger_effect = attributes.damaged_trigger_effect,		
        resistances = resistances,
		light = attributes.light,
        collision_box = {{-0.4 * attributes.scale  * (attributes.collisionModifier or 1), -0.4 * attributes.scale  * (attributes.collisionModifier or 1)},
            {0.4 * attributes.scale  * (attributes.collisionModifier or 1), 0.4 * attributes.scale  * (attributes.collisionModifier or 1)}},
        selection_box = {{-0.7 * attributes.scale, -1.5 * attributes.scale},
            {0.7 * attributes.scale, 0.3 * attributes.scale}},
        sticker_box = {{-0.6 * attributes.scale, -0.8 * attributes.scale},
            {0.6 * attributes.scale, 0}},
        attack_parameters = attributes.attack,
        loot = attributes.loot,
        vision_distance = attributes.vision or 30,
        movement_speed = attributes.movement,
        spawning_time_modifier = attributes.spawningTimeModifer or nil,
        distance_per_frame = attributes.distancePerFrame or 0.1,
        absorptions_to_join_attack = {pollution = (attributes.pollutionToAttack or 200)},
        distraction_cooldown = attributes.distractionCooldown or 300,
        alternative_attacking_frame_sequence = spitter_alternative_attacking_animation_sequence(),
        corpse = makeSpitterCorpse(attributes),
--        dying_explosion = attributes.explosion,
        enemy_map_color = ((not settings.startup["rampantFixed--oldRedEnemyMapColor"].value) and attributes.tint2) or nil,
        dying_trigger_effect = attributes.dyingEffect,
        dying_sound =  sounds.spitter_dying(0.3 + (0.05 * attributes.effectiveLevel)),
        working_sound =  sounds.biter_calls(0.2 + (0.05 * attributes.effectiveLevel)),
        running_sound_animation_positions = {2,},
        water_reflection = spitter_water_reflection(attributes.scale),
        affected_by_tiles = false,
        run_animation = unitUtils.spitterrunanimation(attributes.scale, attributes.tint, attributes.tint2 or attributes.tint),
        ai_settings = { destroy_when_commands_fail = false, allow_try_return_to_spawner = true }
    }
	if attributes.additionalFlags then
		for i = 1, #attributes.additionalFlags do
			entity.flags[#entity.flags+1] = attributes.additionalFlags[i]
		end
	end
    if attributes.collisionMask then
        entity.collision_mask = attributes.collisionMask
    end
	if not settings.startup["rampantFixed--removeBloodParticles"].value then
		entity.damaged_trigger_effect = biterFunctions.addTrigger_effect(entity.damaged_trigger_effect, makeDamagedParticle(attributes))
	end
	setIcons(entity, attributes)
    return entity
end

function biterFunctions.makeUnitSpawner(attributes)
    local resistances = {}
    for k,v in pairs(attributes.resistances) do
        v.type = k
        resistances[#resistances+1] = v
    end
    -- print(attributes.name)
    local o = {
        type = "unit-spawner",
        name = attributes.name .. "-rampant",
		localised_name = {
            "",
            {"rampant."..attributes.faction},
            {"rampant."..attributes.unitName},
            {"rampant.t"..attributes.tier}
        },
        icon = "__base__/graphics/icons/biter-spawner.png",
        icon_size = 64,
        icon_mipmaps = 4,
        flags = {"placeable-player", "placeable-enemy", "not-repairable"},
        max_health = attributes.health,
        order="b-b-g",
        subgroup="enemies",
        loot = attributes.loot,
        resistances = resistances,
		light = attributes.light,
        working_sound =
            {
                sound =
                    {
                        {
                            filename = "__base__/sound/creatures/spawner.ogg",
                            volume = 0.2 + (0.05 * attributes.effectiveLevel)
                        }
                    },
                apparent_volume = 0.4 + (0.1 * attributes.effectiveLevel)
            },
        dying_sound =
            {
                {
                    filename = "__base__/sound/creatures/spawner-death-1.ogg",
                    volume = 0.4 + (0.05 * attributes.effectiveLevel)
                },
                {
                    filename = "__base__/sound/creatures/spawner-death-2.ogg",
                    volume = 0.4 + (0.05 * attributes.effectiveLevel)
                }
            },
        healing_per_tick = attributes.healing or 0.02,
		collision_box = {{-2.2 * attributes.scale, -2.2 * attributes.scale}, {2.2 * attributes.scale, 2.2 * attributes.scale}},
		map_generator_bounding_box = {{-3.7 * attributes.scale, -3.2 * attributes.scale}, {3.7 * attributes.scale, 3.2 * attributes.scale}},
		selection_box = {{-2.5 * attributes.scale, -2.5 * attributes.scale}, {2.5 * attributes.scale, 2.5 * attributes.scale}},
        -- in ticks per 1 pu
		absorptions_per_second = {pollution = {absolute = (attributes.pollutionAbsorptionAbs or 20), proportional = (attributes.pollutionAbsorptionPro or 0.01)}},
        corpse = makeUnitSpawnerCorpse(attributes),
        dying_explosion = attributes.explosion or "blood-explosion-huge",
        dying_trigger_effect = attributes.dyingEffect,
        max_count_of_owned_units = attributes.unitsOwned or 7,
        max_friends_around_to_spawn = attributes.unitsToSpawn or 5,
        enemy_map_color = ((not settings.startup["rampantFixed--oldRedEnemyMapColor"].value) and attributes.tint2) or nil,
		graphics_set =
		{
		  animations =
            {
                unitSpawnerUtils.spawner_idle_animation(0, attributes.tint, attributes.scale, attributes.tint2 or attributes.tint),
                unitSpawnerUtils.spawner_idle_animation(1, attributes.tint, attributes.scale, attributes.tint2 or attributes.tint),
                unitSpawnerUtils.spawner_idle_animation(2, attributes.tint, attributes.scale, attributes.tint2 or attributes.tint),
                unitSpawnerUtils.spawner_idle_animation(3, attributes.tint, attributes.scale, attributes.tint2 or attributes.tint)
			}
		},
        result_units = attributes.unitSet,
        -- With zero evolution the spawn rate is 6 seconds, with max evolution it is 2.5 seconds
        spawning_cooldown = attributes.spawningCooldown or ((attributes.spawningCooldownStart and attributes.spawningCooldownEnd) and {attributes.spawningCooldownStart, attributes.spawningCooldownEnd}) or {360, 150},
        spawning_radius = attributes.spawningRadius or 10,
        spawning_spacing = attributes.spawningSpacing or 3,
        max_spawn_shift = 0,
        max_richness_for_spawn_shift = 100,
        build_base_evolution_requirement = attributes.evolutionRequirement or 0.0,
        call_for_help_radius = attributes.helpRadius or 50,
        spawn_decorations_on_expansion = true,
        spawn_decoration =
            {
                {
                    decorative = "light-mud-decal",
                    spawn_min = 0,
                    spawn_max = 2,
                    spawn_min_radius = 2,
                    spawn_max_radius = 5,
                },
                {
                    decorative = "dark-mud-decal",
                    spawn_min = 0,
                    spawn_max = 3,
                    spawn_min_radius = 2,
                    spawn_max_radius = 6,
                },
                {
                    decorative = "enemy-decal",
                    spawn_min = 3,
                    spawn_max = 5,
                    spawn_min_radius = 2,
                    spawn_max_radius = 7,
                },
                {
                    decorative = "enemy-decal-transparent",
                    spawn_min = 4,
                    spawn_max = 20,
                    spawn_min_radius = 2,
                    spawn_max_radius = 14,
                    radius_curve = 0.9
                },
                {
                    decorative = "muddy-stump",
                    spawn_min = 2,
                    spawn_max = 5,
                    spawn_min_radius = 3,
                    spawn_max_radius = 6,
                },
                {
                    decorative = "red-croton",
                    spawn_min = 2,
                    spawn_max = 8,
                    spawn_min_radius = 3,
                    spawn_max_radius = 6,
                },
                {
                    decorative = "red-pita",
                    spawn_min = 1,
                    spawn_max = 5,
                    spawn_min_radius = 3,
                    spawn_max_radius = 6,
                },
                {
                    decorative = "lichen-decal",
                    spawn_min = 1,
                    spawn_max = 2,
                    spawn_min_radius = 2,
                    spawn_max_radius = 7
                }
            }
    }
	if attributes.captured_spawner_entity then
		o.captured_spawner_entity = attributes.captured_spawner_entity	
	end
	if attributes.additionalFlags then
		for i = 1, #attributes.additionalFlags do
			o.flags[#o.flags+1] = attributes.additionalFlags[i]
		end
	end
    if attributes.autoplace then
        o.autoplace = enemyAutoplace.enemy_spawner_autoplace(attributes.autoplace)
    end

	local iconName
	if attributes.tier < 10 then
		iconName = "__base__/graphics/icons/signal/signal_"..attributes.tier..".png"
	else
		iconName = "__base__/graphics/icons/signal/signal_A.png"
	end
	o.icons = {{icon = o.icon, icon_size = o.icon_size, tint = attributes.tint}}
	o.icons[#o.icons+1] = 
	  {
	    icon = iconName,
		tint = attributes.tint2,
		scale = 0.25,
		icon_size = 64,
		shift = {5, -10}
	  }	
	setIcons(o, attributes)
	-- Paranoidal: the four nest kinds of a faction shared one picture. In the entity lists (turret priority targets) the
	-- spitter nest shows the vanilla spitter nest, a hive one star and a super-hive two stars in the lower left corner.
	local kind = attributes.unitName
	if kind == "spitter-spawner" then
		o.icon = "__base__/graphics/icons/spitter-spawner.png"
		o.icons[1].icon = o.icon
	elseif (kind == "hive") or (kind == "super-hive") then
		for i = 1, ((kind == "hive") and 1 or 2) do
			o.icons[#o.icons + 1] = {icon = "__base__/graphics/icons/signal/signal-star.png", icon_size = 64,
				scale = 0.18, shift = {-10 + (i - 1) * 9, 10}}
		end
	end
    return o
end

function biterFunctions.makeWorm(attributes)
    local resistances = {}
    for k,v in pairs(attributes.resistances) do
        v.type = k
        resistances[#resistances+1] = v
    end
	-- if attributes.clusterAttack then
		-- error(serpent.dump(attributes.attack))
	-- end	
    --    print(name .. " " .. attributes.health)
    local o = {
        type = "turret",
        name = attributes.name .. "-rampant",
		localised_name = {
            "",
            {"rampant."..attributes.faction},
            {"rampant."..attributes.unitName},
            {"rampant.t"..attributes.tier}
        },
        icon = "__base__/graphics/icons/medium-worm.png",
        icon_size = 64, icon_mipmaps = 4,
        flags = attributes.flags or {"placeable-player", "placeable-enemy", "not-repairable", "not-repairable", "breaths-air"},
        order="b-b-e",
        subgroup="enemies",
        max_health = attributes.health,
        loot = attributes.loot,
        -- shooting_cursor_size = 3.5 * attributes.scale,
        resistances = resistances,
		light = attributes.light,
        healing_per_tick = attributes.healing or 0.01,
        collision_box = {{-1.1 * attributes.scale, -1.0 * attributes.scale}, {1.1 * attributes.scale, 1.0 * attributes.scale}},
        selection_box = {{-1.1 * attributes.scale, -1.0 * attributes.scale}, {1.1 * attributes.scale, 1.0 * attributes.scale}},
        shooting_cursor_size = attributes.cursorSize or 3,
        rotation_speed = attributes.rotationSpeed or 1,
        corpse = makeWormCorpse(attributes),
        dying_explosion = attributes.explosion or "blood-explosion-big",
        dying_trigger_effect = attributes.dyingEffect,
        inventory_size = attributes.inventorySize,
        dying_sound = sounds.worm_dying(0.3 + (0.05 * attributes.effectiveLevel)),
		graphics_set = {},
		folded_speed = 0.01,
        folded_speed_secondary = 0.024,
        folded_animation = wormUtils.wormFoldedAnimation(attributes.scale, attributes.tint, attributes.tint2 or attributes.tint),
        preparing_speed = attributes.preparingSpeed or 0.024,
        preparing_animation = wormUtils.wormPreparingAnimation(attributes.scale, attributes.tint, "forward", attributes.tint2 or attributes.tint),
        preparing_sound = sounds.worm_standup(0.4 + (0.05 * attributes.effectiveLevel)),
        prepared_speed = 1,		-- 0.024
--        prepared_speed_secondary = 0.012,		--0.012,
        prepared_animation = wormUtils.wormPreparedAnimation(attributes.scale, attributes.tint, attributes.tint2 or attributes.tint),
        prepared_sound = sounds.worm_breath(0.2 + (0.05 * attributes.effectiveLevel)),
        -- prepared_alternative_speed = 0.5,	--0.014,
        -- prepared_alternative_speed_secondary = 0.5,	--0.010,
        -- prepared_alternative_chance = 0.2,
        -- prepared_alternative_animation = wormUtils.wormPreparedAlternativeAnimation(attributes.scale, attributes.tint, attributes.tint2 or attributes.tint),
        -- prepared_alternative_sound = sounds.worm_roar_alternative(0.2 + (0.05 * attributes.effectiveLevel)),


        starting_attack_speed = 0.1,	--0.034,
        starting_attack_animation = wormUtils.wormStartAttackAnimation(attributes.scale, attributes.tint, attributes.tint2 or attributes.tint),
        starting_attack_sound = sounds.worm_roars(0.2 + (0.05 * attributes.effectiveLevel)),
        ending_attack_speed = 0.1,	--0.016,
        ending_attack_animation = wormUtils.wormEndAttackAnimation(attributes.scale, attributes.tint, attributes.tint2 or attributes.tint),
        folding_speed = 0.1,		--attributes.foldingSpeed or 0.015,
        folding_animation =  wormUtils.wormPreparingAnimation(attributes.scale, attributes.tint, "backward", attributes.tint2 or attributes.tint),
        folding_sound = sounds.worm_fold (0.4 + (0.05 * attributes.effectiveLevel)),
        prepare_range = attributes.prepareRange or (attributes.range and (attributes.range+7)) or 30,	-- + !КДА 2021.11 and (attributes.range+7))
        integration = worm_integration(attributes.scale),
        attack_parameters = attributes.attack,
        secondary_animation = true,
        enemy_map_color = ((not settings.startup["rampantFixed--oldRedEnemyMapColor"].value) and attributes.tint2) or nil,
        random_animation_offset = true,
        attack_from_start_frame = true,

        allow_turning_when_starting_attack = true,
        build_base_evolution_requirement = attributes.evolutionRequirement or 0.0,
        call_for_help_radius = attributes.helpRadius or 60,
        spawn_decorations_on_expansion = true,
        spawn_decoration =
            {
                {
                    decorative = "worms-decal",
                    spawn_min = 1,
                    spawn_max = 3,
                    spawn_min_radius = 1,
                    spawn_max_radius = 5
                },
                {
                    decorative = "shroom-decal",
                    spawn_min = 1,
                    spawn_max = 2,
                    spawn_min_radius = 1,
                    spawn_max_radius = 2
                },
                {
                    decorative = "enemy-decal",
                    spawn_min = 1,
                    spawn_max = 4,
                    spawn_min_radius = 1,
                    spawn_max_radius = 4,
                },
                {
                    decorative = "enemy-decal-transparent",
                    spawn_min = 3,
                    spawn_max = 5,
                    spawn_min_radius = 1,
                    spawn_max_radius = 4,
                },
            }
    }

	if attributes.additionalFlags then
		for i = 1, #attributes.additionalFlags do
			o.flags[#o.flags+1] = attributes.additionalFlags[i]
		end
	end
    if attributes.autoplace then
        o.autoplace = enemyAutoplace.enemy_worm_autoplace(attributes.autoplace)
    end
	
	setIcons(o, attributes)
	
	
	-- local iconName
	-- if attributes.tier < 10 then
		-- iconName = "__base__/graphics/icons/signal/signal_"..attributes.tier..".png"
	-- else
		-- iconName = "__base__/graphics/icons/signal/signal_A.png"
	-- end
	-- o.icons = {{icon = o.icon, icon_size = o.icon_size, tint = attributes.tint}}
	-- o.icons[#o.icons+1] = 
	  -- {
	    -- icon = iconName,
		-- tint = attributes.tint2,
		-- scale = 0.25,
		-- icon_size = 64,
		-- shift = {5, -10}
	  -- }	

    return o

end

function biterFunctions.createSuicideAttack(attributes, blastWave, animation)
    local o = {
        type = "projectile",
        range = 2,
        cooldown = attributes.cooldown or 35,
        range_mode = "bounding-box-to-bounding-box",
        ammo_category = "melee",
        ammo_type = {
            category = "biological"
        },
        sound = sounds.biter_roars(0.3 + (attributes.effectiveLevel * 0.05)),
        animation = animation
    }

    if attributes.nuclear then
		o.range = 5	-- + !КДА
        o.ammo_type.action = {
            type = "direct",
            action_delivery =
                {
                     type = "instant",
                    target_effects = {
						{
							type = "damage",
							show_in_tooltip = true,
							affects_target = true,
							damage = {amount = attributes.damage, type = "explosion"}
						}
					},
					source_effects = {
						{
							type = "damage",
							affects_target = true,
							show_in_tooltip = false,
							damage = {amount = attributes.healthDamage or 5, type = "explosion"}
						},
					-- },
                    -- target_effects =
                        -- {
                            {
                                type = "set-tile",
                                tile_name = "nuclear-ground",
                                radius = attributes.radius * 0.25,
                                apply_projection = true,
                                tile_collision_mask = {layers={water_tile = true}},
                            },
                            {
                                type = "destroy-cliffs",
                                radius = attributes.radius * 0.18,
                                explosion = "explosion"
                            },
                            {
                                type = "create-entity",
                                entity_name = "nuke-explosion"
                            },
                            {
                                type = "camera-effect",
                                effect = "screen-burn",
                                duration = 60,
                                ease_in_duration = 5,
                                ease_out_duration = 60,
                                delay = 0,
                                strength = 6,
                                full_strength_max_distance = 200,
                                max_distance = 800
                            },
                            {
                                type = "play-sound",
                                sound = sounds.nuclear_explosion(0.9),
                                play_on_target_position = false,
                                -- min_distance = 200,
                                max_distance = 1000,
                                -- volume_modifier = 1,
                                audible_distance_modifier = 3
                            },
                            {
                                type = "play-sound",
                                sound = sounds.nuclear_explosion_aftershock(0.4),
                                play_on_target_position = false,
                                -- min_distance = 200,
                                max_distance = 1000,
                                -- volume_modifier = 1,
                                audible_distance_modifier = 3
                            },
                            -- {
                                -- type = "damage",
								-- show_in_tooltip = true,
								-- affects_target = true,
                                -- damage = {amount = attributes.damage, type = "explosion"}
                            -- },
                            {
                                type = "create-entity",
                                entity_name = "huge-scorchmark",
                                check_buildability = true,
                            },
                            {
                                type = "invoke-tile-trigger",
                                repeat_count = 1,
                            },
                            {
                                type = "destroy-decoratives",
                                include_soft_decoratives = true, -- soft decoratives are decoratives with grows_through_rail_path = true
                                include_decals = true,
                                invoke_decorative_trigger = true,
                                decoratives_with_trigger_only = false, -- if true, destroys only decoratives that have trigger_effect set
                                radius = attributes.radius * 0.35 -- large radius for demostrative purposes
                            },
                            {
                                type = "create-decorative",
                                decorative = "nuclear-ground-patch",
                                spawn_min_radius = attributes.radius * 0.1,
                                spawn_max_radius = attributes.radius * 0.12,
                                spawn_min = 30,
                                spawn_max = 40,
                                apply_projection = true,
                                spread_evenly = true
                            },
                            {
                                type = "nested-result",
								show_in_tooltip = true,
								affects_target = true,
                                action =
                                    {
                                        type = "area",
                                        target_entities = false,
										show_in_tooltip = true,
                                        trigger_from_target = true,
                                        repeat_count = 100,
                                        radius = attributes.radius * 0.30,
                                        action_delivery =
                                            {
                                                type = "projectile",
                                                projectile = "atomic-bomb-ground-zero-projectile",
                                                starting_speed = 0.6 * 0.8,
                                                starting_speed_deviation = nuke_shockwave_starting_speed_deviation,
                                            }
                                    }
                            },
                            {
                                type = "nested-result",
								show_in_tooltip = true,
								affects_target = true,
                                action =
                                    {
                                        type = "area",
                                        target_entities = false,
                                        trigger_from_target = true,
                                        repeat_count = 100,
                                        radius = attributes.radius,
                                        action_delivery =
                                            {
                                                type = "projectile",
                                                projectile = "atomic-bomb-wave",
                                                starting_speed = 0.5 * 0.7,
                                                starting_speed_deviation = nuke_shockwave_starting_speed_deviation,
                                            }
                                    }
                            },
                            {
                                type = "nested-result",
                                action =
                                    {
                                        type = "area",
                                        show_in_tooltip = false,
                                        target_entities = false,
                                        trigger_from_target = true,
                                        repeat_count = 100,
                                        radius = attributes.radius * 0.75,
                                        action_delivery =
                                            {
                                                type = "projectile",
                                                projectile = "atomic-bomb-wave-spawns-cluster-nuke-explosion",
                                                starting_speed = 0.5 * 0.7,
                                                starting_speed_deviation = nuke_shockwave_starting_speed_deviation,
                                            }
                                    }
                            },
                            {
                                type = "nested-result",
                                action =
                                    {
                                        type = "area",
                                        show_in_tooltip = false,
                                        target_entities = false,
                                        trigger_from_target = true,
                                        repeat_count = 50,
                                        radius = attributes.radius * 0.07,
                                        action_delivery =
                                            {
                                                type = "projectile",
                                                projectile = "atomic-bomb-wave-spawns-fire-smoke-explosion",
                                                starting_speed = 0.5 * 0.65,
                                                starting_speed_deviation = nuke_shockwave_starting_speed_deviation,
                                            }
                                    }
                            },
                            {
                                type = "nested-result",
                                action =
                                    {
                                        type = "area",
                                        show_in_tooltip = false,
                                        target_entities = false,
                                        trigger_from_target = true,
                                        repeat_count = 100,
                                        radius = attributes.radius * 0.07,
                                        action_delivery =
                                            {
                                                type = "projectile",
                                                projectile = "atomic-bomb-wave-spawns-nuke-shockwave-explosion",
                                                starting_speed = 0.5 * 0.65,
                                                starting_speed_deviation = nuke_shockwave_starting_speed_deviation,
                                            }
                                    }
                            },
                            {
                                type = "nested-result",
                                action =
                                    {
                                        type = "area",
                                        show_in_tooltip = false,
                                        target_entities = false,
                                        trigger_from_target = true,
                                        repeat_count = 100,
                                        radius = attributes.radius * 0.85,
                                        action_delivery =
                                            {
                                                type = "projectile",
                                                projectile = "atomic-bomb-wave-spawns-nuclear-smoke",
                                                starting_speed = 0.5 * 0.65,
                                                starting_speed_deviation = nuke_shockwave_starting_speed_deviation,
                                            }
                                    }
                            },
                            {
                                type = "nested-result",
                                action =
                                    {
                                        type = "area",
                                        show_in_tooltip = false,
                                        target_entities = false,
                                        trigger_from_target = true,
                                        repeat_count = 10,
                                        radius = attributes.radius * 0.18,
                                        action_delivery =
                                            {
                                                type = "instant",
                                                target_effects =
                                                    {
                                                        {
                                                            type = "create-entity",
                                                            entity_name = "nuclear-smouldering-smoke-source",
                                                            tile_collision_mask = {layers={water_tile = true}}
                                                        }
                                                    }
                                            }
                                    }
                            }
                        }
                }
        }
    else
        o.ammo_type.action = {
            type = "direct",
            action_delivery = {
                type = "instant",
                source_effects = {
                    {
                        type = "damage",
                        affects_target = true,
                        show_in_tooltip = false,
                        damage = {amount =attributes.healthDamage or 5, type = "explosion"}
                    }
                },
                target_effects = {
                    {
                        type = "create-entity",
                        entity_name = attributes.attackExplosion
                    },
                    {
                        type = "nested-result",
                        action = {
                            type = "area",
                            radius = attributes.radius,
							repeat_count =  attributes.explosionCount or 1,
							force = "not-same", 
                            action_delivery = {
                                type = "instant",
                                target_effects = {
                                    {
                                        type = "damage",
                                        damage = {
                                            amount = attributes.damage,
                                            type = attributes.damageType or "explosion"
                                        }
                                    },
                                }
                            }
                        }
                    },
                    {
                        type = "create-entity",
                        entity_name = attributes.attackScorchmark or "small-scorchmark",
                        check_buildability = true
                    }
                }

            },
        }

    end
    return o
end

-- + !КДА 2021.11
function biterFunctions.makeflamerAtack(range, damage, animation)
    local attack_parameters =
    {
      type = "stream",
      cooldown = 20,
      range = range,
      min_range = 1,

      turn_range = 1,	-- 1.0 / 3.0
      fire_penalty = 15,
	  damage_modifier = damage*0.04,	

      gun_barrel_length = 0.4,

	  animation = animation,
	  ammo_category = "biological",
      ammo_type =
      {
        action =
        {
          type = "direct",
          action_delivery = 	--flamesteam(damage)
         {
            type = "stream",
            stream = "acidFire-stream-rampant",
           source_offset = {0.15, -0.5}
          }
        }
      },

     cyclic_sound =
      {
        begin_sound = sound_variations("__base__/sound/fight/flamethrower-turret-start", 3, 0.5),
        middle_sound = sound_variations("__base__/sound/fight/flamethrower-turret-mid", 3, 0.5),
        end_sound = sound_variations("__base__/sound/fight/flamethrower-turret-end", 3, 0.5)
      }
    } 
	return attack_parameters
end
-- + !КДА 2021.11

-- + !КДА 2021.12
function biterFunctions.makeMeleePoisonCloud(range, tier, animation)
    local attack_parameters =
    {
        type = "projectile",
        range = range,
        cooldown = 30,
        range_mode = "bounding-box-to-bounding-box",
        ammo_category = "melee",
        ammo_type = {
			action =
			{
			  {
				type = "direct",
				action_delivery =
				{
				  type = "instant",
				  target_effects =
				  {
					{
					  type = "create-smoke",
					  show_in_tooltip = true,
					  entity_name = "poison-cloud-Dmg-Heal"..tier.."-cloud-rampant",
					  initial_height = 0
					}
				  }
				}
			  }
			},
			
         },
        animation = animation
	}
	return attack_parameters
end
-- + !КДА 2021.11

local function hasArtifacts()
    local a = settings.startup["bobmods-enemies-enableartifacts"]
    local b = settings.startup["NE_Alien_Artifacts"]
    local d = settings.startup["NE_Bio_Ammo_Damage"]
    return data.raw.item["bob-alien-artifact"] and ((a and a.value) or (b and b.value) or (d and d.value))
end

function biterFunctions.makeWormAlienLootTable(name)
    local biterLoot
    local artifacts = hasArtifacts()
    local c = settings.startup["bobmods-enemies-enablenewartifacts"]
    local newArtifacts = c and c.value

    if newArtifacts and name then
		local itemname = "bob-alien-artifact-" .. name
		if data.raw["item"][itemname] then
			biterLoot = {
				[1] = {  type = "item", name = itemname,  amount_min = 1,  amount_max = 1,  independent_probability = 0.5 },
				[2] = {  type = "item", name = itemname,  amount_min = 1,  amount_max = 2,  independent_probability = 0.5 },
				[3] = {  type = "item", name = itemname,  amount_min = 1,  amount_max = 3,  independent_probability = 0.5 },
				[4] = {  type = "item", name = itemname,  amount_min = 2,  amount_max = 3,  independent_probability = 0.5 },
				[5] = {  type = "item", name = itemname,  amount_min = 2,  amount_max = 3,  independent_probability = 0.5 },
				[6] = {  type = "item", name = itemname,  amount_min = 2,  amount_max = 3,  independent_probability = 0.5 },
				[7] = {  type = "item", name = itemname,  amount_min = 2,  amount_max = 4,  independent_probability = 0.75 },
				[8] = {  type = "item", name = itemname,  amount_min = 2,  amount_max = 4,  independent_probability = 0.75 },
				[9] = {  type = "item", name = itemname,  amount_min = 2,  amount_max = 4,  independent_probability = 0.75 },
				[10] = {  type = "item", name = itemname,  amount_min = 2,  amount_max = 4,  independent_probability = 0.75 }
			}
		end	
    elseif artifacts then
		local itemname = "bob-alien-artifact"
        biterLoot = {
            [1] = {  type = "item", name = itemname,  amount_min = 1,  amount_max = 1,  independent_probability = 0.5 },
            [2] = {  type = "item", name = itemname,  amount_min = 1,  amount_max = 2,  independent_probability = 0.5 },
            [3] = {  type = "item", name = itemname,  amount_min = 1,  amount_max = 3,  independent_probability = 0.5 },
            [4] = {  type = "item", name = itemname,  amount_min = 2,  amount_max = 3,  independent_probability = 0.5 },
            [5] = {  type = "item", name = itemname,  amount_min = 2,  amount_max = 3,  independent_probability = 0.5 },
            [6] = {  type = "item", name = itemname,  amount_min = 2,  amount_max = 3,  independent_probability = 0.5 },
            [7] = {  type = "item", name = itemname,  amount_min = 2,  amount_max = 4,  independent_probability = 0.75 },
            [8] = {  type = "item", name = itemname,  amount_min = 2,  amount_max = 4,  independent_probability = 0.75 },
            [9] = {  type = "item", name = itemname,  amount_min = 2,  amount_max = 4,  independent_probability = 0.75 },
            [10] = {  type = "item", name = itemname,  amount_min = 3,  amount_max = 4,  independent_probability = 0.75 }
        }
    end

    return biterLoot
end

function biterFunctions.makeSpawnerAlienLootTable(name)
    local biterLoot
    local artifacts = hasArtifacts()
    local c = settings.startup["bobmods-enemies-enablenewartifacts"]
    local newArtifacts = c and c.value

    if newArtifacts and name then
		local itemname = "bob-alien-artifact-" .. name
		if data.raw["item"][itemname] then
        biterLoot = {
            [1] = {  type = "item", name = itemname,  amount_min = 1,  amount_max = 1,  independent_probability = 0.5 },
            [2] = {  type = "item", name = itemname,  amount_min = 1,  amount_max = 2,  independent_probability = 0.5 },
            [3] = {  type = "item", name = itemname,  amount_min = 1,  amount_max = 3,  independent_probability = 0.5 },
            [4] = {  type = "item", name = itemname,  amount_min = 2,  amount_max = 4,  independent_probability = 0.5 },
            [5] = {  type = "item", name = itemname,  amount_min = 2,  amount_max = 5,  independent_probability = 0.5 },
            [6] = {  type = "item", name = itemname,  amount_min = 2,  amount_max = 5,  independent_probability = 0.5 },
            [7] = {  type = "item", name = itemname,  amount_min = 2,  amount_max = 6,  independent_probability = 0.75 },
            [8] = {  type = "item", name = itemname,  amount_min = 2,  amount_max = 6,  independent_probability = 0.75 },
            [9] = {  type = "item", name = itemname,  amount_min = 3,  amount_max = 7,  independent_probability = 0.75 },
            [10] = {  type = "item", name = itemname,  amount_min = 3,  amount_max = 7,  independent_probability = 0.75 }
        }
		end
    elseif artifacts then
		local itemname = "bob-alien-artifact"
        biterLoot = {
            [1] = {  type = "item", name = itemname,  amount_min = 1,  amount_max = 1,  independent_probability = 0.5 },
            [2] = {  type = "item", name = itemname,  amount_min = 1,  amount_max = 2,  independent_probability = 0.5 },
            [3] = {  type = "item", name = itemname,  amount_min = 1,  amount_max = 3,  independent_probability = 0.5 },
            [4] = {  type = "item", name = itemname,  amount_min = 2,  amount_max = 4,  independent_probability = 0.5 },
            [5] = {  type = "item", name = itemname,  amount_min = 2,  amount_max = 5,  independent_probability = 0.5 },
            [6] = {  type = "item", name = itemname,  amount_min = 1,  amount_max = 3,  independent_probability = 0.5 },
            [7] = {  type = "item", name = itemname,  amount_min = 2,  amount_max = 5,  independent_probability = 0.75 },
            [8] = {  type = "item", name = itemname,  amount_min = 3,  amount_max = 6,  independent_probability = 0.75 },
            [9] = {  type = "item", name = itemname,  amount_min = 3,  amount_max = 6,  independent_probability = 0.75 },
            [10] = {  type = "item", name = itemname,  amount_min = 3,  amount_max = 7,  independent_probability = 0.75 }
        }
    end

    return biterLoot
end

function biterFunctions.makeUnitAlienLootTable(name)
    local biterLoot
    local a = settings.startup["bobmods-enemies-enableartifacts"]
    local b = settings.startup["NE_Alien_Artifacts"]
    local artifacts = (a and a.value) or (b and b.value)
    local c = settings.startup["bobmods-enemies-enablesmallartifacts"]
    local smallArtifacts = (c and c.value) or (b and b.value)
    local d = settings.startup["bobmods-enemies-enablenewartifacts"]
    local newArtifacts = d and d.value

    if (c and c.value) and newArtifacts and name then
		local itemname = "bob-small-alien-artifact-" .. name
		if data.raw["item"][itemname] then
        biterLoot = {
            [1] = {  type = "item", name = itemname,  amount_min = 1,  amount_max = 1,  independent_probability = 0.25 },
            [2] = {  type = "item", name = itemname,  amount_min = 1,  amount_max = 2,  independent_probability = 0.25 },
            [3] = {  type = "item", name = itemname,  amount_min = 1,  amount_max = 3,  independent_probability = 0.25 },
            [4] = {  type = "item", name = itemname,  amount_min = 2,  amount_max = 4,  independent_probability = 0.5 },
            [5] = {  type = "item", name = itemname,  amount_min = 2,  amount_max = 5,  independent_probability = 0.5 },
            [6] = {  type = "item", name = itemname,  amount_min = 2,  amount_max = 5,  independent_probability = 0.5 },
            [7] = {  type = "item", name = itemname,  amount_min = 2,  amount_max = 6,  independent_probability = 0.75 },
            [8] = {  type = "item", name = itemname,  amount_min = 2,  amount_max = 6,  independent_probability = 0.75 },
            [9] = {  type = "item", name = itemname,  amount_min = 3,  amount_max = 7,  independent_probability = 0.75 },
            [10] = {  type = "item", name = itemname,  amount_min = 3,  amount_max = 7,  independent_probability = 0.75 }
        }
		end
    elseif smallArtifacts and data.raw.item["bob-small-alien-artifact"] then
		local itemname = "bob-small-alien-artifact"
        biterLoot = {
            [1] = {  type = "item", name = itemname,  amount_min = 1,  amount_max = 1,  independent_probability = 0.25 },
            [2] = {  type = "item", name = itemname,  amount_min = 1,  amount_max = 2,  independent_probability = 0.25 },
            [3] = {  type = "item", name = itemname,  amount_min = 1,  amount_max = 3,  independent_probability = 0.25 },
            [4] = {  type = "item", name = itemname,  amount_min = 2,  amount_max = 4,  independent_probability = 0.5 },
            [5] = {  type = "item", name = itemname,  amount_min = 2,  amount_max = 5,  independent_probability = 0.5 },
            [6] = {  type = "item", name = itemname,  amount_min = 2,  amount_max = 5,  independent_probability = 0.5 },
            [7] = {  type = "item", name = itemname,  amount_min = 2,  amount_max = 6,  independent_probability = 0.75 },
            [8] = {  type = "item", name = itemname,  amount_min = 2,  amount_max = 6,  independent_probability = 0.75 },
            [9] = {  type = "item", name = itemname,  amount_min = 3,  amount_max = 7,  independent_probability = 0.75 },
            [10] = {  type = "item", name = itemname,  amount_min = 3,  amount_max = 7,  independent_probability = 0.75 }
        }
    elseif artifacts and data.raw.item["bob-alien-artifact"] then
		local itemname = "bob-alien-artifact"
        biterLoot = {
            [1] = nil,
            [2] = nil,
            [3] = nil,
            [4] = nil,
            [5] = nil,
            [6] = {  type = "item", name = itemname,  amount_min = 1,  amount_max = 3,  independent_probability = 0.5 },
            [7] = {  type = "item", name = itemname,  amount_min = 2,  amount_max = 5,  independent_probability = 0.75 },
            [8] = {  type = "item", name = itemname,  amount_min = 3,  amount_max = 6,  independent_probability = 0.75 },
            [9] = {  type = "item", name = itemname,  amount_min = 3,  amount_max = 6,  independent_probability = 0.75 },
            [10] = {  type = "item", name = itemname,  amount_min = 3,  amount_max = 7,  independent_probability = 0.75 }
        }
    end

    return biterLoot
end

-- Optional economy mods may omit products or use fractional multipliers.
-- Item counts are uint16; represent sub-unit drops by chance instead.
local function checkedLoot(lootTables)
    for _, tiers in pairs(lootTables) do
        for _, products in pairs(tiers) do
            for i = #products, 1, -1 do
                local p = products[i]
                if not data.raw.item[p.name] or p.amount_max <= 0 then
                    table.remove(products, i)
                else
                    if p.amount_max < 1 then
                        p.independent_probability = p.independent_probability * (p.amount_min + p.amount_max) * 0.5
                    end
                    p.amount_min = math.max(1, math.min(65535, math.floor(p.amount_min)))
                    p.amount_max = math.max(p.amount_min, math.min(65535, math.floor(p.amount_max)))
                end
            end
        end
    end
    return lootTables
end

------- SchallAlienLoot
function biterFunctions.makeSchallAlienLootTables()
    local lootTables = {}	
	if not (settings.startup["alienloot-artifact-drop"] and settings.startup["alienloot-loot-tier-multiplier"]
            and settings.startup["alienloot-artifact-amount-spawner"] and settings.startup["alienloot-richness"]) then
		return lootTables
	end	
	local artifactDrop = settings.startup["alienloot-artifact-drop"].value
	local tierMultiplier = settings.startup["alienloot-loot-tier-multiplier"].value
	local artifactAmountSpawner = settings.startup["alienloot-artifact-amount-spawner"].value
	local richness = settings.startup["alienloot-richness"].value
			
	local richness_Table = {
	["none"] = 0,
	["basic"] = 1,
	["low"] = 1.5,
	["medium"] = 2,
	["2×"] = 4,
	["4×"] = 8,
	}		
	local count_max = (richness_Table[richness] or 0)
	if count_max == 0 then
		return lootTables
	end
	
	local alienOre1 = "alien-ore-1"
	local alienOre2 = "alien-ore-2"
	local alienOre3 = "alien-ore-3"
	local alienArtifact = "alien-artifact"
	local tierMultipliers = {}
	for i = 1, 4 do
		tierMultipliers[i] = tierMultiplier^(i-1)
	end
	local artifact_table = {
	  ["off"]           = {spawner = false, worm = false, mover = false},
	  ["spawner"]       = {spawner = true,  worm = false, mover = false},
	  ["spawner-worm"]  = {spawner = true,  worm = true,  mover = false},
	  ["all"]           = {spawner = true,  worm = true,  mover = true },
	}
	
	if not artifact_table[artifactDrop] then return lootTables end
	if artifact_table[artifactDrop].mover then
        lootTables.biterLoot = {
            [1] = {{ type = "item", name = alienOre1,  amount_min = 1,  amount_max = count_max,  independent_probability = 0.5 }},
            [2] = {{ type = "item", name = alienOre1,  amount_min = 1,  amount_max = count_max,  independent_probability = 1}},
            [3] = {{ type = "item", name = alienOre1,  amount_min = 1,  amount_max = count_max,  independent_probability = 1}, 	{ type = "item", name = alienOre2,  amount_min = 1,  amount_max = count_max,  independent_probability = 0.25}},
            [4] = {{ type = "item", name = alienOre1,  amount_min = 1,  amount_max = count_max,  independent_probability = 1}, 	{ type = "item", name = alienOre2,  amount_min = 1,  amount_max = count_max,  independent_probability = 0.5}},
            [5] = {{ type = "item", name = alienOre1,  amount_min = 1,  amount_max = count_max,  independent_probability = 0.5}, { type = "item", name = alienOre2,  amount_min = 1,  amount_max = count_max,  independent_probability = 1}},
            [6] = {{ type = "item", name = alienOre2,  amount_min = 1,  amount_max = count_max,  independent_probability = 1}, 	{ type = "item", name = alienOre3,  amount_min = 1,  amount_max = count_max,  independent_probability = 0.25}},
            [7] = {{ type = "item", name = alienOre2,  amount_min = 1,  amount_max = count_max,  independent_probability = 0.5}, { type = "item", name = alienOre3,  amount_min = 1,  amount_max = count_max,  independent_probability = 0.5}},
            [8] = {{ type = "item", name = alienOre3,  amount_min = 1,  amount_max = count_max,  independent_probability = 1}, 	{ type = "item", name = alienArtifact,  amount_min = 1,  amount_max = count_max,  independent_probability = 0.25}},
            [9] = {{ type = "item", name = alienOre3,  amount_min = 1,  amount_max = count_max,  independent_probability = 0.5}, { type = "item", name = alienArtifact,  amount_min = 1,  amount_max = count_max,  independent_probability = 0.5}},
            [10] ={{ type = "item", name = alienOre3,  amount_min = 1,  amount_max = count_max,  independent_probability = 0.5},{ type = "item", name = alienArtifact,  amount_min = 1,  amount_max = count_max,  independent_probability = 1}},
       }
	end	
	if artifact_table[artifactDrop].worm then
        lootTables.wormLoot = {
            [1] = {{   type = "item", name = alienArtifact,  amount_min = 1,  amount_max = count_max,  independent_probability = 0.25 }},
            [2] = {{   type = "item", name = alienArtifact,  amount_min = 1,  amount_max = count_max,  independent_probability = 0.30 }},
            [3] = {{   type = "item", name = alienArtifact,  amount_min = 1,  amount_max = count_max,  independent_probability = 0.35 }},
            [4] = {{   type = "item", name = alienArtifact,  amount_min = 1,  amount_max = count_max * tierMultipliers[2],  independent_probability = 0.40 }},
            [5] = {{   type = "item", name = alienArtifact,  amount_min = 1,  amount_max = count_max * tierMultipliers[2],  independent_probability = 0.45 }},
            [6] = {{   type = "item", name = alienArtifact,  amount_min = 1,  amount_max = count_max * tierMultipliers[2],  independent_probability = 0.50 }},
            [7] = {{   type = "item", name = alienArtifact,  amount_min = 1,  amount_max = count_max * tierMultipliers[3],  independent_probability = 0.55 }},
            [8] = {{   type = "item", name = alienArtifact,  amount_min = 1,  amount_max = count_max * tierMultipliers[3],  independent_probability = 0.60 }},
            [9] = {{   type = "item", name = alienArtifact,  amount_min = 1,  amount_max = count_max * tierMultipliers[3],  independent_probability = 0.65 }},
            [10] = {{  type = "item", name = alienArtifact,  amount_min = 1,  amount_max = count_max * tierMultipliers[4],  independent_probability = 0.70 }}
        }
	end	
	if artifact_table[artifactDrop].spawner then
        lootTables.spawnerLoot = {
            [1] = {{  type = "item", name = alienArtifact,  amount_min = 1,  amount_max = artifactAmountSpawner,  independent_probability = 0.65 }},
            [2] = {{  type = "item", name = alienArtifact,  amount_min = 1,  amount_max = artifactAmountSpawner,  independent_probability = 0.70 }},
            [3] = {{  type = "item", name = alienArtifact,  amount_min = 1,  amount_max = artifactAmountSpawner,  independent_probability = 0.75 }},
            [4] = {{  type = "item", name = alienArtifact,  amount_min = 1,  amount_max = artifactAmountSpawner * tierMultipliers[2],  independent_probability = 0.80 }},
            [5] = {{  type = "item", name = alienArtifact,  amount_min = 1,  amount_max = artifactAmountSpawner * tierMultipliers[2],  independent_probability = 0.85 }},
            [6] = {{  type = "item", name = alienArtifact,  amount_min = 1,  amount_max = artifactAmountSpawner * tierMultipliers[2],  independent_probability = 0.90 }},
            [7] = {{  type = "item", name = alienArtifact,  amount_min = 1,  amount_max = artifactAmountSpawner * tierMultipliers[3],  independent_probability = 0.95 }},
            [8] = {{ type = "item", name = alienArtifact,  amount_min = 1,  amount_max = artifactAmountSpawner * tierMultipliers[3],  independent_probability = 1.00 }},
            [9] = {{  type = "item", name = alienArtifact,  amount_min = 1,  amount_max = artifactAmountSpawner * tierMultipliers[3],  independent_probability = 1.00 }},
            [10] = {{ type = "item", name = alienArtifact,  amount_min = 1,  amount_max = artifactAmountSpawner * tierMultipliers[4],  independent_probability = 1.00 }}
        }
	end	
    return checkedLoot(lootTables)
end
-------
------- alien-module mod (aka Alien Loot Economy).
function biterFunctions.makeAlienLootEconomyTables()
    local lootTables = {}	
	if not settings.startup["alien-module-drop-amount"] then
		return lootTables
	end	
	local kf = settings.startup["alien-module-drop-amount"].value / 100
	
	local alienOre = "artifact-ore"
	
	lootTables.biterLoot = {
		[1] = {{ type = "item", name = alienOre,   amount_min = kf,  amount_max = kf,  independent_probability = 0.2}},
		[2] = {{ type = "item", name = alienOre,   amount_min = kf,  amount_max = kf,  independent_probability = 0.3}},
		[3] = {{ type = "item", name = alienOre,   amount_min = kf,  amount_max = kf,  independent_probability = 0.4}},
		[4] = {{ type = "item", name = alienOre,   amount_min = kf,  amount_max = kf,  independent_probability = 0.5}},
		[5] = {{ type = "item", name = alienOre,   amount_min = kf,  amount_max = kf,  independent_probability = 0.6}},
		[6] = {{ type = "item", name = alienOre,   amount_min = kf,  amount_max = kf,  independent_probability = 0.7}},
		[7] = {{ type = "item", name = alienOre,   amount_min = kf,  amount_max = kf,  independent_probability = 0.8}},
		[8] = {{ type = "item", name = alienOre,   amount_min = kf,  amount_max = kf,  independent_probability = 0.9}},
		[9] = {{ type = "item", name = alienOre,  amount_min = kf,  amount_max = kf,  independent_probability = 1}},
		[10] ={{ type = "item", name = alienOre,  amount_min = kf,  amount_max = 2*kf,  independent_probability = 1}},
   }
	lootTables.wormLoot = {
		[1] = {{ type = "item", name = alienOre,  amount_min = kf,  amount_max = 2*kf,  independent_probability = 0.2}},
		[2] = {{ type = "item", name = alienOre,  amount_min = kf,  amount_max = 2*kf,  independent_probability = 0.3}},
		[3] = {{ type = "item", name = alienOre,  amount_min = kf,  amount_max = 2*kf,  independent_probability = 0.4}},
		[4] = {{ type = "item", name = alienOre,  amount_min = kf,  amount_max = 2*kf,  independent_probability = 0.5}},
		[5] = {{ type = "item", name = alienOre,  amount_min = kf,  amount_max = 2*kf,  independent_probability = 0.6}},
		[6] = {{ type = "item", name = alienOre,  amount_min = kf,  amount_max = 2*kf,  independent_probability = 0.7}},
		[7] = {{ type = "item", name = alienOre,  amount_min = kf,  amount_max = 2*kf,  independent_probability = 0.8}},
		[8] = {{ type = "item", name = alienOre,  amount_min = kf,  amount_max = 2*kf,  independent_probability = 0.9}},
		[9] = {{ type = "item", name = alienOre,  amount_min = kf,  amount_max = 2*kf,  independent_probability = 1}},
		[10] ={{ type = "item", name = alienOre,  amount_min = 2*kf,  amount_max = 3*kf,  independent_probability = 1}},
	}
	lootTables.spawnerLoot = {
		[1] = {{ type = "item", name = alienOre,  amount_min = 2*kf,  amount_max = 3*kf,  independent_probability = 1}},
		[2] = {{ type = "item", name = alienOre,  amount_min = 3*kf,  amount_max = 4*kf,  independent_probability = 1}},
		[3] = {{ type = "item", name = alienOre,  amount_min = 4*kf,  amount_max = 5*kf,  independent_probability = 1}},
		[4] = {{ type = "item", name = alienOre,  amount_min = 5*kf,  amount_max = 6*kf,  independent_probability = 1}},
		[5] = {{ type = "item", name = alienOre,  amount_min = 6*kf,  amount_max = 7*kf,  independent_probability = 1}},
		[6] = {{ type = "item", name = alienOre,  amount_min = 7*kf,  amount_max = 8*kf,  independent_probability = 1}},
		[7] = {{ type = "item", name = alienOre,  amount_min = 8*kf,  amount_max = 9*kf,  independent_probability = 1}},
		[8] = {{ type = "item", name = alienOre,  amount_min = 9*kf,  amount_max = 10*kf,  independent_probability = 1}},
		[9] = {{ type = "item", name = alienOre,  amount_min = 10*kf,  amount_max = 12*kf,  independent_probability = 1}},
		[10] ={{ type = "item", name = alienOre,  amount_min = 12*kf,  amount_max = 15*kf,  independent_probability = 1}},
	}
    return checkedLoot(lootTables)
end
-------
function biterFunctions.findRange(entity)
    return entity.attack_parameters.range
end

local function findKey(key, obj)
    for k,v in pairs(obj) do
        if (k == key) and v then
            return v
        elseif (type(v) == "table") then
            local val = findKey(key, v)
            if val then
                return val
            end
        end
    end
end

function biterFunctions.findRunScale(entity)
    return findKey("scale", entity.run_animation.layers)
end

function biterFunctions.findTint(entity)
    return findKey("tint", entity.run_animation.layers)
end

function biterFunctions.createElectricAttack(attributes, electricBeam, animation)
    return
        {
            type = "beam",
            ammo_category = "biological",
            range_mode = "bounding-box-to-bounding-box",
            cooldown = attributes.cooldown or 20,
            warmup = attributes.warmup,
            min_attack_distance = (attributes.range and (attributes.range - 2)) or 15,
            range = (attributes.range and (attributes.range + 2)) or 15,
            ammo_type =
                {
                    category = "biological",
                    action =
                        {
                            type = "line",
                            range = (attributes.range and (attributes.range + 5)) or 15,
                            width = attributes.width or 0.5,
                            force = "not-same",
                            action_delivery = (attributes.actions and attributes.actions(attributes, electricBeam)) or
                                {
                                    type = "beam",
                                    beam = electricBeam or "electric-beam",
                                    duration = attributes.duration or 20
                                }
                        }
                },
            animation = animation
        }
end

function biterFunctions.createProjectileAttack(attributes, projectile, animation)
	local speed_modifier = 1
	if attributes.clusterAttack then
		speed_modifier = 0.8
	end
	local rangeModifier = (attributes.attackModifiers and attributes.attackModifiers.range) or 0
 	local damageModifier = (attributes.attackModifiers and attributes.attackModifiers.damage) or 1
 	speed_modifier = speed_modifier * ((attributes.attackModifiers and attributes.attackModifiers.speedModifier) or 1)
    return {
        type = "projectile",
        ammo_category = "biological",
        range_mode = "bounding-box-to-bounding-box",
        cooldown = attributes.cooldown or 15,
        warmup = attributes.warmup,
        cooldown_deviation = 0.15,
        projectile_creation_distance = 0.6,
        range = rangeModifier + (attributes.range or 20),
        min_attack_distance = rangeModifier + ((attributes.range and (attributes.range - 2)) or 20),
        lead_target_for_projectile_speed = 0.95,	
        use_shooter_direction = true,
        ammo_type =
            {
                category = "biological",
                clamp_position = true,
                target_type = "position",
                action =
                    {
                        type = "direct",
                        action_delivery =
                            {
                                type = "projectile",
                                projectile = projectile or "defender-bullet",
                                starting_speed = (attributes.startingSpeed or 0.6)*speed_modifier	
                                -- max_range = (rangeModifier + (attributes.maxRange or (attributes.range + 1) or 20)) * 1,5
                            }
                    }
            },
        animation = animation
    }
end

-- + !КДА 2021.11
function biterFunctions.createSpawnAttack(attributes, projectile, animation)
    return {
        type = "projectile",
        ammo_category = "biological",
        range_mode = "bounding-box-to-bounding-box",
        cooldown = attributes.cooldown or 15,
        warmup = attributes.warmup,
        cooldown_deviation = 0.15,
        projectile_creation_distance = 0.6,
        range = attributes.range or 20,
        min_attack_distance = (attributes.range and (attributes.range - 2)) or 20,
        lead_target_for_projectile_speed = 0.95,	
        use_shooter_direction = true,
        ammo_type =
            {
                category = "biological",
                clamp_position = true,
                target_type = "position",
                action =
                    {
                        type = "direct",
                        action_delivery =
                            {
                                type = "projectile",
                                projectile = projectile,
                                starting_speed = attributes.startingSpeed or 0.6	
                                -- max_range = (attributes.maxRange or (attributes.range + 1) or 20) * 1,5
                            }
                    }
            },
        animation = animation
    }

end
-- - !КДА

function biterFunctions.createMeleeAttack(attackAttributes)
    local meleeAttackEffects = {
        type = "damage",
        damage = { amount = attackAttributes.damage * 0.25, type = attackAttributes.damageType or "physical" }
    }

    if attackAttributes.meleePuddleGenerator then
        local o = {}
        o[1] = meleeAttackEffects
        o[2] = attackAttributes.meleePuddleGenerator(attackAttributes)
        meleeAttackEffects = o
    end
    return {
        type = "projectile",
        range = attackAttributes.range or 0.5,
        cooldown = attackAttributes.cooldown or 35,
        cooldown_deviation = 0.15,
        range_mode = "bounding-box-to-bounding-box",
        ammo_category = "melee",
        ammo_type = {
            category = "melee",
            target_type = "entity",
            action =
                {
                    {
                        type = "area",
                        radius = attackAttributes.radius,
                        force = "not-same",
                        ignore_collision_condition = true,
                        action_delivery =
                            {
                                type = "instant",
								source_effects = attackAttributes.sourceEffect and attackAttributes.sourceEffect(attackAttributes),
                                target_effects =
                                    {
                                        type = "damage",
                                        damage = { amount = attackAttributes.damage * 0.75, type = attackAttributes.damageType or "physical" }
                                    }
                            }
                    },
                    {
                        type = "direct",
                        action_delivery =
                            {
                                type = "instant",
                                target_effects = meleeAttackEffects
                            }
                    }
                }
        },
        sound = sounds.biter_roars(0.2 + (attackAttributes.effectiveLevel * 0.05)),
        animation = unitUtils.biterattackanimation(attackAttributes.scale, attackAttributes.tint, attackAttributes.tint2 or attackAttributes.tint, attackAttributes.altBiter)
    }
end

function biterFunctions.createMeleeVampiricAttack(attackAttributes)
    return {
        type = "projectile",
        range = attackAttributes.range or 0.5,
        cooldown = attackAttributes.cooldown or 35,
        cooldown_deviation = 0.15,
        range_mode = "bounding-box-to-bounding-box",
        ammo_category = "melee",
        ammo_type = {
            category = "melee",
            target_type = "entity",
            action =
                {
                    {
                        type = "area",
                        radius = 3 + attackAttributes.radius,
                        force = "not-same",
                        ignore_collision_condition = true,
                        action_delivery =
                            {
                                type = "instant",
								source_effects = attackAttributes.sourceEffect and attackAttributes.sourceEffect(attackAttributes),
                                target_effects =
                                    {
                                        type = "damage",
                                        damage = { amount = attackAttributes.damage * 0.75, type = attackAttributes.damageType or "physical" }
                                    }
                            }
                    },
                    {
                        type = "direct",
                        action_delivery =
                            {
                                type = "instant",
								source_effects = 
									{
                                        type = "damage",
										affects_target = true,
										show_in_tooltip = true,
										damage = { amount = -attackAttributes.damage * 0.75, type = "poison" }
									},
                                target_effects = 
									{
										type = "damage",
										damage = { amount = attackAttributes.damage * 0.25, type = "poison" }
									}								
                            }
                    }
                }
        },
        sound = sounds.biter_roars(0.2 + (attackAttributes.effectiveLevel * 0.05)),
        animation = unitUtils.biterattackanimation(attackAttributes.scale, attackAttributes.tint, attackAttributes.tint2 or attackAttributes.tint, attackAttributes.altBiter)
    }
end


function biterFunctions.biterAttackSounds(effectiveLevel)
    return {
        {
            filename = "__base__/sound/creatures/Spiters_1_1.ogg",
            volume = 0.2 + (effectiveLevel * 0.05)
        },
        {
            filename = "__base__/sound/creatures/Spiters_1_2.ogg",
            volume = 0.2 + (effectiveLevel * 0.05)
        },
        {
            filename = "__base__/sound/creatures/Spiters_2_1.ogg",
            volume = 0.2 + (effectiveLevel * 0.05)
        },
        {
            filename = "__base__/sound/creatures/Spiters_2_2.ogg",
            volume = 0.2 + (effectiveLevel * 0.05)
        },
        {
            filename = "__base__/sound/creatures/Spiters_3_1.ogg",
            volume = 0.2 + (effectiveLevel * 0.05)
        },
        {
            filename = "__base__/sound/creatures/Spiters_3_2.ogg",
            volume = 0.2 + (effectiveLevel * 0.05)
        },
        {
            filename = "__base__/sound/creatures/Spiters_4_1.ogg",
            volume = 0.2 + (effectiveLevel * 0.05)
        },
        {
            filename = "__base__/sound/creatures/Spiters_4_2.ogg",
            volume = 0.2 + (effectiveLevel * 0.05)
        },
        {
            filename = "__base__/sound/creatures/Spiters_5_1.ogg",
            volume = 0.2 + (effectiveLevel * 0.05)
        },
        {
            filename = "__base__/sound/creatures/Spiters_5_2.ogg",
            volume = 0.2 + (effectiveLevel * 0.05)
        }
    }
end

function biterFunctions.createRangedAttack(attributes, attack, animation)
    if (attributes.attackType == "stream") then
        return biterFunctions.createStreamAttack(attributes, attack, animation)
    elseif (attributes.attackType == "projectile") then
		return biterFunctions.createProjectileAttack(attributes, attack, animation)
    else
        error("Неизвестная дальняя атака")
    end
end

function biterFunctions.createStreamAttack(attributes, fireAttack, animation)
    local attack = {
        type = "stream",
        ammo_category = "biological",
        cooldown = attributes.cooldown,
        range = attributes.range,
        min_range = attributes.minRange,
        cooldown_deviation = 0.15,

        turn_range = attributes.turnRange,
        fire_penalty = attributes.firePenalty,

        warmup = attributes.warmup or 0,

        damage_modifier = attributes.damageModifier or 1.0,
        range_mode = "bounding-box-to-bounding-box",
        lead_target_for_projectile_speed = attributes.particleHoizontalSpeed or 0.6,

        projectile_creation_parameters = spitter_shoot_shiftings(attributes.scale, attributes.scale * 20),

        use_shooter_direction = true,

        gun_barrel_length = 2 * attributes.scale,
        gun_center_shift = {
            north = {0, -0.65 * attributes.scale},
            east = {0, 0},
            south = {0, 0},
            west = {0, 0}
        },
        ammo_type =
            {
                category = "biological",
                action =
                    {
                        type = "direct",
                        action_delivery =
                            {
                                type = "stream",
                                stream = fireAttack,
                                duration = 160,
                            }
                    }
            },

        cyclic_sound =
            {
                begin_sound = biterFunctions.biterAttackSounds(attributes.effectiveLevel),
                middle_sound =
                    {
                        {
                            filename = attributes.midSound or "__Paranoidal-Rampant__/sounds/attacks/acid-mid.ogg",
                            volume = 0.2 + (attributes.effectiveLevel * 0.05)
                        }
                    },
                end_sound =
                    {
                        {
                            filename = attributes.endSound or "__Paranoidal-Rampant__/sounds/attacks/acid-end.ogg",
                            volume = 0.2 + (attributes.effectiveLevel * 0.05)
                        }
                    }
            },
        animation = animation
    }

    return attack
end

function biterFunctions.makeResistance(name, decrease, percentage)
    local obj = {
        type = name,
    }
    if (decrease ~= 0) then
        obj.decrease = decrease
    end
    if (percentage ~= 0) then
        obj.percent = percentage
    end
    return obj
end

return biterFunctions

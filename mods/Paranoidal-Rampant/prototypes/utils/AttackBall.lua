-- import

local fireUtils = require("FireUtils")
local stickerUtils = require("StickerUtils")
local streamUtils = require("StreamUtils")
local projectileUtils = require("ProjectileUtils")

-- constants

-- imported functions

local makeStream = streamUtils.makeStream
local makeSticker = stickerUtils.makeSticker
local makeProjectile = projectileUtils.makeProjectile
local makeClusterProjectile = projectileUtils.makeClusterProjectile
local makeAcidSplashFire = fireUtils.makeAcidSplashFire




-- dumb acid projectiles
local AttackBall = {}

function AttackBall.createAttackBall(attributes)
    local templateAOEDamage = { amount = attributes.damage * 0.75, type = attributes.damageType or "acid" }
    local templateDirectDamage = { amount = attributes.damage * 0.25, type = attributes.damageType or "acid" }
    local templateArea = {
        type = "area",
		force = "not-same",
        radius = attributes.radius,        
        ignore_collision_condition = true,
        action_delivery = (attributes.areaActionDelivery and attributes.areaActionDelivery(attributes)) or
            {
                {
                    type = "instant",
                    target_effects = (attributes.areaEffects and attributes.areaEffects(attributes)) or
                        {
                            {
                                type = "damage",
                                damage = templateAOEDamage
                            }
                        }
                }
            }
    }

    local targetEffects
    if attributes.attackPointEffects then
        targetEffects = (attributes.attackPointEffects and attributes.attackPointEffects(attributes))
    else
        local rec = {
            {
                type = "damage",
                damage = templateDirectDamage
            },
            {
                type = "create-entity",
                entity_name = "water-splash",
                tile_collision_mask = {layers={ground_tile = true}}
            },
            {
                type = "play-sound",
                sound =
                    {
                        {
                            filename = "__base__/sound/creatures/projectile-acid-burn-1.ogg",
                            volume = 0.25 + (attributes.effectiveLevel * 0.05)
                        },
                        {
                            filename = "__base__/sound/creatures/projectile-acid-burn-2.ogg",
                            volume = 0.25 + (attributes.effectiveLevel * 0.05)
                        },
                        {
                            filename = "__base__/sound/creatures/projectile-acid-burn-long-1.ogg",
                            volume = 0.25 + (attributes.effectiveLevel * 0.05)
                        },
                        {
                            filename = "__base__/sound/creatures/projectile-acid-burn-long-2.ogg",
                            volume = 0.25 + (attributes.effectiveLevel * 0.05)
                        }
                    }
            }
        }
        if not attributes.noAcidPuddle then
            rec[#rec+1] = {
                type="create-fire",
                entity_name = makeAcidSplashFire(attributes, attributes.stickerName or makeSticker(attributes)),
                check_buildability = true,
                initial_ground_flame_count = 1,
                show_in_tooltip = true
            }
        end
        targetEffects = rec
    end

    local templateActions = {
        templateArea,
        {
            type = "direct",
            action_delivery = {
                type = "instant",
                target_effects = targetEffects
            }
        }
    }

    local name
    -- local template
    if (attributes.attackType == "stream") then
        -- template = {
        --     name = attributes.name,
        --     tint = attributes.tint,
        --     particleVertialAcceleration = attributes.particleVertialAcceleration,
        --     particleHoizontalSpeed = attributes.particleHoizontalSpeed,
        --     particleHoizontalSpeedDeviation = attributes.particleHoizontalSpeedDeviation,
        --     actions = templateActions,
        --     scale = attributes.scale
        -- }
        attributes.actions = templateActions
        name = makeStream(attributes)
    else
		if attributes.clusterAttack then
			name = makeClusterProjectile(attributes, templateActions)			
		else
			name = makeProjectile(attributes, templateActions)
		end	
    end

    return name
end



return AttackBall

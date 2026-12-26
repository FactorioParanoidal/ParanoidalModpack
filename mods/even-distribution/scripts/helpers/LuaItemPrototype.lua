local this = {}
local protocache = require("scripts.protocache")
local prototype = scripts.helpers
local _ = scripts.helpers.on


function prototype:calculateDamage()
    -- Use the same estimate as the ammo upgrade list. In Lua, zero cannot fall through an or-chain.
    return protocache.ammoDamage(self)
end

function prototype:calculateRadius()
    local type = self.get_ammo_type()
    return type and type.action and this.radiusFromActions(type.action) or 0
end

function this.radiusFromActions(actions)
    return _(actions)
            :sum(function(__,action)
                return this.radiusFromAction(action)
            end)
end

function this.radiusFromAction(action)
    if action.action_delivery then
        return _(action.action_delivery)
                :sum(function(__,delivery)
                    return this.radiusOfDelivery(delivery)
                end)
                + (action.radius or 0)
    end

    return 0
end

function this.radiusOfDelivery(delivery)
	if delivery.type == 'instant' and delivery.target_effects then
        return _(delivery.target_effects)
                :sum(function(__,effect)
                    if effect.action then
                        return this.radiusFromActions(effect.action)
                    end
                    return 0
                end)
        
	elseif delivery.projectile then
        return this.radiusFromEntity(delivery.projectile)
        
	elseif delivery.stream then
		return this.radiusFromEntity(delivery.stream)
    end
    return 0
end

function this.radiusFromEntity(name)
	local entity = prototypes.entity[name]
    local radius = 0
    
	if entity then
		if entity.attack_result then
			radius = radius + this.radiusFromActions(entity.attack_result)
		end
		if entity.final_attack_result then
			radius = radius + this.radiusFromActions(entity.final_attack_result)
		end
    end
    
	return radius
end

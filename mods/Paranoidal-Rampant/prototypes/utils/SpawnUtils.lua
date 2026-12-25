local makeProjectile = require("ProjectileUtils").makeProjectile
local spawnUtils = {}

function spawnUtils.createSpawnBall(attributes, entityName, spawnCounts)
    local targetEffects = {{
        type = "create-entity",
        show_in_tooltip = true,
        entity_name = entityName,
        repeat_count = spawnCounts,
        check_buildability = false,
    }}

    local actions = {
        {
            type = "area",
            radius = 2,
            force = "not-same",
            ignore_collision_condition = true,
        },
        {
            type = "direct",
            action_delivery = {
                type = "instant",
                source_effects = attributes.sourceEffect and attributes.sourceEffect(attributes),
                target_effects = targetEffects,
            },
        },
    }

    return (makeProjectile(attributes, actions))
end

return spawnUtils

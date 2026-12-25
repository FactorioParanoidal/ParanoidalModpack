-- These two mods now run before the merged mod, whereas Immersive ran before them.
-- Restore only their known copies, not every modded fire/explosion in the pack.
local sounds = require("prototypes.library")
if mods.MIRV2 then
    -- MIRV generates one fire per numbered projectile. Later zzz variants
    -- inherit these copies; an unrelated nuke-fireN is not a match by name alone.
    local projectiles = data.raw["artillery-projectile"]
    local index = 1
    while projectiles["mirv-nuke-projectile" .. index] do
        local fire = data.raw.fire["nuke-fire" .. index]
        if fire then fire.working_sound = table.deepcopy(sounds.fire_flame_sound) end
        index = index + 1
    end
end
if mods["paranoidal-picker-tools"] then
    local drop = data.raw.explosion["drop-planner"]
    if drop then
        local variations = {}
        for i = 1, #sounds.small_explosion_sound do
            variations[i] = {filename = "__base__/sound/fight/laser-1.ogg", volume = 0.5}
        end
        drop.sound.variations = variations
    end
end

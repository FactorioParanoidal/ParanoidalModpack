-- Voices of champions and hour bosses (played by libs/ChampionHunt.lua). Every character has a call (it is around)
-- and a strike (it attacks); the wound is common. The files are synthesised for this mod, no game sounds are used.

local PATH = "__Paranoidal-Rampant__/sounds/champions/"

local function voice(name, count, volume)
    local variations = {}
    for i = 1, count do
        variations[i] = {filename = PATH .. name .. "-" .. i .. ".wav", volume = volume, min_speed = 0.94, max_speed = 1.06}
    end
    return {
        type = "sound",
        name = "rampantFixed-voice-" .. name,
        variations = variations,
        aggregation = {max_count = 2, remove = true},
    }
end

local sounds = {voice("wound", 2, 0.9)}
for _, trait in ipairs({"watcher", "feigner", "saboteur", "avenger", "commander", "duelist"}) do
    sounds[#sounds + 1] = voice(trait .. "-call", 2, 0.85)
    sounds[#sounds + 1] = voice(trait .. "-strike", 1, 0.95)
end
data:extend(sounds)

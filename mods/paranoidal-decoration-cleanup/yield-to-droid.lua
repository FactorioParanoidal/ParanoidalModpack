-- Whether paving and building clear decorations by themselves. M-O (Paranoidal My Droids or the legacy mod) cleans the floors around
-- his station; while he is in the game and the startup setting is on, this mod leaves that work to him: tiles keep
-- their own share of removal (base game: 15-25 % on stone path and concrete), buildings only what the engine removes
-- under them. Both stages read the same startup setting and mod list, so data and control always agree.
local setting = settings.startup["paranoidal-decoration-cleanup-droid-m-o"]
local active = script and script.active_mods or mods
local available = active["paranoidal-my-droids"] or active["Paranoidal-Droid-M-O"]
return {automatic = not (setting and setting.value and available)}

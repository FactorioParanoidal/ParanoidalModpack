local config = require("config")
local inputs = {}
for _, hotkey in ipairs(config.hotkeys) do
	if hotkey.enabled then
		inputs[#inputs + 1] = {
			type = "custom-input",
			name = hotkey.name,
			key_sequence = hotkey.sequence,
			consuming = "game-only",
		}
	end
end
if #inputs > 0 then data:extend(inputs) end

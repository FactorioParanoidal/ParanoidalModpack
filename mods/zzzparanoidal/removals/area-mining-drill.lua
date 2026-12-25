-- Широкий бур AAI отключён по решению пользователя; прототипы оставлены для сохранений.
local NAME = "area-mining-drill"
local function is_disabled(name)
    return name == NAME or name:sub(1, #NAME + 3) == NAME .. "___"
end

for _, kind in ipairs({ "item", "recipe", "technology", "mining-drill" }) do
    for name, prototype in pairs(data.raw[kind] or {}) do
        if is_disabled(name) then
            prototype.hidden = true
            if kind == "recipe" or kind == "technology" then prototype.enabled = false end
        end
    end
end

-- A donor may still share its effect array with a derived technology.
require("tweaks.technology.unlock-batch").remove_where(is_disabled)

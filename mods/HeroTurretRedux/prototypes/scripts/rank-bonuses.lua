-- Compute the entire rank curve once; every turret uses the same startup settings.
local function setting(key) return settings.startup['heroturrets-' .. key].value end
local function custom(key, count, fallback)
    if not setting('use-csv-' .. key) then return nil end
    local values = heroturrets.util.parseCustomRankTable(setting('csv-' .. key))
    if not values or #values == 0 then
        log('HeroTurretRedux: invalid csv-' .. key .. '; using the fallback curve')
        return fallback
    end
    if #values == count then
        for i, v in ipairs(values) do values[i] = math.min(10, v / 100) end
        return values
    end
    local last = math.min(10, values[#values] / 100)
    local curve = {}
    for i = 1, count do curve[i] = last * (i / count) end
    return curve
end

return function(count)
    local modifier = 1 + setting('setting-level-buff-modifier') / 100
    -- Keep Redux's CSV fallback separate from the normal Beta 8 bonus.
    local fallback = {}
    local custom_names = setting('use-csv')
    for i = 1, count do
        if custom_names then fallback[i] = 0.6 * (i / count)
        elseif i <= 4 then fallback[i] = 0.5 * (i / 4)
        else fallback[i] = 0.5 + ((i - 4) / (count - 4)) * 0.1 end
    end
    local overall = custom('buff', count, fallback)
    local overrides = {}
    for _, key in ipairs({'health', 'range', 'firerate', 'attack-speed', 'turret-rotation'}) do
        overrides[key] = custom(key .. '-buff', count, overall or fallback)
    end
    local ranks = {}
    for i = 1, count do
        local factor = overall and 1 + overall[i] * modifier or 1 + (0.5 * modifier / count) * i
        local rank = {}
        for _, key in ipairs({'health', 'range', 'firerate', 'attack-speed', 'turret-rotation'}) do
            local curve = overrides[key]
            rank[key] = curve and 1 + curve[i] * modifier or factor
        end
        ranks[i] = rank
    end
    return ranks
end

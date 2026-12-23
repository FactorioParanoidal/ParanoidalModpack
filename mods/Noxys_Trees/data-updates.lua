local function startup(key) return settings.startup['Noxys_Trees-' .. key].value end
local flame = data.raw.fire and data.raw.fire['fire-flame-on-tree']
if flame then
    local probability = startup('tree_dying_factor')
    if probability > 0.00001 then flame.tree_dying_factor = probability end
    local speed = startup('tree_fire_spread_speed_factor')
    if speed ~= 1 then
        -- Both fields are uint32. Do not lose a nonzero spread interval to rounding.
        local function delay(value)
            if value == 0 then return 0 end
            return math.min(4294967295, math.max(1, math.floor(value / speed + 0.5)))
        end
        flame.spread_delay = delay(flame.spread_delay)
        flame.spread_delay_deviation = delay(flame.spread_delay_deviation)
    end
end

local emission = startup('emission_multiplier')
local collision = startup('collision_multiplier')
if emission == 1 and collision == 1 then return end

-- Bio Industries reuses one box across all young trees. The points can also be
-- shared with an unrelated selection box; never scale a source point in place.
local function scaled(point)
    if point.x ~= nil then return {x=point.x * collision, y=point.y * collision} end
    return {point[1] * collision, point[2] * collision}
end

for _, tree in pairs(data.raw.tree or {}) do
    local emissions = tree.emissions_per_second
    if emission ~= 1 and emissions and emissions.pollution then
        local copy = table.deepcopy(emissions)
        copy.pollution = emissions.pollution * emission
        tree.emissions_per_second = copy
    end
    local box = tree.collision_box
    if collision ~= 1 and box then
        local copy = table.deepcopy(box)
        if box.left_top and box.right_bottom then
            copy.left_top, copy.right_bottom = scaled(box.left_top), scaled(box.right_bottom)
        elseif box[1] and box[2] then
            copy[1], copy[2] = scaled(box[1]), scaled(box[2])
        end
        tree.collision_box = copy
    end
end

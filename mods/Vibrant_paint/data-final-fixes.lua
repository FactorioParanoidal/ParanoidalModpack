local paint_actives = settings.startup["vibPaint-paintActives"].value
local turret_animations = {
    "attacking_animation", "folded_animation", "folding_animation", "starting_attack_animation",
    "prepared_animation", "preparing_animation", "ending_attack_animation",
}
local directions = {"north", "east", "south", "west", "north_east", "south_east", "south_west", "north_west"}
local scans, layer_lists = 0, 0
local pending, processed = {}, {[1] = {}, [2] = {}, [4] = {}}

local function queue(animation)
    if type(animation) == "table" and type(animation.layers) == "table" then
        pending[#pending + 1] = animation.layers
    end
end

-- Stop at the first layer list on each path. The depth limit also bounds cyclic tables.
local function collect(animation, depth)
    if type(animation) ~= "table" then return end
    if type(animation.layers) == "table" then
        queue(animation)
    elseif depth > 1 then
        for _, child in pairs(animation) do
            if type(child) == "table" then collect(child, depth - 1) end
        end
    end
end

local function paint(prototype, copies)
    if not prototype then return end
    local animation = prototype.top_animations or prototype.graphics_set
    if not animation then
        local variants = prototype.animations
        if type(variants) == "table" then
            -- Directional train stops and non-directional character/car animations.
            animation = variants.north and prototype or variants
            queue(variants.north)
            queue(variants.south)
            queue(variants.east)
            queue(variants.west)
        else
            animation = prototype.capture_animations or prototype.animation or prototype
        end
    end
    queue(prototype.turret_animation)
    if paint_actives then
        for _, field in ipairs(turret_animations) do
            local part = prototype[field]
            if type(part) == "table" then
                queue(part)
                for _, direction in ipairs(directions) do queue(part[direction]) end
            end
        end
        local base = prototype.graphics_set and prototype.graphics_set.base_visualisation
        if type(base) == "table" then queue(base.animation) end
    end
    collect(animation, 5)

    -- Finish the scan before inserting masks. Shared layer lists are painted once per intensity.
    scans = scans + 1
    layer_lists = layer_lists + #pending
    local seen = processed[copies]
    for i = 1, #pending do
        local layers = pending[i]
        pending[i] = nil
        if not seen[layers] then
            seen[layers] = true
            for index = #layers, 1, -1 do
                local layer = layers[index]
                if type(layer) == "table" and layer.apply_runtime_tint == true then
                    for _ = 1, copies do table.insert(layers, index + 1, layer) end
                end
            end
        end
    end
end

for _, kind in ipairs({
    "character", "character-corpse", "cargo-wagon", "locomotive", "fluid-wagon", "train-stop",
    "combat-robot", "ammo-turret", "electric-turret", "fluid-turret", "car", "spider-vehicle", "spider-leg", "corpse",
}) do
    for _, prototype in pairs(data.raw[kind] or {}) do
        -- A second extra mask interferes with vertical cargo wagon doors.
        local warden = prototype.name:find("-warden", 1, true)
        paint(prototype, warden and 4 or (kind == "cargo-wagon" and 1 or 2))
    end
end

local projectiles = data.raw.projectile or {}
paint(projectiles["distractor-capsule"], 2)
if mods["space-age"] then
    local robots = data.raw["capture-robot"]
    paint(robots and robots["capture-robot"], 2)
    paint(projectiles["capture-robot-rocket"], 2)
end

-- This distribution has no replacement Warden masks. Keep the vehicle's own layers and stripes.
for _, kind in ipairs({"car", "spider-vehicle"}) do
    for name, vehicle in pairs(data.raw[kind] or {}) do
        if name:find("-warden", 1, true) then
            vehicle.corpse = {"locomotive-remnants", "car-remnants"}
        end
        if name:find("flame-tank", 1, true) then
            vehicle.corpse = {"flamethrower-turret-remnants", "tank-remnants"}
        end
        if name:find("laser-tank", 1, true) then
            vehicle.corpse = {"laser-turret-remnants", "tank-remnants"}
        end
        if name:find("ironclad", 1, true) then
            vehicle.corpse = {"flamethrower-turret-remnants", "locomotive-remnants"}
        end
    end
end

log("__Vibrant_paint__/scanned " .. scans .. " animation sources, found " .. layer_lists .. " layer lists")

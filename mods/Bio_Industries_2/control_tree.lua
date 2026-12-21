------------------------------------------------------------------------------------
-- Trees growing from seedlings
-- storage.bi.tree_growing[tick]             seedlings that sprout at that tick
-- storage.bi.tree_growing_stage_N[tick]     young trees (stage N) that grow at that tick
-- Entries: {position, time, surface, seed_bomb} / {tree_name, final_tree, position, time, surface}
-- storage.bi.tree_tick                      last tick that has been processed
-- storage.bi.tree_index[table][surface]["x,y"] tick of the entry at that place (for removal);
--                                          rebuilt from the tables when missing
------------------------------------------------------------------------------------
local M = {}

local terrains = require("libs/trees-and-terrains")

-- Fertility of tiles (1..100). Unlisted tiles count as 1 and are not "fertile".
M.fertility = {
    ["vegetation-green-grass-1"] = 100,
    ["grass-1"] = 100,
    ["grass-3"] = 85,
    ["grass-2"] = 70,
    ["grass-4"] = 60,
    ["red-desert-0"] = 50,
    ["dirt-3"] = 40,
    ["dirt-5"] = 37,
    ["dirt-6"] = 34,
    ["dirt-7"] = 31,
    ["dirt-4"] = 28,
    ["dry-dirt"] = 25,
    ["dirt-2"] = 22,
    ["dirt-1"] = 19,
    ["red-desert-2"] = 16,
    ["red-desert-3"] = 13,
    ["sand-3"] = 10,
    ["sand-2"] = 7,
    ["sand-1"] = 4,
    ["red-desert-1"] = 1,
    ["frozen-snow-0"] = 1,
    ["frozen-snow-1"] = 1,
    ["frozen-snow-2"] = 1,
    ["frozen-snow-3"] = 1,
    ["frozen-snow-4"] = 1,
    ["frozen-snow-5"] = 1,
    ["frozen-snow-6"] = 1,
    ["frozen-snow-7"] = 1,
    ["frozen-snow-8"] = 1,
    ["frozen-snow-9"] = 1,
    ["mineral-aubergine-dirt-1"] = 45,
    ["mineral-aubergine-dirt-2"] = 45,
    ["mineral-aubergine-dirt-3"] = 25,
    ["mineral-aubergine-dirt-4"] = 25,
    ["mineral-aubergine-dirt-5"] = 25,
    ["mineral-aubergine-dirt-6"] = 25,
    ["mineral-aubergine-dirt-7"] = 25,
    ["mineral-aubergine-dirt-8"] = 25,
    ["mineral-aubergine-dirt-9"] = 25,
    ["mineral-aubergine-sand-1"] = 15,
    ["mineral-aubergine-sand-2"] = 15,
    ["mineral-aubergine-sand-3"] = 10,
    ["mineral-beige-dirt-1"] = 45,
    ["mineral-beige-dirt-2"] = 45,
    ["mineral-beige-dirt-3"] = 25,
    ["mineral-beige-dirt-4"] = 25,
    ["mineral-beige-dirt-5"] = 25,
    ["mineral-beige-dirt-6"] = 25,
    ["mineral-beige-dirt-7"] = 25,
    ["mineral-beige-dirt-8"] = 25,
    ["mineral-beige-dirt-9"] = 25,
    ["mineral-beige-sand-1"] = 10,
    ["mineral-beige-sand-2"] = 10,
    ["mineral-beige-sand-3"] = 10,
    ["mineral-black-dirt-1"] = 45,
    ["mineral-black-dirt-2"] = 45,
    ["mineral-black-dirt-3"] = 25,
    ["mineral-black-dirt-4"] = 25,
    ["mineral-black-dirt-5"] = 25,
    ["mineral-black-dirt-6"] = 25,
    ["mineral-black-dirt-7"] = 25,
    ["mineral-black-dirt-8"] = 25,
    ["mineral-black-dirt-9"] = 25,
    ["mineral-black-sand-1"] = 10,
    ["mineral-black-sand-2"] = 10,
    ["mineral-black-sand-3"] = 10,
    ["mineral-brown-dirt-1"] = 25,
    ["mineral-brown-dirt-2"] = 25,
    ["mineral-brown-dirt-3"] = 25,
    ["mineral-brown-dirt-4"] = 25,
    ["mineral-brown-dirt-5"] = 25,
    ["mineral-brown-dirt-6"] = 25,
    ["mineral-brown-dirt-7"] = 25,
    ["mineral-brown-dirt-8"] = 25,
    ["mineral-brown-dirt-9"] = 25,
    ["mineral-brown-sand-1"] = 10,
    ["mineral-brown-sand-2"] = 10,
    ["mineral-brown-sand-3"] = 10,
    ["mineral-cream-dirt-1"] = 25,
    ["mineral-cream-dirt-2"] = 25,
    ["mineral-cream-dirt-3"] = 25,
    ["mineral-cream-dirt-4"] = 25,
    ["mineral-cream-dirt-5"] = 25,
    ["mineral-cream-dirt-6"] = 25,
    ["mineral-cream-dirt-7"] = 25,
    ["mineral-cream-dirt-8"] = 25,
    ["mineral-cream-dirt-9"] = 25,
    ["mineral-cream-sand-1"] = 10,
    ["mineral-cream-sand-2"] = 10,
    ["mineral-cream-sand-3"] = 10,
    ["mineral-dustyrose-dirt-1"] = 25,
    ["mineral-dustyrose-dirt-2"] = 25,
    ["mineral-dustyrose-dirt-3"] = 25,
    ["mineral-dustyrose-dirt-4"] = 25,
    ["mineral-dustyrose-dirt-5"] = 25,
    ["mineral-dustyrose-dirt-6"] = 25,
    ["mineral-dustyrose-dirt-7"] = 25,
    ["mineral-dustyrose-dirt-8"] = 25,
    ["mineral-dustyrose-dirt-9"] = 25,
    ["mineral-dustyrose-sand-1"] = 10,
    ["mineral-dustyrose-sand-2"] = 10,
    ["mineral-dustyrose-sand-3"] = 10,
    ["mineral-grey-dirt-1"] = 25,
    ["mineral-grey-dirt-2"] = 25,
    ["mineral-grey-dirt-3"] = 25,
    ["mineral-grey-dirt-4"] = 25,
    ["mineral-grey-dirt-5"] = 25,
    ["mineral-grey-dirt-6"] = 25,
    ["mineral-grey-dirt-7"] = 25,
    ["mineral-grey-dirt-8"] = 25,
    ["mineral-grey-dirt-9"] = 25,
    ["mineral-grey-sand-1"] = 10,
    ["mineral-grey-sand-2"] = 10,
    ["mineral-grey-sand-3"] = 10,
    ["mineral-purple-dirt-1"] = 25,
    ["mineral-purple-dirt-2"] = 25,
    ["mineral-purple-dirt-3"] = 25,
    ["mineral-purple-dirt-4"] = 25,
    ["mineral-purple-dirt-5"] = 25,
    ["mineral-purple-dirt-6"] = 25,
    ["mineral-purple-dirt-7"] = 25,
    ["mineral-purple-dirt-8"] = 25,
    ["mineral-purple-dirt-9"] = 25,
    ["mineral-purple-sand-1"] = 10,
    ["mineral-purple-sand-2"] = 10,
    ["mineral-purple-sand-3"] = 10,
    ["mineral-red-dirt-1"] = 25,
    ["mineral-red-dirt-2"] = 25,
    ["mineral-red-dirt-3"] = 25,
    ["mineral-red-dirt-4"] = 25,
    ["mineral-red-dirt-5"] = 25,
    ["mineral-red-dirt-6"] = 25,
    ["mineral-red-dirt-7"] = 25,
    ["mineral-red-dirt-8"] = 25,
    ["mineral-red-dirt-9"] = 25,
    ["mineral-red-sand-1"] = 10,
    ["mineral-red-sand-2"] = 10,
    ["mineral-red-sand-3"] = 10,
    ["mineral-tan-dirt-1"] = 25,
    ["mineral-tan-dirt-2"] = 25,
    ["mineral-tan-dirt-3"] = 25,
    ["mineral-tan-dirt-4"] = 25,
    ["mineral-tan-dirt-5"] = 25,
    ["mineral-tan-dirt-6"] = 25,
    ["mineral-tan-dirt-7"] = 25,
    ["mineral-tan-dirt-8"] = 25,
    ["mineral-tan-dirt-9"] = 25,
    ["mineral-tan-sand-1"] = 10,
    ["mineral-tan-sand-2"] = 10,
    ["mineral-tan-sand-3"] = 10,
    ["mineral-violet-dirt-1"] = 25,
    ["mineral-violet-dirt-2"] = 25,
    ["mineral-violet-dirt-3"] = 25,
    ["mineral-violet-dirt-4"] = 25,
    ["mineral-violet-dirt-5"] = 25,
    ["mineral-violet-dirt-6"] = 25,
    ["mineral-violet-dirt-7"] = 25,
    ["mineral-violet-dirt-8"] = 25,
    ["mineral-violet-dirt-9"] = 25,
    ["mineral-violet-sand-1"] = 10,
    ["mineral-violet-sand-2"] = 10,
    ["mineral-violet-sand-3"] = 10,
    ["mineral-white-dirt-1"] = 25,
    ["mineral-white-dirt-2"] = 25,
    ["mineral-white-dirt-3"] = 25,
    ["mineral-white-dirt-4"] = 25,
    ["mineral-white-dirt-5"] = 25,
    ["mineral-white-dirt-6"] = 25,
    ["mineral-white-dirt-7"] = 25,
    ["mineral-white-dirt-8"] = 25,
    ["mineral-white-dirt-9"] = 25,
    ["mineral-white-sand-1"] = 10,
    ["mineral-white-sand-2"] = 10,
    ["mineral-white-sand-3"] = 10,
    ["vegetation-blue-grass-1"] = 70,
    ["vegetation-blue-grass-2"] = 70,
    ["vegetation-green-grass-2"] = 75,
    ["vegetation-green-grass-3"] = 85,
    ["vegetation-green-grass-4"] = 70,
    ["vegetation-mauve-grass-1"] = 70,
    ["vegetation-mauve-grass-2"] = 70,
    ["vegetation-olive-grass-1"] = 70,
    ["vegetation-olive-grass-2"] = 70,
    ["vegetation-orange-grass-1"] = 70,
    ["vegetation-orange-grass-2"] = 70,
    ["vegetation-purple-grass-1"] = 70,
    ["vegetation-purple-grass-2"] = 70,
    ["vegetation-red-grass-1"] = 70,
    ["vegetation-red-grass-2"] = 70,
    ["vegetation-turquoise-grass-1"] = 70,
    ["vegetation-turquoise-grass-2"] = 70,
    ["vegetation-violet-grass-1"] = 70,
    ["vegetation-violet-grass-2"] = 70,
    ["vegetation-yellow-grass-1"] = 70,
    ["vegetation-yellow-grass-2"] = 70,
    ["volcanic-blue-heat-1"] = 1,
    ["volcanic-blue-heat-2"] = 1,
    ["volcanic-blue-heat-3"] = 1,
    ["volcanic-blue-heat-4"] = 1,
    ["volcanic-green-heat-1"] = 1,
    ["volcanic-green-heat-2"] = 1,
    ["volcanic-green-heat-3"] = 1,
    ["volcanic-green-heat-4"] = 1,
    ["volcanic-orange-heat-1"] = 1,
    ["volcanic-orange-heat-2"] = 1,
    ["volcanic-orange-heat-3"] = 1,
    ["volcanic-orange-heat-4"] = 1,
    ["volcanic-purple-heat-1"] = 1,
    ["volcanic-purple-heat-2"] = 1,
    ["volcanic-purple-heat-3"] = 1,
    ["volcanic-purple-heat-4"] = 1,
    ["landfill"] = 1,
}
local fertility = M.fertility

-- Build local lookups once per script load, never per scan or per growth tick.
-- Colour selects the tree population; the original green target still sets the grade.
local standard, rich = "vegetation-green-grass-3", "vegetation-green-grass-1"
local targets = {[standard] = {}, [rich] = {}}
local meadows = prototypes.mod_data["pab-meadows"]
if meadows then
    local function bind(name, source, grade)
        if not prototypes.tile[name] then return false end
        -- An existing meadow keeps its rank even if a mod removes its local
        -- species. In that case use the original green pool, including for new work.
        fertility[name] = fertility[grade]
        local weights = terrains[source]
        if weights then
            for tree in pairs(weights) do
                if prototypes.entity[tree] then
                    terrains[name] = weights
                    return true
                end
            end
        end
        terrains[name] = terrains[grade]
        return false
    end
    for _, row in pairs(meadows.data) do
        local ordinary = bind(row.standard, row.base_standard, standard)
        local advanced = bind(row.rich, row.base_rich, rich)
        if ordinary and advanced and row.sources[1] then
            for _, source in ipairs(row.sources) do
                targets[standard][source] = row.standard
                targets[rich][source] = row.rich
            end
            targets[rich][row.standard] = row.rich
        end
    end
end

function M.fertilized_tile(current, target)
    local regional = targets[target]
    return regional and regional[current] or target
end

-- Due ticks are processed every PROCESS_INTERVAL ticks. A larger gap since the last run
-- (old save, missing marker) makes one pass over all due ticks instead of a tick loop.
local PROCESS_INTERVAL = 60
M.PROCESS_INTERVAL = PROCESS_INTERVAL
local MAX_TICK_LOOP = 600

-- Settings used for the different grow stages
local stage_settings = {
    [1] = {
        fertilizer = { max = 1500, penalty = 3000, factor = 30 },
        default = { max = 1500, penalty = 6000, factor = 30 },
    },
    [2] = {
        fertilizer = { max = 1000, penalty = 2000, factor = 20 },
        default = { max = 1500, penalty = 6000, factor = 30 },
    },
    [3] = {
        fertilizer = { max = 1000, penalty = 2000, factor = 20 },
        default = { max = 1500, penalty = 6000, factor = 30 },
    },
}


------------------------------------------------------------------------------------
-- Prototype-derived look-ups (identical on every client)
------------------------------------------------------------------------------------
-- Our growing trees: name -> grow stage
M.bio_trees = {}
for name in pairs(prototypes.get_entity_filtered({ { filter = "type", type = "tree" } })) do
    local stage = name:match("^bio%-tree%-.+%-(%d)$")
    if stage then
        M.bio_trees[name] = tonumber(stage)
    end
end

-- Name of the tree used for a grow stage; the final tree if there is no such stage.
local stage_names = {}
local function stage_name(final_tree, stage)
    local names = stage_names[final_tree]
    if not names then
        names = {}
        for i = 1, 4 do
            local name = "bio-tree-" .. final_tree .. "-" .. i
            names[i] = prototypes.entity[name] and name or false
        end
        stage_names[final_tree] = names
    end
    return names[stage] or final_tree
end

-- Weighted choice of the tree that grows on a tile. Only trees that exist in the game
-- take part; the probability of a tree is its weight / the sum of these weights.
local choices = {}
local function random_tree(tile_name)
    local choice = choices[tile_name]
    if choice == nil then
        choice = false
        local weights = terrains[tile_name]
        if weights then
            local names = {}
            for tree in pairs(weights) do
                if prototypes.entity[tree] then
                    names[#names + 1] = tree
                end
            end
            table.sort(names)
            if names[1] then
                local cumulative, total = {}, 0
                for i, tree in ipairs(names) do
                    total = total + weights[tree]
                    cumulative[i] = total
                end
                choice = { names = names, cumulative = cumulative, total = total }
            end
        end
        choices[tile_name] = choice
    end
    if not choice then
        return
    end

    local roll = math.random(choice.total)
    local cumulative = choice.cumulative
    for i = 1, #cumulative do
        if roll <= cumulative[i] then
            return choice.names[i]
        end
    end
end
M.random_tree = random_tree

-- Tiles that can't be changed by fertilizer. Value: products of mining the tile (the
-- player/robot got them back when fertilizer was placed on it) or true.
local barren_tile_patterns = {
    ".*concrete.*",
    ".*stone%-path.*",
    "^bi%-solar%-mat$",
    "^bi%-wood%-floor$",
    -- Paranoidal: Angels floors (clay and concrete bricks, bio tiles)
    ".*brick.*",
    "^angels%-bio%-tile$",
}
local barren_tiles
function M.get_barren_tiles()
    if not barren_tiles then
        barren_tiles = {}
        for tile_name, tile in pairs(prototypes.tile) do
            for _, pattern in ipairs(barren_tile_patterns) do
                if tile_name:match(pattern) then
                    barren_tiles[tile_name] = tile.mineable_properties.products or true
                    break
                end
            end
        end
    end
    return barren_tiles
end


------------------------------------------------------------------------------------
-- Helpers
------------------------------------------------------------------------------------
-- Fertility at a position: value (1 for unlisted tiles), whether the tile is listed
local function tile_fertility(surface, position)
    local value = fertility[surface.get_tile(position.x, position.y).name]
    return value or 1, value ~= nil
end

------------------------------------------------------------------------------------
-- Position index: finds the entry of a removed seedling/tree without scanning all
-- entries.
------------------------------------------------------------------------------------
local TABLES = { "tree_growing", "tree_growing_stage_1", "tree_growing_stage_2", "tree_growing_stage_3",
    "tree_growing_stage_4" }

local function pos_key(position)
    return position.x .. "," .. position.y
end

local function build_index(bi)
    local index = {}
    for _, name in ipairs(TABLES) do
        local by_surface = {}
        index[name] = by_surface
        for tick, bucket in pairs(bi[name] or {}) do
            for _, data in pairs(bucket) do
                local surface = data.surface
                if surface and surface.valid and data.position then
                    local keys = by_surface[surface.index]
                    if not keys then
                        keys = {}
                        by_surface[surface.index] = keys
                    end
                    local key = pos_key(data.position)
                    if not keys[key] or keys[key] < tick then
                        keys[key] = tick
                    end
                end
            end
        end
    end
    bi.tree_index = index
    return index
end

local function get_index(bi)
    return bi.tree_index or build_index(bi)
end

local function index_drop(bi, name, data, tick)
    local surface = data.surface
    if not surface.valid then
        return
    end
    local keys = get_index(bi)[name][surface.index]
    local key = pos_key(data.position)
    if keys and keys[key] == tick then
        keys[key] = nil
    end
end

local function schedule(name, data, create_tree, note_deadline)
    if create_tree then
        local tree = data.surface.create_entity({ name = data.tree_name, position = data.position, force = "neutral", quality = data.planted_quality })
        if not tree then
            return
        end
        -- The entry keeps the actual position of the tree (the index and removal use it).
        if data.tree_name == data.final_tree then return end -- terminal species has no young form
        data.tree = tree
        local p = tree.position
        data.position = { x = p.x, y = p.y }
    end
    local bi = storage.bi
    local tab = bi[name]
    local bucket = tab[data.time]
    if bucket then
        bucket[#bucket + 1] = data
    else
        tab[data.time] = { data }
        if note_deadline then note_deadline(data.time) end
    end
    local by_surface = get_index(bi)[name]
    local surface_index = data.surface.index
    local keys = by_surface[surface_index]
    if not keys then
        keys = {}
        by_surface[surface_index] = keys
    end
    keys[pos_key(data.position)] = data.time
end

-- Old saves have only a position and deadline. Bind a sole compatible candidate
-- once, on a writable path; never repeat a coordinate lookup when a deadline fires.
-- An observed new planting/removal is not evidence that the old plant survived.
local function bind_old_seedlings(bi, changed)
    if bi.seed_entities_bound then return end
    local sites = {}
    for _, bucket in pairs(bi.tree_growing or {}) do
        for _, row in pairs(bucket) do
            if row.surface and row.surface.valid and row.position then
                local sid = row.surface.index
                local keys = sites[sid] or {}; sites[sid] = keys
                local key = pos_key(row.position)
                if keys[key] ~= nil then keys[key] = false else keys[key] = row end
            end
        end
    end
    for sid, keys in pairs(sites) do
        for key, row in pairs(keys) do
            if row and row.seed == nil and not (changed and changed.surface.index == sid and pos_key(changed.position) == key) then
                local selected
                for _, e in pairs(row.surface.find_entities_filtered{
                    name = {"seedling", "seedling-2", "seedling-3"}, position = row.position,
                }) do
                    local p = e.position
                    if p.x == row.position.x and p.y == row.position.y then
                        if selected then selected = nil; break end
                        selected = e
                    end
                end
                if selected and (row.seed_bomb or selected.name == "seedling") then row.seed = selected end
            end
        end
    end
    bi.seed_entities_bound = true
end

local function plant_seed(entity, tick, t_base, t_penalty, seed_bomb)
    local surface = entity.surface
    bind_old_seedlings(storage.bi, entity)
    local p = entity.position
    local position = { x = p.x, y = p.y }
    -- Things will grow faster on fertile than on barren tiles
    -- (No penalty for tiles with maximum fertility)
    local value = tile_fertility(surface, position)
    local grow_time = math.max(1, math.random(t_base) + t_penalty - (40 * value))
    schedule("tree_growing", {
        position = position,
        time = tick + grow_time,
        surface = surface,
        seed_bomb = seed_bomb,
        seed = entity,
    })
end

-- A seedling was planted by a player or a robot
function M.seed_planted(entity, tick)
    plant_seed(entity, tick, 1000, 4000, false)
end

-- A seedling was created by a seed bomb
function M.seed_planted_trigger(entity, tick)
    plant_seed(entity, tick, 2000, 6000, true)
end

-- A seedling was planted by a terraformer
function M.seed_planted_arboretum(entity, tick)
    plant_seed(entity, tick, 2000, 6000, false)
end


------------------------------------------------------------------------------------
-- Grow stages
------------------------------------------------------------------------------------
local function grow_first_stage(data, tick, note_deadline)
    local surface = data.surface
    if not surface.valid then
        return
    end
    local position = data.position
    local seed_bomb = data.seed_bomb

    local seed = data.seed
    if not (seed and seed.valid and seed.surface == surface) then return end
    local p = seed.position
    if p.x ~= position.x or p.y ~= position.y then return end
    local quality = seed.quality.name -- read from the actual plant, before destroying it
    local seedling = seed.name == "seedling" and seed
    local seedling_2 = seed_bomb and seed.name == "seedling-2" and seed
    local seedling_3 = seed_bomb and seed.name == "seedling-3" and seed

    local tile_name = surface.get_tile(position.x, position.y).name
    -- fertility will be 1 if terrain type is not listed above, so very small chance to grow.
    local value = fertility[tile_name]
    local fertile = value ~= nil
    value = value or 1
    -- Random value. Tree will grow if this value is smaller than the 'Fertility' value
    local growth_chance = math.random(100)

    local tree_name
    if seedling or seedling_2 or seedling_3 then
        tree_name = random_tree(tile_name)
    end

    if seedling then
        seedling.destroy()
        if tree_name and fertile and not seed_bomb and
            surface.can_place_entity({ name = tree_name, position = position, force = "neutral" }) and
            growth_chance <= (value + 5) then
            -- Trees will grow faster on fertile than on barren tiles
            local grow_time = math.max(1, math.random(2000) + 4000 - (40 * value))
            schedule("tree_growing_stage_1", {
                tree_name = stage_name(tree_name, 1),
                final_tree = tree_name,
                planted_quality = quality,
                position = position,
                time = tick + grow_time,
                surface = surface,
            }, true, note_deadline)
        end
    end

    if seed_bomb then
        if seedling_2 then
            seedling_2.destroy()
        end
        if seedling_3 then
            seedling_3.destroy()
        end
        if fertile and tree_name then
            local new_tree = { name = tree_name, position = position, force = "neutral" }
            if surface.can_place_entity(new_tree) and growth_chance <= value then
                new_tree.quality = quality
                surface.create_entity(new_tree)
            end
        end
    end
end

-- A new deadline belongs to the actual plant, not a later replacement at the same spot.
-- Older rows had only a name and a position; their current plant supplies the quality.
local function growing_tree(data)
    local tree = data.tree
    if not tree and not data.planted_quality then tree = data.surface.find_entity(data.tree_name, data.position) end
    if tree and tree.valid and tree.surface == data.surface and tree.name == data.tree_name then
        local p = tree.position
        if p.x == data.position.x and p.y == data.position.y then return tree end
    end
end

local function growth_quality(data, tree)
    local q = data.planted_quality
    return q and prototypes.quality[q] and q or tree.quality.name
end

local function grow_last_stage(data)
    local surface = data.surface
    if not surface.valid then
        return
    end
    local position = data.position
    local tree = growing_tree(data)
    if tree then
        local quality = growth_quality(data, tree)
        tree.destroy()
        -- fertility will be 1 if terrain type not listed above, so very small change to grow.
        local value, fertile = tile_fertility(surface, position)
        -- Random value. Tree will grow if this value is smaller than the 'Fertility' value
        local growth_chance = math.random(100)
        --- Convert growing tree to fully grown tree
        if fertile or growth_chance <= value then
            surface.create_entity({ name = data.final_tree, position = position, force = "neutral", quality = quality })
        end
    end
end

local function grow_stage(data, stage, tick, note_deadline)
    if data.tree_name == data.final_tree then return end -- old pending terminal entry
    if stage == 4 then
        return grow_last_stage(data)
    end
    local surface = data.surface
    if not surface.valid then
        return
    end
    local position = data.position
    local tree = growing_tree(data)
    if not tree then
        return
    end
    local quality = growth_quality(data, tree)
    tree.destroy()

    local final_tree = data.final_tree
    local value, fertile = tile_fertility(surface, position)
    local next_stage = stage + 1
    local next_name = stage_name(final_tree, next_stage)

    if surface.can_place_entity({ name = next_name, position = position, force = "neutral" }) then
        if next_name == final_tree then
            -- Tree reached final stage
            surface.create_entity({ name = final_tree, position = position, force = "neutral", quality = quality })
        else
            -- Trees will grow faster on fertile than on barren tiles!
            local s = stage_settings[stage][fertile and "fertilizer" or "default"]
            local grow_time = math.max(1, math.random(s.max) + s.penalty - (s.factor * value))
            schedule("tree_growing_stage_" .. next_stage, {
                tree_name = next_name,
                final_tree = final_tree,
                planted_quality = quality,
                position = position,
                time = (data.time or tick) + grow_time,
                surface = surface,
            }, true, note_deadline)
        end
    end
end


------------------------------------------------------------------------------------
-- Processing of due ticks
------------------------------------------------------------------------------------
-- New entries are always due later than the entry that created them, so processing
-- the ticks in ascending order handles every entry exactly once.
local function process_tick(bi, tick, note_deadline)
    local bucket = bi.tree_growing[tick]
    if bucket then
        bi.tree_growing[tick] = nil
        for _, data in pairs(bucket) do
            index_drop(bi, "tree_growing", data, tick)
            grow_first_stage(data, tick, note_deadline)
        end
    end
    for stage = 1, 4 do
        local name = TABLES[stage + 1]
        local tab = bi[name]
        bucket = tab[tick]
        if bucket then
            tab[tick] = nil
            for _, data in pairs(bucket) do
                index_drop(bi, name, data, tick)
                grow_stage(data, stage, tick, note_deadline)
            end
        end
    end
end

-- Only the sparse catch-up path needs a heap. A stage can schedule a new deadline
-- between two already queued ticks; drain it before the later tree draws from the RNG.
local function catch_up(bi, now)
    local heap, queued = {}, {}
    local function add(tick)
        if tick > now or queued[tick] then return end
        queued[tick] = true
        local i = #heap + 1
        while i > 1 do
            local parent = math.floor(i / 2)
            if heap[parent] <= tick then break end
            heap[i], i = heap[parent], parent
        end
        heap[i] = tick
    end
    for _, name in ipairs(TABLES) do
        for tick in pairs(bi[name]) do add(tick) end
    end
    while heap[1] do
        local tick, tail = heap[1], table.remove(heap)
        if heap[1] then
            local i, size = 1, #heap
            while 2 * i <= size do
                local child = 2 * i
                if child < size and heap[child + 1] < heap[child] then child = child + 1 end
                if tail <= heap[child] then break end
                heap[i], i = heap[child], child
            end
            heap[i] = tail
        end
        queued[tick] = nil
        process_tick(bi, tick, add)
    end
end

function M.process(now)
    local bi = storage.bi
    if not (bi and bi.tree_growing) then
        return
    end
    bind_old_seedlings(bi)
    local last = bi.tree_tick
    bi.tree_tick = now

    if not (next(bi.tree_growing) or next(bi.tree_growing_stage_1) or next(bi.tree_growing_stage_2) or
            next(bi.tree_growing_stage_3) or next(bi.tree_growing_stage_4)) then
        return
    end

    if last and last < now and now - last <= MAX_TICK_LOOP then
        for tick = last + 1, now do
            process_tick(bi, tick)
        end
    else
        catch_up(bi, now)
    end
end

function M.on_nth_tick(event)
    M.process(event.tick)
end


------------------------------------------------------------------------------------
-- A seedling or a growing tree has been removed: forget it.
------------------------------------------------------------------------------------
function M.removed(entity)
    local bi = storage.bi
    local name = entity.name
    local tab_name
    if name == "seedling" or name == "seedling-2" or name == "seedling-3" then
        bind_old_seedlings(bi, entity)
        tab_name = "tree_growing"
    else
        local stage = M.bio_trees[name]
        tab_name = stage and TABLES[stage + 1]
    end
    if not tab_name then
        return false
    end
    local surface_index = entity.surface.index
    local keys = get_index(bi)[tab_name][surface_index]
    local position = entity.position
    local key = pos_key(position)
    local tick = keys and keys[key]
    if not tick then
        return false
    end
    local tab = bi[tab_name]
    local bucket = tab[tick]
    if not bucket then
        return false
    end
    local x, y = position.x, position.y
    for i = #bucket, 1, -1 do
        local data = bucket[i]
        local p, surface = data.position, data.surface
        if p.x == x and p.y == y and surface.valid and surface.index == surface_index and
                (tab_name ~= "tree_growing" or data.seed == entity) and (not data.planted_quality or data.tree == entity) then
            keys[key] = nil
            table.remove(bucket, i)
            if not bucket[1] then
                tab[tick] = nil
            end
            return true
        end
    end
    return false
end


-- A surface was deleted or cleared: forget the entries on it (and of deleted surfaces).
function M.surface_removed(surface_index)
    local bi = storage.bi
    if not (bi and bi.tree_growing) then
        return
    end
    for _, name in ipairs(TABLES) do
        local tab = bi[name]
        for tick, bucket in pairs(tab) do
            for i = #bucket, 1, -1 do
                local surface = bucket[i].surface
                if not surface.valid or surface.index == surface_index then
                    table.remove(bucket, i)
                end
            end
            if not bucket[1] then
                tab[tick] = nil
            end
        end
    end
    build_index(bi)
end


------------------------------------------------------------------------------------
-- on_init / on_configuration_changed / migration
------------------------------------------------------------------------------------
-- Entries of deleted surfaces or of removed tree prototypes (e.g. after a tree mod has
-- been removed) are dropped. Returns the number of dropped entries.
function M.setup_storage()
    local bi = storage.bi
    bi.tree_growing = bi.tree_growing or {}
    for stage = 1, 4 do
        bi["tree_growing_stage_" .. stage] = bi["tree_growing_stage_" .. stage] or {}
    end

    local entity_prototypes = prototypes.entity
    local function valid(data, needs_trees)
        if not (data.surface and data.surface.valid and data.position and data.time) then
            return false
        end
        if not needs_trees then
            return true
        end
        return (data.tree_name and entity_prototypes[data.tree_name] and
            data.final_tree and entity_prototypes[data.final_tree]) and true or false
    end

    local removed = 0
    local function clean(tab, needs_trees)
        for tick, bucket in pairs(tab) do
            for i = #bucket, 1, -1 do
                if not valid(bucket[i], needs_trees) then
                    table.remove(bucket, i)
                    removed = removed + 1
                end
            end
            if not bucket[1] then
                tab[tick] = nil
            end
        end
    end
    clean(bi.tree_growing, false)
    for stage = 1, 4 do
        clean(bi["tree_growing_stage_" .. stage], true)
    end
    build_index(bi)
    return removed
end

return M

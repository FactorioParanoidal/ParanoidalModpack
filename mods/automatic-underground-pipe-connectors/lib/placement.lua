local stock = require("lib.stock")
local tiles = require("lib.tiles")
local undo = require("lib.undo")
local placement = {}

local function tile_ghost(plan, prototype)
    plan.ghost = true
    plan.layers[#plan.layers + 1] = {
        name = "tile-ghost", inner_name = prototype.name, position = plan.position,
        force = plan.force, player = plan.player.index, raise_built = false,
        create_build_effect_smoke = true, build_check_type = defines.build_check_type.script_ghost,
    }
end

-- Plan against the actual substrate and any existing friendly tile ghosts. Never
-- lay an ordinary cover just because a buildable tile has a default paving choice.
local function prepare_ground(plan, endpoint, inventory)
    local surface, position = plan.surface, plan.position
    local base = surface.get_tile(position[1], position[2])
    local planned, allowed = tiles.planned_surface(surface, position, plan.force, base.prototype)
    if not allowed then return false end
    local top = planned or base.prototype
    if planned and tiles.tile_name_blocks_entity(base.name, plan.pipe) then plan.ghost = true end
    local top_name = top.name
    if not tiles.tile_name_blocks_entity(top_name, plan.pipe) then return true end
    if not tiles.tile_is_meltable(top_name) then
        -- Never replace an unrelated plan or put a third layer above it.
        if planned then return false end
        local cover = tiles.cover_tile_for(surface, plan.force, top, plan.pipe)
        if not cover then return false end
        tile_ghost(plan, cover)
        top = cover
        local cover_name = cover.name
        if not tiles.tile_is_meltable(cover_name) or not tiles.tile_name_blocks_entity(cover_name, plan.pipe) then return true end
    end
    if planned then plan.ghost = true end
    local foundation = surface.get_tile(endpoint.position)
    local function grade(name, candidate)
        return stock.quality(inventory, name, nil, stock.price(candidate, name))
    end
    local cover, quality = tiles.find_melt_cover_tile(surface, plan.force, top, foundation,
        inventory and grade or nil, plan.pipe)
    if not cover then return false end
    if not plan.ghost and not plan.free and quality then
        local name = tiles.tile_item_name(cover.name)
        -- The same physical stack cannot pay twice, even for a custom dual-use item.
        if name ~= plan.item then
            plan.cover_stock = stock.reserve(inventory, name, quality, stock.price(cover, name))
        end
    end
    if plan.ghost or (not plan.free and not plan.cover_stock) then
        tile_ghost(plan, cover)
    else
        plan.before = tiles.save_tile_state(base)
        plan.tile = {name = cover.name, position = base.position}
    end
    return true
end

local function free_slot(plan, definition)
    local matching_ghost = false
    for _, occupant in pairs(plan.surface.find_entities{plan.position, plan.position}) do
        local kind = occupant.type
        if kind == "entity-ghost" then
            if plan.ghost or matching_ghost or occupant.force ~= plan.force or occupant.ghost_name ~= plan.pipe
                or occupant.quality.name ~= definition.quality then return false end
            local tags = occupant.tags
            if tags and next(tags) then return false end
            matching_ghost = true
        elseif kind ~= "tile-ghost" then
            if plan.ghost or kind == "pipe" or kind == "pipe-to-ground" then return false end
        end
    end
    return matching_ghost or not plan.surface.can_fast_replace(definition)
end

local function commit(plan, definition)
    local surface, player = plan.surface, plan.player
    local created, changed_tile = {}, false
    local history = (#plan.layers > 0 or plan.tile) and undo.save_undo_state(player)
    local function rollback(pipe)
        if pipe and pipe.valid then pipe.destroy() end
        for i = #created, 1, -1 do
            local ghost = created[i]
            if ghost.valid then ghost.destroy() end
        end
        if changed_tile and surface.valid then tiles.restore_tile_state(surface, plan.before, true) end
        if history and player.valid then undo.restore_undo_state(player, history) end
    end
    -- Keep event handlers out of the speculative part of this operation. Layer
    -- legality is tested only once the immediately preceding substrate exists.
    for _, layer in ipairs(plan.layers) do
        if not surface.can_place_entity(layer) then return rollback() end
        local ghost = surface.create_entity(layer)
        if not (ghost and ghost.valid) then return rollback() end
        created[#created + 1] = ghost
    end
    if plan.tile then
        surface.set_tiles({plan.tile}, true, "abort_on_collision", false, false, player)
        changed_tile = surface.get_tile(plan.tile.position).name == plan.tile.name
        if not changed_tile then return rollback() end
    end
    if not surface.can_place_entity(definition) then return rollback() end
    local pipe = surface.create_entity(definition)
    if not (pipe and pipe.valid) then return rollback() end
    if not (stock.available(plan.pipe_stock) and stock.available(plan.cover_stock)) then return rollback(pipe) end
    if plan.pipe_stock and pipe.health then pipe.health = math.max(1, plan.pipe_stock.health * pipe.max_health) end
    stock.consume(plan.cover_stock)
    stock.consume(plan.pipe_stock)
    -- Other mods may destroy or replace part of the build during notification.
    -- At this point payment is final: never debit or undo a second time.
    for _, ghost in ipairs(created) do
        if ghost.valid then script.raise_script_built{entity = ghost} end
    end
    if changed_tile and surface.valid then
        script.raise_script_set_tiles{surface_index = surface.index, tiles = {plan.tile}}
    end
    if pipe.valid then script.raise_script_built{entity = pipe} end
end

function placement.connect(player, endpoint, position, entry, planned)
    local inventory = player.get_main_inventory()
    local preferred = endpoint.quality.name
    local plan = {
        player = player, surface = endpoint.surface, force = endpoint.force, position = position,
        pipe = entry.entity, item = entry.item, ghost = planned, layers = {},
        free = player.controller_type == defines.controllers.editor,
    }
    if not plan.ghost and not plan.free then
        local count = stock.price(prototypes.entity[entry.entity], entry.item)
        local quality = stock.quality(inventory, entry.item, preferred, count)
        plan.pipe_stock = stock.reserve(inventory, entry.item, quality, count)
        plan.ghost = not plan.pipe_stock
    end
    if not prepare_ground(plan, endpoint, inventory) then return end
    if plan.ghost then plan.pipe_stock, plan.cover_stock = nil, nil end
    local definition = {
        name = plan.ghost and "entity-ghost" or entry.entity,
        inner_name = plan.ghost and entry.entity or nil,
        position = position, force = plan.force, player = player.index,
        quality = plan.pipe_stock and plan.pipe_stock.quality or preferred,
        build_check_type = plan.ghost and defines.build_check_type.script_ghost or defines.build_check_type.manual,
        raise_built = false, create_build_effect_smoke = true, spawn_decorations = true,
    }
    if free_slot(plan, definition) then commit(plan, definition) end
end

return placement

--- Choosing and placing the ground a connector pipe needs underneath it.
local tiles = {}

--- Find the item that places a tile, remembering the answer in `storage.tile_lookup`
---@param tile_name string
---@return string|false item_name `false` when no item places this tile
local function tile_item_name(tile_name)
    storage.tile_lookup = storage.tile_lookup or {}
    local cover_item_name = storage.tile_lookup[tile_name]
    if cover_item_name == nil then
        cover_item_name = false
        local items_to_place_this = prototypes.tile[tile_name].items_to_place_this
        if items_to_place_this and items_to_place_this[1] then
            cover_item_name = items_to_place_this[1].name
        end
        storage.tile_lookup[tile_name] = cover_item_name
    end
    return cover_item_name
end

--- Could this tile exist as a tile ghost at all? Some cannot, and asking
--- can_place_entity about one is an error rather than a false: Warptorio names
--- empty-space as the cover for every tile it makes destructible, and the engine
--- answers "empty-space can not be part a tile ghost" by taking the mod down. A tile
--- no item places could never be built from a ghost either, so both are asked here.
---@param tile_prototype LuaTilePrototype?
---@return boolean
local function tile_can_be_ghosted(tile_prototype)
    if not tile_prototype then return false end
    if tile_prototype.can_be_part_of_blueprint == false then return false end
    return tile_item_name(tile_prototype.name) ~= false
end

--- Is this tile in the way of an entity, so that something has to be laid over it first?
--- Not the same question as whether the tile names a cover tile. `default_cover_tile` only
--- says which tile to use *if* the player wants to pave, and modded ground tiles set it while
--- staying perfectly buildable. Vanilla only ever sets it on water, lava and oil ocean, which
--- are unbuildable anyway, so the difference between the two questions has never shown up there.
---@param tile_prototype LuaTilePrototype
---@param entity_prototype LuaEntityPrototype
---@return boolean
local function tile_blocks_entity(tile_prototype, entity_prototype)
    local entity_layers = entity_prototype.collision_mask.layers
    for layer in pairs(tile_prototype.collision_mask.layers) do
        if entity_layers[layer] then return true end
    end
    return false
end

-- Answers derived only from prototypes, which cannot change while the game runs. Kept outside
-- `storage` on purpose: every peer computes the same values, so the cache cannot desync.
---@type table<string, table<string, boolean>>
local blocks_cache = {}
---@type table<string, boolean>
local meltable_cache = {}

--- `tile_blocks_entity` by name, remembered: collision masks are copied into a new table on
--- every read, and this is asked on every connector placement.
---@param tile_name string
---@param entity_name string
---@return boolean
local function tile_name_blocks_entity(tile_name, entity_name)
    local by_tile = blocks_cache[entity_name]
    if not by_tile then
        by_tile = {}
        blocks_cache[entity_name] = by_tile
    end
    local blocks = by_tile[tile_name]
    if blocks == nil then
        blocks = tile_blocks_entity(prototypes.tile[tile_name], prototypes.entity[entity_name])
        by_tile[tile_name] = blocks
    end
    return blocks
end

--- Does a tile have the meltable collision layer, which a pipe collides with?
---@param tile_name string
---@return boolean
local function tile_is_meltable(tile_name)
    local meltable = meltable_cache[tile_name]
    if meltable == nil then
        meltable = prototypes.tile[tile_name].collision_mask.layers.meltable == true
        meltable_cache[tile_name] = meltable
    end
    return meltable
end

--- Would the game let a player place `cover_tile_prototype` on top of `target_tile_prototype`?
--- `place_as_tile.condition` is an exclusion mask: the target must have none of its layers.
---@param cover_tile_prototype LuaTilePrototype
---@param target_tile_prototype LuaTilePrototype
---@return boolean
local function tile_can_cover(cover_tile_prototype, target_tile_prototype)
    local cover_item_name = tile_item_name(cover_tile_prototype.name)
    if not cover_item_name then return false end
    local place_as_tile_result = prototypes.item[cover_item_name].place_as_tile_result
    if not place_as_tile_result or place_as_tile_result.result.name ~= cover_tile_prototype.name then return false end
    local blocked = false
    local target_layers
    for layer in pairs(place_as_tile_result.condition.layers) do
        target_layers = target_layers or target_tile_prototype.collision_mask.layers
        if target_layers[layer] then
            blocked = true
            break
        end
    end
    -- nothing in the base game sets `invert`, so this reading of it is untested
    if place_as_tile_result.invert then blocked = not blocked end
    if blocked then return false end
    -- when the item names the tiles it may be placed on, the target has to be one of them
    local tile_condition = place_as_tile_result.tile_condition
    if tile_condition and #tile_condition > 0 then
        local target_name = target_tile_prototype.name
        for _, allowed_tile_prototype in pairs(tile_condition) do
            if allowed_tile_prototype.name == target_name then return true end
        end
        return false
    end
    return true
end

--- Find the tile that covers another tile, if any.
--- A per-force override set by another mod wins over the tile prototype's own default,
--- but only while it names something that could actually be laid down *here*. Both
--- questions have to be asked: a cover can be perfectly buildable in general and still
--- be illegal on this particular ground, and ordering a ghost of it leaves the player
--- with a connector that can never be finished.
---@param surface LuaSurface
---@param force LuaForce
---@param tile_prototype LuaTilePrototype
---@return LuaTilePrototype?
local function cover_tile_for(surface, force, tile_prototype, pipe_name)
    ---@param candidate LuaTilePrototype?
    ---@return boolean
    local function usable(candidate)
        return candidate ~= nil
            and tile_can_be_ghosted(candidate)
            and tile_can_cover(candidate, tile_prototype)
            and (not pipe_name or tile_is_meltable(candidate.name) or not tile_name_blocks_entity(candidate.name, pipe_name))
    end
    local override = surface.get_default_cover_tile(force, tile_prototype)
    if usable(override) then return override end
    local default_cover = tile_prototype.default_cover_tile
    if usable(default_cover) then return default_cover end
    return nil
end

--- Find a tile to cover a meltable tile with, so that a pipe can sit on it.
--- Nothing in the prototypes nominates one, so fall back through increasingly weak guesses.
---@param surface LuaSurface
---@param force LuaForce
---@param target_tile_prototype LuaTilePrototype The meltable tile in the way
---@param underground_tile LuaTile The ground the underground pipe that triggered us is standing on
---@param stock_quality (fun(item_name: string, candidate: LuaTilePrototype): string?)?
---@param pipe_name string?
---@return LuaTilePrototype?, string? quality
local function find_melt_cover_tile(surface, force, target_tile_prototype, underground_tile, stock_quality, pipe_name)
    ---@param candidate LuaTilePrototype?
    ---@return boolean
    local function usable(candidate)
        return candidate ~= nil
            and not tile_is_meltable(candidate.name)
            and (not pipe_name or not tile_name_blocks_entity(candidate.name, pipe_name))
            and tile_can_be_ghosted(candidate)
            and tile_can_cover(candidate, target_tile_prototype)
    end

    local function grade(candidate)
        return stock_quality and stock_quality(tile_item_name(candidate.name), candidate) or nil
    end

    -- Keep the stronger choices ahead of availability: explicit force override,
    -- a matching foundation, then the prototype's own default.
    local override = surface.get_default_cover_tile(force, target_tile_prototype)
    if usable(override) then return override, grade(override) end
    local foundation = underground_tile.prototype
    if usable(foundation) then return foundation, grade(foundation) end
    local default = target_tile_prototype.default_cover_tile
    if usable(default) then return default, grade(default) end

    local carried, carried_grade, any
    for name, candidate in pairs(prototypes.tile) do
        -- Once a stocked tile wins, only a lexically earlier name can replace it.
        -- Still visit every usable candidate so tile_lookup is populated as before.
        if usable(candidate) and (not carried or name < carried.name) then
            local quality = grade(candidate)
            if quality then
                carried, carried_grade = candidate, quality
            elseif not any or name < any.name then
                any = candidate
            end
        end
    end
    return carried or any, carried_grade
end

--- The ground at a position, captured well enough to put it back exactly as it was
---@alias TileState { position: TilePosition, name: string, hidden_tile: string?, double_hidden_tile: string? }

---@param tile LuaTile
---@return TileState
local function save_tile_state(tile)
    return {
        position = tile.position,
        name = tile.name,
        hidden_tile = tile.hidden_tile,
        double_hidden_tile = tile.double_hidden_tile,
    }
end

--- Put the ground back the way `save_tile_state` found it, quietly: no events, no undo entry, no items
---@param surface LuaSurface
---@param tile_state TileState
---@param correct_tiles boolean Only worth doing if the tile was visible to the player in the meantime
local function restore_tile_state(surface, tile_state, correct_tiles)
    surface.set_tiles(
        { { name = tile_state.name, position = tile_state.position } },
        correct_tiles, false, false, false )
    surface.set_hidden_tile( tile_state.position, tile_state.hidden_tile )
    surface.set_double_hidden_tile( tile_state.position, tile_state.double_hidden_tile )
end

-- A planned platform and a planned pavement may occupy the same cell. The
-- order returned by an area query is not the order of the layers. Only accept
-- an unambiguous stack that belongs to the triggering force.
function tiles.planned_surface(surface, position, force, base)
    local lower, upper
    for _, ghost in pairs(surface.find_entities_filtered{name = "tile-ghost", position = position}) do
        if ghost.force ~= force then return nil, false end
        local tile = ghost.ghost_prototype
        if not tile_can_be_ghosted(tile) then return nil, false end
        if tile_is_meltable(tile.name) then
            if lower and lower.name ~= tile.name then return nil, false end
            lower = tile
        else
            if upper and upper.name ~= tile.name then return nil, false end
            upper = tile
        end
    end
    if lower and not tile_can_cover(lower, base) then return nil, false end
    if upper and not tile_can_cover(upper, lower or base) then return nil, false end
    return upper or lower, true
end

tiles.tile_item_name = tile_item_name
tiles.tile_can_be_ghosted = tile_can_be_ghosted
tiles.cover_tile_for = cover_tile_for
tiles.tile_blocks_entity = tile_blocks_entity
tiles.tile_name_blocks_entity = tile_name_blocks_entity
tiles.tile_is_meltable = tile_is_meltable
tiles.tile_can_cover = tile_can_cover
tiles.find_melt_cover_tile = find_melt_cover_tile
tiles.save_tile_state = save_tile_state
tiles.restore_tile_state = restore_tile_state

return tiles

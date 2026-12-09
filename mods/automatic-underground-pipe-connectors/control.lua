local util = require("util")
local neighbors = require("lib.neighbors")
local tiles = require("lib.tiles")
local undo = require("lib.undo")

---@class (exact) Storage
---@field pipe_lookup PipeLookup
---@field tile_lookup TileLookup
---@field inferred_pipes table<string, boolean>?
---@field pending_refunds table<uint, ItemStackDefinition[]>?

--- Lookup table from underground pipe entity to the equivalent pipe entity and item, based on recipes
---@alias PipeLookupEntry { item:string, entity:string }
---@alias PipeLookup table<string, PipeLookupEntry>

--- Lookup table from tile name to the item name that places it, or `false` if no item does
---@alias TileLookup table<string, string|false>

--- Which quality of an item to take from the inventory: normal first (the only one this mod
--- used to look for, a plain item name means normal quality to the API), then the quality of
--- the underground just placed, then any other quality the player carries.
---@param inventory LuaInventory
---@param item_name string
---@param preferred_quality string
---@return string? quality `nil` when the inventory holds none of the item
local function pick_item_quality(inventory, item_name, preferred_quality)
    if inventory.get_item_count(item_name) > 0 then return "normal" end
    if preferred_quality ~= "normal"
    and inventory.get_item_count({name = item_name, quality = preferred_quality}) > 0 then
        return preferred_quality
    end
    for _, content in pairs(inventory.get_contents()) do
        if content.name == item_name and content.count > 0 then return content.quality end
    end
    return nil
end

---
local function deliver_refund(inventory, stack, surface, position)
    if inventory and inventory.valid and inventory.insert(stack) == stack.count then return true end
    if not (surface and surface.valid) then return false end
    return #surface.spill_item_stack{
        position = position, stack = stack, enable_looted = true, allow_belts = false,
        use_start_position_on_failure = true, drop_full_stack = true,
    } > 0
end

local function queue_refund(index, stack)
    local pending = storage.pending_refunds or {}
    storage.pending_refunds = pending
    local queue = pending[index] or {}
    pending[index] = queue
    queue[#queue+1] = stack
end

local function flush_refunds(player)
    local pending = storage.pending_refunds
    local queue = pending and pending[player.index]
    if not queue then return end
    pending[player.index] = nil
    local inventory, surface, position = player.get_main_inventory(), player.physical_surface, player.physical_position
    for _, stack in ipairs(queue) do
        if not deliver_refund(inventory, stack, surface, position) then queue_refund(player.index, stack) end
    end
end

---
---@alias EntityEtc
---| LuaEntity
---| LuaSurface.create_entity_param.base
---| LuaSurface.can_place_entity_param
---| LuaSurface.can_fast_replace_param

---@param event EventData.on_built_entity
local function on_built_entity(event)
    local entity = event.entity
    if not entity then return end
    if not entity.valid then return end

    local underground_entity_name --[[@type string]]

    local placing_ghost --[[@type boolean]]
    if entity.type == "entity-ghost" then
        placing_ghost = true
        underground_entity_name = entity.ghost_name
    else
        placing_ghost = false
        underground_entity_name = entity.name
    end

    local lookup_entry = storage.pipe_lookup[underground_entity_name]
    if not lookup_entry then return end -- we don't know what pipe goes with this underground pipe, bail out

    local underground_surface = entity.surface
    local underground_direction = entity.direction
    local underground_position = entity.position
    local neighbors_directions = neighbors.directions_to_neighbors[underground_direction]
    local pipe_position_delta = util.direction_vectors[underground_direction]
    local pipe_item_name = lookup_entry.item
    local pipe_entity_name = lookup_entry.entity
    local pipe_position = {
        underground_position.x + pipe_position_delta[1],
        underground_position.y + pipe_position_delta[2]
    }
    -- decide what we are connecting to before anything reads `placing_ghost`
    local found_neighbor, neighbor_is_ghost = neighbors.find_connection_neighbor(
        underground_surface, underground_position, neighbors_directions,
        underground_entity_name, pipe_position )
    if not found_neighbor then
        -- bail out because there's nothing here worth connecting to
        return
    end
    if neighbor_is_ghost then
        -- a ghost neighbor gets a ghost pipe, which costs nothing from inventory
        placing_ghost = true
    end

    local player = game.get_player(event.player_index)
    if not (player and player.valid) then return end
    flush_refunds(player)
    local inventory = player.get_main_inventory()
    -- The map editor does not charge for a build, so a connector placed alongside
    -- one should not be charged for either, and there is nothing to run out of
    -- that would justify downgrading it to a ghost.
    local free_build = player.controller_type == defines.controllers.editor
    -- quality of the pipe item we take from the inventory; the pipe is built with the same quality
    local pipe_quality --[[@type string?]]

    -- if we don't have any pipes of any quality in our inventory we want to place a ghost instead
    if not placing_ghost and not free_build then
        if inventory then
            pipe_quality = pick_item_quality(inventory, pipe_item_name, entity.quality.name)
            placing_ghost = not pipe_quality
        else
            placing_ghost = true
        end
    end

    local existing_tile = underground_surface.get_tile( pipe_position[ 1 ], pipe_position[ 2 ] )
    local existing_tile_name = existing_tile.name
    -- captured only on the meltable path, the only one that changes the ground and may put it back
    local existing_tile_state --[[@type TileState]]
    -- Only ground the pipe cannot sit on needs covering. A tile that merely names a
    -- default cover tile is not asking to be paved over: that field is the player's
    -- choice of paving material, and modded planets set it on ordinary buildable
    -- ground. Covering those is both wrong and usually impossible, and the failed
    -- check used to take the whole connector down with it.
    ---@type LuaTilePrototype?
    local cover_tile_proto
    if tiles.tile_name_blocks_entity( existing_tile_name, pipe_entity_name ) then
        cover_tile_proto = tiles.cover_tile_for( underground_surface, entity.force, existing_tile.prototype )
    end
    ---@type EntityEtc?
    local tile_ghost_definition
    -- tile ghosts stack, eg a concrete ghost over an ice platform ghost over ammoniacal ocean,
    -- and what matters is whichever one ends up on top
    ---@type LuaTilePrototype?
    local ghosted_tile_prototype
    local existing_tile_ghosts = underground_surface.find_entities_filtered{
        name = "tile-ghost", position = pipe_position }
    for _, existing_tile_ghost in pairs(existing_tile_ghosts) do
        local existing_ghost_tile_prototype = existing_tile_ghost.ghost_prototype --[[@as LuaTilePrototype]]
        if not ghosted_tile_prototype or not tiles.tile_is_meltable( existing_ghost_tile_prototype.name ) then
            ghosted_tile_prototype = existing_ghost_tile_prototype
        end
    end
    if cover_tile_proto then
        placing_ghost = true;
        if #existing_tile_ghosts == 0 then
            tile_ghost_definition = {
                name = "tile-ghost",
                position = pipe_position,
                inner_name = cover_tile_proto.name,
                -- properties just for create_entity
                force = entity.force,
                player = event.player_index,
                raise_built = true,
                create_build_effect_smoke = true,
                spawn_decorations = true,
                -- properties just for can_place_entity
                build_check_type = defines.build_check_type.script_ghost,
            }
            if not underground_surface.can_place_entity(
                tile_ghost_definition --[[@as LuaSurface.can_place_entity_param]] )
            then
                -- bail out because we can't place the tile ghost
                return
            end
        end
    end

    -- the existing tile's prototype is only fetched when it is the one that turns out to be meltable
    local tile_proto_to_check_for_melt = ghosted_tile_prototype or cover_tile_proto
    local tile_name_to_check_for_melt =
        tile_proto_to_check_for_melt and tile_proto_to_check_for_melt.name or existing_tile_name

    -- a pipe collides with the meltable layer, so a meltable tile needs a cover tile of its own
    ---@type EntityEtc?
    local melt_tile_ghost_definition
    ---@type Tile?
    local melt_tile
    ---@type string?
    local melt_tile_item_name
    ---@type string?
    local melt_tile_item_quality
    if tiles.tile_is_meltable( tile_name_to_check_for_melt ) then
        tile_proto_to_check_for_melt = tile_proto_to_check_for_melt or existing_tile.prototype
        existing_tile_state = tiles.save_tile_state( existing_tile )
        local underground_tile = underground_surface.get_tile( underground_position.x, underground_position.y )
        local melt_cover_tile_proto, stock_quality = tiles.find_melt_cover_tile(
            underground_surface, entity.force, tile_proto_to_check_for_melt, underground_tile,
            inventory and function(item_name) return pick_item_quality(inventory, item_name, "normal") end )
        if not melt_cover_tile_proto then
            -- bail out because we don't know what to cover the meltable tile with
            return
        end
        -- a real cover tile only makes sense under a real pipe, and only if we have the item to pay for it
        local cover_ghost = placing_ghost
        if not cover_ghost and not free_build then
            if stock_quality then
                melt_tile_item_name = tiles.tile_item_name( melt_cover_tile_proto.name )
                melt_tile_item_quality = stock_quality
            else
                -- without the item the cover has to be a ghost, and a pipe can't sit on an uncovered meltable tile
                cover_ghost = true
                placing_ghost = true
            end
        end
        if cover_ghost then
            melt_tile_ghost_definition = {
                name = "tile-ghost",
                position = pipe_position,
                inner_name = melt_cover_tile_proto.name,
                -- properties just for create_entity
                force = entity.force,
                player = event.player_index,
                raise_built = true,
                create_build_effect_smoke = true,
                spawn_decorations = true,
                -- properties just for can_place_entity
                build_check_type = defines.build_check_type.script_ghost,
            }
            -- only worth asking when the ground we picked this tile for is the ground that is there
            -- now. with another cover tile going underneath first the answer would be about the wrong
            -- tile, eg concrete refused over ammoniacal ocean when an ice platform ghost is going
            -- between them, so leave it to create_entity once the tile below it exists
            if tile_name_to_check_for_melt == existing_tile_name
            and not underground_surface.can_place_entity(
                melt_tile_ghost_definition --[[@as LuaSurface.can_place_entity_param]] ) then
                -- bail out because we can't place the cover tile ghost
                return
            end
        else
            melt_tile = { name = melt_cover_tile_proto.name, position = existing_tile.position }
        end
    end

    ---@type EntityEtc
    local pipe_entity_definition = {
        name = placing_ghost and "entity-ghost" or pipe_entity_name,
        position = pipe_position,
        -- a real pipe keeps the quality of the item spent on it; ghosts and free builds stay normal
        quality = not placing_ghost and pipe_quality or nil,
        -- properties just for create_entity
        force = entity.force,
        player = event.player_index,
        raise_built = true,
        create_build_effect_smoke = true,
        spawn_decorations = true,

        -- properties just for can_place_entity
        build_check_type = placing_ghost and defines.build_check_type.script_ghost or defines.build_check_type.manual,
    }
    if placing_ghost then
        pipe_entity_definition.inner_name = pipe_entity_name
    end

    -- a pipe collides with the meltable layer, so on a meltable tile the build check would fail on ground
    -- we are about to cover. lay the cover tile down for the check and put it straight back, so the check
    -- still catches everything else it is here for, fluid mixing included
    local can_place --[[@type boolean]]
    if melt_tile then
        underground_surface.set_tiles( { melt_tile }, false, false, false, false )
        can_place = underground_surface.can_place_entity(
            pipe_entity_definition --[[@as LuaSurface.can_place_entity_param]] )
        tiles.restore_tile_state( underground_surface, existing_tile_state, false )
    else
        can_place = underground_surface.can_place_entity(
            pipe_entity_definition --[[@as LuaSurface.can_place_entity_param]] )
    end
    if not can_place then
        -- bail out because we can't place a pipe, could be blocked or a fluid mixing violation
        return
    end

    if placing_ghost then
        local found_entities = underground_surface.find_entities(
            { pipe_entity_definition.position, pipe_entity_definition.position } )
        for _,found_entity in pairs(found_entities) do
            if found_entity.type ~= "tile-ghost" then
                -- bail out because there's already something where we'd place a ghost
                return
            end
        end
    end

    if underground_surface.can_fast_replace( pipe_entity_definition --[[@as LuaSurface.can_fast_replace_param]] ) then
        local ghost = underground_surface.find_entity("entity-ghost", pipe_entity_definition.position)
        -- a matching ghost is ok to replace, so only bail out for anything else
        if not ghost or ghost.ghost_name ~= pipe_entity_name then
            -- bail out because there's something here our pipe would fast replace
            return
        end
    end

    -- found something to connect to! everything below this point actually changes the world,
    -- so anything that fails has to put back whatever the steps before it managed to place
    ---@type LuaEntity[]
    local placed_tile_ghosts = {}
    local paid_cover = false
    local pipe_stack
    ---@type UndoState?
    local undo_state_before_melt_tile

    local function refund(name, quality)
        local stack = {name = name, quality = quality, count = 1}
        if not deliver_refund(inventory, stack, underground_surface, underground_position) then
            queue_refund(event.player_index, stack)
        end
    end

    local function rollback()
        for _, tile_ghost in pairs(placed_tile_ghosts) do
            if tile_ghost.valid then tile_ghost.destroy() end
        end
        if undo_state_before_melt_tile and underground_surface.valid then
            tiles.restore_tile_state(underground_surface, existing_tile_state, true)
            if player.valid then undo.restore_undo_state(player, undo_state_before_melt_tile) end
        end
        if paid_cover then refund(melt_tile_item_name, melt_tile_item_quality) end
    end

    if tile_ghost_definition then
        local tile_ghost = underground_surface.create_entity(
            tile_ghost_definition --[[@as LuaSurface.create_entity_param]] )
        if not tile_ghost then
            -- bail out because we couldn't place the cover tile ghost the pipe needs
            return
        end
        placed_tile_ghosts[#placed_tile_ghosts+1] = tile_ghost
    end

    if melt_tile_ghost_definition then
        local tile_ghost = underground_surface.create_entity(
            melt_tile_ghost_definition --[[@as LuaSurface.create_entity_param]] )
        if not tile_ghost then
            rollback()
            -- bail out because we couldn't place the cover tile ghost the pipe needs
            return
        end
        placed_tile_ghosts[#placed_tile_ghosts+1] = tile_ghost
    end

    if melt_tile_item_name then
        paid_cover = inventory.valid and inventory.remove({name=melt_tile_item_name,
            quality=melt_tile_item_quality, count=1}) == 1
        if not paid_cover then return rollback() end
    end
    if not placing_ghost and not free_build then
        pipe_stack = inventory and inventory.valid and inventory.find_item_stack{name=pipe_item_name, quality=pipe_quality}
        if not pipe_stack then return rollback() end
        -- Keep the actual item in its slot until creation succeeds; announce only after payment.
        pipe_entity_definition.raise_built = false
    end
    if melt_tile then
        -- No foreign tile/build handler can intervene between taking the undo snapshot
        -- and the result of the placement. Announce both changes only on commit.
        undo_state_before_melt_tile = undo.save_undo_state(player)
        underground_surface.set_tiles({melt_tile}, true, false, true, false, player)
        pipe_entity_definition.raise_built = false
    end
    local pipe = underground_surface.create_entity(pipe_entity_definition --[[@as LuaSurface.create_entity_param]])
    if not pipe then return rollback() end
    if pipe_stack then
        if not (pipe_stack.valid_for_read and pipe_stack.name == pipe_item_name and pipe_stack.quality.name == pipe_quality) then
            pipe.destroy()
            return rollback()
        end
        if pipe.health then pipe.health = math.max(1, pipe_stack.health * pipe.max_health) end
        pipe_stack.count = pipe_stack.count - 1
    end
    if melt_tile then
        script.raise_script_set_tiles{surface_index = underground_surface.index, tiles = {melt_tile}}
    end
    if (melt_tile or pipe_stack) and pipe.valid then script.raise_script_built{entity = pipe} end
end

--- Do the underground and pipe of a lookup entry still exist and fit together?
---@param underground_entity string
---@param lookup_entry PipeLookupEntry
---@return boolean
local function is_valid_lookup(underground_entity, lookup_entry)
    local underground_prototype = prototypes.entity[underground_entity]
    local pipe_prototype = type(lookup_entry.entity) == "string" and prototypes.entity[lookup_entry.entity]
    -- The underground needs to be an actual underground, the pipe an actual pipe
    if not underground_prototype or underground_prototype.type ~= "pipe-to-ground"
    or not pipe_prototype or pipe_prototype.type ~= "pipe"
    -- The item needs to exist
    or type(lookup_entry.item) ~= "string" or not prototypes.item[lookup_entry.item] then
        return false
    end
    -- The item needs to be able to place the pipe
    for _, stack in pairs(pipe_prototype.items_to_place_this or {}) do
        if stack.name == lookup_entry.item then return true end
    end
    return false
end

--- Find recipes that produce underground pipes to match them to pipes, save results to `storage.pipe_lookup`
local function rebuild_index()
    -- TODO recursively search through ingredient recipes to find pipe->X->Y->Z->underground like SchallPipeScaling
    -- TODO handle undergrounds with multiple recipes or multiple ingredients per recipe
    -- Configuration changes are separate even if the save has not advanced a tick.
    storage.pipe_lookup = storage.pipe_lookup or {}
    -- tile prototypes and the items that place them can change with the mod list
    storage.tile_lookup = {}
    -- Refresh recipe-derived entries. Older entries without provenance could be
    -- remote overrides: keep them as long as their prototypes are still valid.
    local old_inferred = storage.inferred_pipes or {}
    local inferred = {}
    storage.inferred_pipes = inferred
    for name, entry in pairs(storage.pipe_lookup) do
        if old_inferred[name] or not is_valid_lookup(name, entry) then storage.pipe_lookup[name] = nil end
    end
    local underground_recipe_prototypes = prototypes.get_recipe_filtered(
        {
            {
                filter="has-product-item",
                elem_filters={{filter="place-result",elem_filters={{filter="type",type="pipe-to-ground"}}}}
            },
            {
                mode="and",filter="has-ingredient-item",
                elem_filters={{filter="place-result",elem_filters={{filter="type",type="pipe"}}}}
            }
        }
    )
    for _, underground_recipe_prototype in pairs(underground_recipe_prototypes) do
        local underground_entity_name --[[@type string?]]
        -- Find the entity for the first recipe product that is a pipe-to-ground
        for _, product in pairs(underground_recipe_prototype.products) do
            local result = product.type == "item" and prototypes.item[product.name].place_result
            if result and result.type == "pipe-to-ground" then
                underground_entity_name = result.name
                break
            end
        end
        if underground_entity_name and not storage.pipe_lookup[underground_entity_name] then
            -- Infer only a missing entry; a valid saved remote choice wins.
            for _, ingredient in pairs(underground_recipe_prototype.ingredients) do
                local result = ingredient.type == "item" and prototypes.item[ingredient.name].place_result
                if result and result.type == "pipe" then
                    -- Remember that when this underground entity is placed, this pipe item and entity are the ones to use
                    storage.pipe_lookup[underground_entity_name] = { item = ingredient.name, entity = result.name }
                    inferred[underground_entity_name] = true
                    break
                end
            end
        end
    end
end

script.on_init(rebuild_index)
script.on_configuration_changed(rebuild_index)

--- Filters out extra fields in the item_pipe and makes sure the references are valid entities and item
---@param underground_entity string
---@param lookup_entry PipeLookupEntry
---@return PipeLookupEntry lookup_entry Has been filtered of extra fields
local function validate_lookup(underground_entity, lookup_entry)
    -- Filter out the extra fields
    lookup_entry = { item = lookup_entry.item, entity = lookup_entry.entity }
    if not is_valid_lookup(underground_entity, lookup_entry) then
        error("Переданная запись поиска подземного объекта недействительна: "..underground_entity.." -> "..serpent.line(lookup_entry))
    end
    return lookup_entry
end

local function validated_lookups(new_lookup)
    local checked = {}
    for underground, entry in pairs(new_lookup) do
        checked[underground] = validate_lookup(underground, entry)
    end
    return checked
end

remote.add_interface("automatic-underground-pipe-connectors", {
    --- Allows mods to see what undergrounds are considered
    ---@return PipeLookup
    get_undergrounds = function()
        return storage.pipe_lookup
    end,
    --- Allows mods to completely overwrite undergrounds
    ---@param new_lookup PipeLookup
    set_undergrounds = function(new_lookup)
        storage.pipe_lookup = validated_lookups(new_lookup)
        storage.inferred_pipes = {}
    end,
    --- Allows mods to add underground and pipe connections for when they don't follow the expected recipe pattern.
    ---@param new_undergrounds PipeLookup
    add_undergrounds = function(new_undergrounds)
        local checked = validated_lookups(new_undergrounds)
        storage.pipe_lookup = storage.pipe_lookup or {}
        storage.inferred_pipes = storage.inferred_pipes or {}
        for underground, lookup_entry in pairs(checked) do
            storage.pipe_lookup[underground] = lookup_entry
            storage.inferred_pipes[underground] = nil
        end
    end,
    --- Allows mods to remove undergrounds just in case
    ---@param old_undergrounds string[]
    remove_undergrounds = function(old_undergrounds)
        for _, underground in pairs(old_undergrounds) do
            if storage.pipe_lookup and storage.pipe_lookup[underground] then
                log("Removing the lookup entry for '"..underground.."'")
                storage.pipe_lookup[underground] = nil
            end
            if storage.inferred_pipes then storage.inferred_pipes[underground] = nil end
        end
    end,
})

script.on_event(defines.events.on_player_joined_game, function(event)
    local player = game.get_player(event.player_index)
    if player and player.valid then flush_refunds(player) end
end)

script.on_event(defines.events.on_player_removed, function(event)
    if storage.pending_refunds then storage.pending_refunds[event.player_index] = nil end
end)

script.on_event(
    defines.events.on_built_entity,
    on_built_entity,
    {{filter="type",type="pipe-to-ground"},{filter="ghost_type",type="pipe-to-ground"}}
)
local get_filter_updater = require("filter_updaters")
local fh_util = require("fh_util")

---@param hook_name string
---@param entity LuaEntity
---@param items table<string, ItemWithQuality>
---@return boolean
---Calls a remote hook on a target entity if needed. Returns true if the hook was used.
local function call_items_hook(hook_name, entity, items)
    local hook = prototypes.mod_data.fh_add_items_hooks.data[hook_name][fh_util.get_effective_name(entity)]
    local interface = hook and remote.interfaces[hook[1]]
    if not (interface and interface[hook[2]]) then return false end
    local results = remote.call(hook[1], hook[2], entity)
    if not entity.valid then return true end
    if type(results) ~= "table" then return false end
    for _, item in pairs(results) do
        fh_util.add_item_to_table(items, item)
    end
    return true
end

local function contains(table, val)
    for i = 1, #table do
        if table[i] == val then
            return true
        end
    end
    return false
end

local function add_inventory_items(table, inventory)
    if inventory and inventory.valid then
        for _, item in pairs(inventory.get_contents()) do
            fh_util.add_item_to_table(table, item)
        end
    end
end

local function get_player_global(player_index)
    local player_global = storage.players[player_index]
    if player_global and player_global.player and player_global.player.valid then
        return player_global
    end
end

local fuel_category_to_items_cache
local empty = {}
local function get_items_by_fuel_category(fuel_category)
    if not fuel_category_to_items_cache then
        fuel_category_to_items_cache = {}
        for _, item_prototype in pairs(prototypes.item) do
            -- Factorio 2.1: an item lists its fuel categories (fuel_categories, nil when empty).
            for _, item_fuel_category in pairs(item_prototype.fuel_categories or empty) do
                if not fuel_category_to_items_cache[item_fuel_category] then
                    fuel_category_to_items_cache[item_fuel_category] = {}
                end
                table.insert(fuel_category_to_items_cache[item_fuel_category], item_prototype)
            end
        end
    end
    return fuel_category_to_items_cache[fuel_category] or empty
end

local function spoil_closure(items)
    -- Rows are read-only here. Copy the index only if a new product is found.
    local result = items
    while items do
        local new_items
        for _, item in pairs(items) do
            local item_prototype = prototypes.item[item.name]
            local spoil_result = item_prototype and item_prototype.spoil_result
            if spoil_result and not result[fh_util.make_item_id(spoil_result.name, item.quality)] then
                if result == items then
                    result = {}
                    for key, row in pairs(items) do result[key] = row end
                end
                new_items = new_items or {}
                fh_util.add_item_to_table(new_items, spoil_result, item.quality)
                fh_util.add_item_to_table(result, spoil_result, item.quality)
            end
        end
        items = new_items
    end
    return result
end

local function build_sprite_buttons(player_global, updater)
    local button_table = player_global.elements.button_table
    button_table.clear()

    local kind = fh_util.get_effective_type(player_global.entity)
    local drill, collector = kind == "mining-drill", kind == "asteroid-collector"
    local items = (drill or collector) and player_global.items or spoil_closure(player_global.items)
    local active_items = player_global.active_items

    for item_id, item in pairs(items) do
        if drill or collector then
            local resource = (drill and prototypes.entity or prototypes.asteroid_chunk)[item.name]
            if resource and (collector or resource.type == "resource") then
                local sprite = (drill and "entity/" or "asteroid-chunk/") .. resource.name
                button_table.add {
                    type = "sprite-button",
                    sprite = helpers.is_valid_sprite_path(sprite) and sprite or "utility/questionmark",
                    tags = {
                        action = active_items[item_id] and "fh_deselect_button" or "fh_select_button",
                        item = item,
                    },
                    tooltip = {"", resource.localised_name, "\n", updater.button_description},
                    style = active_items[item_id] and "yellow_slot_button" or "slot_button",
                    mouse_button_filter = { "left", "right" },
                }
            end
            goto continue
        end
        -- The remaining updaters all expect item filters, never fluids.
        local proto = prototypes.item[item.name]
        if not proto or not prototypes.quality[item.quality] then goto continue end

        local button = button_table.add {
            type = "choose-elem-button",
            elem_type = "item-with-quality",
            ["item-with-quality"] = item,
            tags = {
                action = active_items[item_id] and "fh_deselect_button" or "fh_select_button",
                item = item,
            },
            tooltip = { "fh.button-tooltip", proto.localised_name, updater.button_description },
            style = active_items[item_id] and "yellow_slot_button" or "slot_button",
            mouse_button_filter = { "left", "right" },
        }
        button.locked = true

        :: continue ::
    end
end

local buttons_per_column = 7 -- the maximum number of sprite-buttons per column in the gui
local max_columns = 10 -- the maximum number of columns to use for the gui

local function build_interface(player_global)
    local old_frame = player_global.elements.main_frame
    if old_frame and old_frame.valid then
        old_frame.destroy()
    end

    local guis_table = {
        ["splitter"] = defines.relative_gui_type.splitter_gui,
        ["lane-splitter"] = defines.relative_gui_type.splitter_gui,
        ["container"] = defines.relative_gui_type.container_gui,
        ["linked-container"] = defines.relative_gui_type.linked_container_gui,
        ["infinity-container"] = defines.relative_gui_type.container_gui,
        ["logistic-container"] = defines.relative_gui_type.container_gui,
        ["asteroid-collector"] = defines.relative_gui_type.asteroid_collector_gui,
        ["loader"] = defines.relative_gui_type.loader_gui,
        ["loader-1x1"] = defines.relative_gui_type.loader_gui,
        ["car"] = defines.relative_gui_type.car_gui,
        ["cargo-wagon"] = defines.relative_gui_type.container_gui,
        ["spider-vehicle"] = defines.relative_gui_type.spider_vehicle_gui,
        ["mining-drill"] = defines.relative_gui_type.mining_drill_gui,
        ["inserter"] = defines.relative_gui_type.inserter_gui,
    }
    local relative_gui_type = guis_table[fh_util.get_effective_type(player_global.entity)]
    if not relative_gui_type then
        relative_gui_type = defines.relative_gui_type.inserter_gui
    end

    local anchor = {
        gui = relative_gui_type,
        position = defines.relative_gui_position.right
    }

    ---@type LuaGuiElement
    local main_frame = player_global.player.gui.relative.add {
        type = "frame",
        name = "fh_filter_panel",
        anchor = anchor,
        style = "fh_content_frame",
    }
    -- limit the height of the relative gui to fit 10 buttons per column
    -- if there are too many buttons, the scroll-pane allows them to be scrolled
    -- to be visible
    main_frame.style.maximal_height = buttons_per_column * 44
    main_frame.style.horizontally_stretchable = false

    player_global.elements.main_frame = main_frame

    ---@type LuaGuiElement
    local content_frame = main_frame.add {
        type = "scroll-pane",
        name = "content_frame",
        direction = "vertical",
    }
    content_frame.style.top_margin = 8

    ---@type LuaGuiElement
    local button_frame = content_frame.add {
        type = "frame",
        name = "button_frame",
        direction = "vertical",
        style = "fh_deep_frame",
    }

    -- use multiple columns if there are lots of buttons so its less
    -- likely to require the scroll pane for large amounts of found
    -- items to filter
    -- the scroll bar may still appear because the number of columns
    -- is capped to prevent the relative gui taking up too much horizontal space
    local item_count = table_size(player_global.items)
    local columns = math.ceil(item_count / buttons_per_column)
    columns = math.min(columns, max_columns)
    columns = math.max(columns, 1)

    ---@type LuaGuiElement
    local button_table = button_frame.add {
        type = "table",
        name = "button_table",
        column_count = columns,
        style = "filter_slot_table"
    }
    player_global.elements.button_table = button_table
end

---@param player LuaPlayer
local function init_global(player)
    ---@class PlayerTable
    storage.players[player.index] = {
        player = player,
        elements = {},
        items = {}, ---@type table<string, ItemWithQuality>
        active_items = {}, ---@type table<string, ItemWithQuality>
        entity = nil, ---@type LuaEntity?
    }
end

local FilterHelper = {}

function FilterHelper.add_items_belt_inventory(entity, items)
    if entity.type == "entity-ghost" then
        return
    end
    for i = 1, entity.get_max_transport_line_index() do
        for _, item in pairs(entity.get_transport_line(i).get_contents()) do
            fh_util.add_item_to_table(items, item)
        end
    end
end

local belt_types = {
    ["transport-belt"] = true,
    ["splitter"] = true,
    ["lane-splitter"] = true,
    ["underground-belt"] = true,
    ["loader"] = true,
    ["loader-1x1"] = true,
}

---@param entity LuaEntity
---@param items table<string, ItemWithQuality>
---@param upstream uint?
---@param downstream uint?
---@param seen table?
---Adds to the filter item list for a transport belt
-- Paranoidal: one walk remembers the belts it has read (seen.read) and the largest remaining upstream/downstream
-- budget each belt was walked with (seen.up/seen.down), so belts reached again through splitters are not walked
-- again unless with a larger budget (same reach, no exponential growth); underground belts are read once.
--- Factorio 2.1: LuaEntity::neighbours was removed; the other end of an underground belt (or of its ghost)
--- is underground_belt_neighbour, which errors on any other entity.
local function underground_neighbour(entity)
    local kind = entity.type == "entity-ghost" and entity.ghost_type or entity.type
    if kind ~= "underground-belt" then return nil end
    return entity.underground_belt_neighbour
end

function FilterHelper.add_items_belt(entity, items, upstream, downstream, seen)
    --TODO user config for this
    upstream = upstream or 10 -- number of belts upstream (inputs) of this belt to check for filter items
    downstream = downstream or 10 -- number of belts downstream (outputs) of this belt to check for filter items
    seen = seen or { read = {}, up = {}, down = {} }

    local effective_type = fh_util.get_effective_type(entity)
    if not belt_types[effective_type] then
        return
    end
    local id = entity.unit_number
    if not id or not seen.read[id] then
        if id then
            seen.read[id] = true
        end
        FilterHelper.add_items_belt_inventory(entity, items)
    end
    local is_underground = effective_type == "underground-belt"
    if upstream > 0 and not (id and (seen.up[id] or -1) >= upstream) then
        if id then
            seen.up[id] = upstream
        end
        for _, belt in pairs(entity.belt_neighbours.inputs) do
            FilterHelper.add_items_belt(belt, items, upstream - 1, 0, seen)
        end
        local other_end = is_underground and entity.belt_to_ground_type == "output" and underground_neighbour(entity)
        if other_end then
            FilterHelper.add_items_belt(other_end, items, upstream - 1, 0, seen)
        end
    end
    if downstream > 0 and not (id and (seen.down[id] or -1) >= downstream) then
        if id then
            seen.down[id] = downstream
        end
        for _, belt in pairs(entity.belt_neighbours.outputs) do
            FilterHelper.add_items_belt(belt, items, 0, downstream - 1, seen)
        end
        local other_end = is_underground and entity.belt_to_ground_type == "input" and underground_neighbour(entity)
        if other_end then
            FilterHelper.add_items_belt(other_end, items, 0, downstream - 1, seen)
        end
    end
end

local function crafter_has_quality(entity)
    local effects = entity.effects
    if effects and (effects.quality or 0) > 0 then return true end
    local proxy = entity.type == "entity-ghost" and entity or entity.item_request_proxy
    if not (proxy and proxy.valid) then return false end
    for _, request in ipairs(proxy.insert_plan) do
        local module = prototypes.item[request.id.name]
        if module and module.type == "module" then
            -- A quality module delivered as a recipe ingredient is not installed.
            for _, slot in ipairs(request.items.in_inventory or {}) do
                if slot.inventory == defines.inventory.crafter_modules and (slot.count or 1) > 0 then
                    local planned = module.get_module_effects(request.id.quality or "normal")
                    if planned and (planned.quality or 0) > 0 then return true end
                end
            end
        end
    end
    return false
end

---@param target LuaEntity
---@param items table<string, ItemWithQuality>
---Adds to the filter item list based on an entity being taken from
function FilterHelper.add_items_pickup_target_entity(target, items)
    if call_items_hook("pickup_target", target, items) then
        return
    end

    local inventory = target.get_output_inventory()
    if target.type == "proxy-container" and target.proxy_target_entity and target.proxy_target_entity.valid then
        inventory = target.proxy_target_entity.get_inventory(target.proxy_target_inventory)
    end
    add_inventory_items(items, inventory)
    FilterHelper.add_items_assembling_machine_output(target, items)
    FilterHelper.add_items_fuel_entity_output(target, items)
    FilterHelper.add_items_transport_belt_connectable(target, items)
end

---@param entity LuaEntity
---@param items table<string, ItemWithQuality>
---Adds to the filter item list based on an assembling machine being taken from
function FilterHelper.add_items_assembling_machine_output(target, items)
    local kind = fh_util.get_effective_type(target)
    if kind == "assembling-machine" or kind == "furnace" or kind == "rocket-silo" then
        local recipe, quality = target.get_recipe()
        if not recipe then return end
        quality = quality or prototypes.quality.normal

        -- Add spoiled ingredients as outputs
        for _, ingredient in pairs(recipe.ingredients) do
            if ingredient.type == "item" then
                fh_util.add_item_to_table(items, prototypes.item[ingredient.name].spoil_result, quality)
            end
        end

        -- A pending module request cannot override the recipe's ban on quality.
        -- The first promotion uses next_probability, further ones the reached
        -- tier's chain_probability. Keep the recipe grade for non-rolling rows.
        local allowed = recipe.prototype.allowed_effects
        local has_quality = quality.next and quality.next_probability > 0
            and (not allowed or allowed.quality) and crafter_has_quality(target)
        local skip_locked_qualities = settings.global["fh-show-only-unlocked-qualities"].value
        local products, initial = recipe.products, quality
        while quality do
            if quality == initial or not skip_locked_qualities or target.force.is_quality_unlocked(quality) then
                for _, product in pairs(products) do
                    if product.type == "item" and (quality == initial or product.affected_by_quality ~= false) then
                        fh_util.add_item_to_table(items, product, quality)
                    end
                end
            end
            if not has_quality or (quality ~= initial and quality.chain_probability <= 0) then break end
            quality = quality.next
        end
    end
end

---@param entity LuaEntity
---@param items table<string, ItemWithQuality>
---Adds to the filter item list based on the fuel the entity burns
function FilterHelper.add_items_fuel_entity_input(entity, items)
    local burner = entity.burner
    if not (burner and burner.valid and settings.global["fh-add-fuel-items"].value) then return end
    for fuel_category in pairs(burner.fuel_categories) do
        for _, item_prototype in pairs(get_items_by_fuel_category(fuel_category)) do
            fh_util.add_item_to_table(items, item_prototype)
        end
    end
end

---@param entity LuaEntity
---@param items table<string, ItemWithQuality>
---Adds to the filter item list based on the fuel the entity burns, burnt/spoiler result
function FilterHelper.add_items_fuel_entity_output(entity, items)
    local burner = entity.burner
    if not (burner and burner.valid and settings.global["fh-add-fuel-items"].value) then return end
    for fuel_category in pairs(burner.fuel_categories) do
        for _, item_prototype in pairs(get_items_by_fuel_category(fuel_category)) do
            fh_util.add_item_to_table(items, item_prototype.burnt_result)
            fh_util.add_item_to_table(items, item_prototype.spoil_result)
        end
    end
end

---@param target LuaEntity
---@param items table<string, ItemWithQuality>
---Adds to the filter item list based on an entity being given to
function FilterHelper.add_items_drop_target_entity(target, items)
    if call_items_hook("drop_target", target, items) then
        return
    end

    if contains({ "assembling-machine", "rocket-silo", "furnace" }, fh_util.get_effective_type(target)) then
        local recipe, quality = target.get_recipe()
        if recipe then
            for _, ingredient in pairs(recipe.ingredients) do
                if ingredient.type == "item" then
                    fh_util.add_item_to_table(items, ingredient, quality)
                end
            end
        end
    end
    FilterHelper.add_items_fuel_entity_input(target, items)
    FilterHelper.add_items_transport_belt_connectable(target, items)
end

---@param entity LuaEntity
---@param items table<string, ItemWithQuality>
---@param ignore_slots boolean?
---Adds to the filter item list for an inserter
function FilterHelper.add_items_inserter(entity, items, ignore_slots, ignored_entity)
    if fh_util.get_effective_type(entity) == "inserter" and (ignore_slots or entity.filter_slot_count > 0) then
        for _, target in pairs(entity.surface.find_entities_filtered { position = entity.pickup_position }) do
            if target.valid and target ~= ignored_entity and target.type ~= "tile-ghost"
                and not fh_util.get_effective_prototype(target).has_flag("no-automated-item-removal") then
                FilterHelper.add_items_pickup_target_entity(target, items)
            end
        end
        if not entity.valid then return end
        for _, target in pairs(entity.surface.find_entities_filtered { position = entity.drop_position }) do
            if target.valid and target ~= ignored_entity and target.type ~= "tile-ghost"
                and not fh_util.get_effective_prototype(target).has_flag("no-automated-item-insertion") then
                FilterHelper.add_items_drop_target_entity(target, items)
            end
        end
    end
end

---@param entity LuaEntity
---@param items table<string, ItemWithQuality>
---Adds to the filter item list based on the connected transport belts
function FilterHelper.add_items_transport_belt_connectable(entity, items)
    FilterHelper.add_items_belt(entity, items, nil, nil)
end

---@param entity LuaEntity
---@param items table<string, ItemWithQuality>
---Adds to the filter item list for a splitter
local splitter_setting, splitter_items
local function splitter_defaults()
    local value = settings.global["fh-default-item-on-splitter"].value
    if value ~= splitter_setting then
        splitter_items, splitter_setting = {}, value
        for token in value:gmatch("[^,]+") do
            local name = token:match("^%s*(.-)%s*$")
            if name ~= "" then
                if prototypes.item[name] then splitter_items[#splitter_items+1] = name
                else log("FilterHelper: unknown default splitter item " .. name) end
            end
        end
    end
    return splitter_items
end

function FilterHelper.add_items_splitter(entity, items)
    if not contains({ "splitter", "lane-splitter" }, fh_util.get_effective_type(entity)) then
        return
    end

    for _, name in ipairs(splitter_defaults()) do fh_util.add_item_to_table(items, name) end

    FilterHelper.add_items_transport_belt_connectable(entity, items)
end

---@param entity LuaEntity
---@param items table<string, ItemWithQuality>
---Adds to the filter item list for a loader
function FilterHelper.add_items_loader(entity, items)
    if not contains({ "loader", "loader-1x1" }, fh_util.get_effective_type(entity)) then
        return
    end

    FilterHelper.add_items_transport_belt_connectable(entity, items)

    if entity.type ~= "entity-ghost" and entity.loader_container and entity.loader_container.valid then
        if entity.loader_type == "input" then
            FilterHelper.add_items_drop_target_entity(entity.loader_container, items)
        elseif entity.loader_type == "output" then
            FilterHelper.add_items_pickup_target_entity(entity.loader_container, items)
        end
    end
end

---@param entity LuaEntity
---@param items table <string, ItemWithQuality>
---Adds to the filter item list based on the connected circuit signals
function FilterHelper.add_items_circuit(entity, items)
    local control = entity.get_control_behavior()
    if control then
        local kind = control.type
        if kind == defines.control_behavior.type.generic_on_off or kind == defines.control_behavior.type.inserter then
            local signals = entity.get_signals(defines.wire_connector_id.circuit_red, defines.wire_connector_id.circuit_green)
            if signals then
                for _, signal in pairs(signals) do
                    local signal_id = signal.signal
                    if signal_id.name and (signal_id.type == "item" or not signal_id.type) then
                        fh_util.add_item_to_table(items, signal_id)
                    end
                end
            end
        end
    end
end

---@param entity LuaEntity
---@param items table <string, ItemWithQuality>
function FilterHelper.add_items_chest(entity, items)
    if contains({ "container", "logistic-container", "linked-container", "infinity-container" }, fh_util.get_effective_type(entity)) then
        -- contents
        add_inventory_items(items, entity.get_output_inventory())

        -- relevant inserters
        local bb = entity.bounding_box
        local distance = 3
        local area = { { bb.left_top.x - distance, bb.left_top.y - distance }, { bb.right_bottom.x + distance, bb.right_bottom.y + distance } }

        for _, inserter in pairs(entity.surface.find_entities_filtered { type = "inserter", area = area, force = entity.force }) do
            if inserter.valid and (inserter.pickup_target == entity or inserter.drop_target == entity) then
                FilterHelper.add_items_inserter(inserter, items, true, entity)
            end
        end
    end
end

---@param entity LuaEntity
---@param items table <string, ItemWithQuality>
function FilterHelper.add_items_vehicle(entity, items)
    local kind = fh_util.get_effective_type(entity)
    local index = kind == "car" and defines.inventory.car_trunk
        or kind == "cargo-wagon" and defines.inventory.cargo_wagon
        or kind == "spider-vehicle" and defines.inventory.spider_trunk
    if index then add_inventory_items(items, entity.get_inventory(index)) end
end

---@param entity LuaEntity
---@param items table <string, ItemWithQuality>
function FilterHelper.add_items_miner(entity, items)
    -- contents
    if fh_util.get_effective_type(entity) == "mining-drill" then
        local proto = fh_util.get_effective_prototype(entity)
        local categories = proto.resource_categories
        if not categories then return end
        local area
        if entity.type == "entity-ghost" then
            local radius, point = proto.get_mining_drill_radius(entity.quality), entity.position
            if not radius then return end
            area = {{point.x - radius, point.y - radius}, {point.x + radius, point.y + radius}}
        else
            area = entity.mining_area
        end
        for _, resource in pairs(entity.surface.find_entities_filtered {area = area, type = "resource"}) do
            if categories[resource.prototype.resource_category] then fh_util.add_item_to_table(items, resource.name) end
        end
    end
end

---@param entity LuaEntity
---@param items table<string, ItemWithQuality>
---@return table<string, ItemWithQuality>
---Adds to the filter item list for the given entity
function FilterHelper.add_items(entity, items)
    local kind = fh_util.get_effective_type(entity)
    if kind == "mining-drill" then FilterHelper.add_items_miner(entity, items); return items end
    if kind == "asteroid-collector" then
        for name in pairs(prototypes.asteroid_chunk) do fh_util.add_item_to_table(items, name) end
        return items
    end
    FilterHelper.add_items_inserter(entity, items)
    if not entity.valid then return items end
    FilterHelper.add_items_splitter(entity, items)
    FilterHelper.add_items_loader(entity, items)
    if not entity.valid then return items end
    FilterHelper.add_items_circuit(entity, items)
    FilterHelper.add_items_chest(entity, items)
    if entity.valid then FilterHelper.add_items_vehicle(entity, items) end
    return items
end

-- Paranoidal: the periodic refresh reuses the filter updater of the open entity (updater_cache[player_index] =
-- {entity, updater}); it is derived from the entity alone, so a client with an empty cache after loading gets the same one.
local updater_cache = {}

local function get_cached_updater(player_index, entity)
    local cached = updater_cache[player_index]
    if cached and cached.entity == entity then
        return cached.updater
    end
    local updater = get_filter_updater(entity)
    updater_cache[player_index] = { entity = entity, updater = updater }
    return updater
end

-- A remote item hook can close the panel and even reopen the same entity.
-- close_session replaces the item table, so its identity also identifies this visit.
local function current_session(data, entity, items)
    local player = data.player
    return player and player.valid and player.connected and storage.players[player.index] == data
        and entity and entity.valid and data.entity == entity and data.items == items and player.opened == entity
end

local function update_ui(player_global, check_items, updater)
    local entity, items = player_global.entity, player_global.items
    if not current_session(player_global, entity, items) then return end
    updater = updater or get_filter_updater(entity)
    if not updater then
        return
    end

    local interface_open = player_global.elements.main_frame and player_global.elements.main_frame.valid
    local update_interface = false

    if check_items or interface_open or not next(player_global.items) then
        local old_active_items = player_global.active_items
        player_global.active_items = updater.get_active_items()
        for item_id, item in pairs(player_global.active_items) do
            player_global.items[item_id] = item
        end
        if not table.compare(player_global.active_items, old_active_items) then
            update_interface = true
        end
    end
    if check_items then
        local old_item_count = table_size(items)
        FilterHelper.add_items(entity, items)
        if not current_session(player_global, entity, items) then return end
        if table_size(items) > old_item_count then
            update_interface = true
        end
    end
    if not interface_open and (next(player_global.items) or next(player_global.active_items)) then
        update_interface = true
    end

    if update_interface then
        if not interface_open then
            build_interface(player_global)
        end
        build_sprite_buttons(player_global, updater)
    end
end

-- Paranoidal: the refresh runs only while a player has an entity with a filter updater open.
-- storage.fh_open[player_index] = true marks such players; the registration follows storage,
-- so it is the same on every client and is restored in on_load.
-- It runs every REFRESH_TICKS ticks (was every tick): active filters are compared 10 times a second,
-- the item suggestions are collected every 60 ticks as before (60 is a multiple of REFRESH_TICKS).
local REFRESH_TICKS = 6
local on_refresh

local function update_tick_handler()
    if storage.fh_open and next(storage.fh_open) then
        script.on_nth_tick(REFRESH_TICKS, on_refresh)
    else
        script.on_nth_tick(REFRESH_TICKS, nil)
    end
end

local function close_session(index)
    local data = storage.players[index]
    if data then
        local frame = data.elements.main_frame
        if frame and frame.valid then frame.destroy() end
        data.elements, data.items, data.active_items = {}, {}, {}
        data.entity = nil
    end
    updater_cache[index] = nil
    if storage.fh_open then storage.fh_open[index] = nil end
end

on_refresh = function(event)
    local open = storage.fh_open
    local check_items = event.tick % 60 == 0
    for player_index in pairs(open) do
        local player_global = get_player_global(player_index)
        -- Only connected players can have an open filter GUI.
        local entity = player_global and player_global.entity
        if player_global and player_global.player.connected and entity and entity.valid and player_global.player.opened == entity then
            update_ui(player_global, check_items, get_cached_updater(player_index, entity))
        else
            close_session(player_index)
        end
    end
    if not next(open) then
        update_tick_handler()
    end
end

-- rebuilds storage.fh_open from the players' open entities (older saves, mod changes)
local function rebuild_open()
    storage.fh_open = {}
    for player_index, player_global in pairs(storage.players or {}) do
        local entity = player_global.entity
        close_session(player_index)
        local player = player_global.player
        if player and player.valid and player.connected and entity and entity.valid and player.opened == entity then
            local updater = get_filter_updater(entity)
            if updater then
                player_global.entity = entity
                storage.fh_open[player_index] = true
                update_ui(player_global, true, updater)
            end
        end
    end
    update_tick_handler()
end

script.on_init(function()
    ---@type table<number, PlayerTable>
    storage.players = {}
    storage.fh_open = {}
    for _, player in pairs(game.players) do
        init_global(player)
    end
end)

script.on_load(function()
    update_tick_handler()
end)

script.on_configuration_changed(function()
    rebuild_open()
end)

script.on_event(defines.events.on_player_created, function(event)
    init_global(game.get_player(event.player_index))
end)

script.on_event(defines.events.on_pre_player_removed, function(event)
    close_session(event.player_index)
    storage.players[event.player_index] = nil
    update_tick_handler()
end)

-- EVENT on_gui_opened
script.on_event(defines.events.on_gui_opened, function(event)
    -- the entity that is opened
    local player_global = get_player_global(event.player_index)
    if not player_global then return end
    local opened = player_global.player.opened
    if player_global.entity and player_global.entity == opened and event.entity ~= opened then return end
    if player_global.entity then close_session(event.player_index); update_tick_handler() end
    if event.entity and event.entity.valid and opened == event.entity and fh_util.get_effective_type(event.entity) ~= "proxy-container" then
        local updater = get_filter_updater(event.entity)
        if updater then
            player_global.entity = event.entity
            updater_cache[event.player_index] = { entity = event.entity, updater = updater }
            local items = player_global.items
            update_ui(player_global, true, updater)
            if not current_session(player_global, event.entity, items) then return end
            storage.fh_open = storage.fh_open or {}
            storage.fh_open[event.player_index] = true
            update_tick_handler()
        end
    end
end)

--EVENT on_gui_closed
script.on_event(defines.events.on_gui_closed, function(event)
    local player_global = get_player_global(event.player_index)
    if not player_global then
        return
    end
    if not player_global.entity or (event.entity and event.entity ~= player_global.entity) then return end
    close_session(event.player_index)
    if not next(storage.fh_open) then update_tick_handler() end
end)

--EVENT on_gui_click
script.on_event(defines.events.on_gui_click, function(event)
    local player_global = get_player_global(event.player_index)
    if not player_global then
        return
    end

    local entity = player_global.entity
    if not (entity and entity.valid and player_global.player.opened == entity) then return end
    if not event.element.valid or event.element.parent ~= player_global.elements.button_table then return end
    local tags = event.element.tags
    local action = tags.action

    if action == "fh_select_button" or action == "fh_deselect_button" then
        local clicked_item = tags.item
        local updater = get_filter_updater(entity)
        if not updater then
            return
        end
        local command
        if event.button == defines.mouse_button_type.left then
            command = updater.add
        elseif event.button == defines.mouse_button_type.right then
            command = updater.remove
        end

        if not command or not clicked_item then return end
        local items = player_global.items
        local fail_message = command(clicked_item, { alt = event.alt, control = event.control, shift = event.shift })
        if not current_session(player_global, entity, items) then return end
        if fail_message then
            -- Play fail sound if filter slots are full or empty
            player_global.player.play_sound { path = "utility/cannot_build", volume_modifier = 1.0 }
            player_global.player.create_local_flying_text { text = fail_message, create_at_cursor = true }
        end
        update_ui(player_global, false, updater)
    end
end)

-- refresh: see update_tick_handler (on_nth_tick, registered only while storage.fh_open is not empty)

-- TODO options for what things are considered. Chests, transport lines, etc
-- TODO recently used section

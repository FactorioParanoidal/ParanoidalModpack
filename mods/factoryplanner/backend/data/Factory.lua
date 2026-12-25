local Object = require("backend.data.Object")
local Floor = require("backend.data.Floor")
local FactoryItem = require("backend.data.FactoryItem")
local blueprint_store = require("backend.blueprint_store")

---@class Factory: Object, ObjectMethods
---@field class "Factory"
---@field parent District
---@field next Factory?
---@field previous Factory?
---@field archived boolean
---@field name string
---@field blueprints_inventory LuaInventory
---@field blueprint_reserve LuaInventory? Legacy overflow; never bound to the player's inventory widget.
---@field notes string
---@field productivity_boni table<string, IntegerEffectValue>
---@field first FactoryItem?
---@field top_floor Floor
---@field tick_of_deletion uint?
---@field tick_of_solver_update uint?
---@field last_valid_modset ModToVersion?
local Factory = Object.methods()
Factory.__index = Factory
script.register_metatable("Factory", Factory)

---@param name string?
---@param solver_name SolverName
---@param defer_inventory boolean?
---@return Factory
local function init(name, solver_name, defer_inventory)
    local object = Object.init({
        archived = false,
        --owner = nil,
        --shared = false,

        name = name,
        blueprints_inventory = not defer_inventory and game.create_inventory(MAGIC_NUMBERS.blueprint_limit) or nil,
        notes = "",
        productivity_boni = {},
        first = nil,
        top_floor = not defer_inventory and Floor.init(1, solver_name) or nil,

        tick_of_deletion = nil,
        tick_of_solver_update = nil,
        last_valid_modset = nil
    }, "Factory", Factory)  ---@as Factory
    if object.top_floor then object.top_floor.parent = object end
    return object
end


function Factory:index()
    OBJECT_INDEX[self.id] = self
    for product in self:iterator() do product:index() end
    self.top_floor:index()
end


---@param product FactoryItem
---@param relative_object FactoryItem?
---@param direction NeighbourDirection?
function Factory:insert(product, relative_object, direction)
    product.parent = self
    self:_insert(product, relative_object, direction)
end

---@param product FactoryItem
function Factory:remove(product)
    if not product or product.parent ~= self then return end
    product.parent = nil
    self:_remove(product)
end

---@param product FactoryItem
---@param new_product FactoryItem
function Factory:replace(product, new_product)
    if product == new_product or product.parent ~= self then return end
    product.parent = nil
    new_product.parent = self
    self:_replace(product, new_product)
end

---@param product FactoryItem
---@param direction NeighbourDirection
---@param spots integer?
function Factory:shift(product, direction, spots)
    self:_shift(product, direction, spots, {category=product.category})
end


---@param filter ObjectFilter
---@param pivot FactoryItem?
---@param direction NeighbourDirection?
---@return FactoryItem? product
function Factory:find(filter, pivot, direction)
    return self:_find(filter, pivot, direction)  ---@as FactoryItem?
end

---@return FactoryItem?
function Factory:find_last()
    return self:_find_last()  ---@as FactoryItem?
end


---@param filter ObjectFilter?
---@param pivot FactoryItem?
---@param direction NeighbourDirection?
---@return fun(): FactoryItem?
function Factory:iterator(filter, pivot, direction)
    return self:_iterator(filter, pivot, direction)
end

---@param filter ObjectFilter?
---@param pivot FactoryItem?
---@param direction NeighbourDirection?
---@return FactoryItem[]
function Factory:as_list(filter, pivot, direction)
    return self:_as_list(filter, pivot, direction)
end

---@param filter ObjectFilter?
---@param pivot FactoryItem?
---@param direction NeighbourDirection?
---@return number count
function Factory:count(filter, pivot, direction)
    return self:_count(filter, pivot, direction)
end


---@param attach_products boolean
---@param export_format boolean
---@return LocalisedString caption
---@return LocalisedString? tooltip
function Factory:tostring(attach_products, export_format)
    local caption, tooltip = self.name, nil  -- don't return a tooltip for the export_format

    if attach_products and self.valid then
        local product_string = ""
        for product in self:iterator() do
            product_string = product_string .. "[img=" .. product.proto.sprite .. "]"
        end
        if product_string ~= "" then product_string = product_string .. "  " end
        caption = product_string .. caption
    end

    if not export_format then
        local status_string = ""
        if self.tick_of_deletion then status_string = status_string .. "[img=fp_trash_red] " end
        if not self.valid then status_string = status_string .. "[img=fp_warning_red] " end
        caption = status_string .. caption

        local trashed_string = ""  ---@type LocalisedString
        if self.tick_of_deletion then
            local ticks_left_in_trash = self.tick_of_deletion - game.tick
            local minutes_left_in_trash = math.ceil(ticks_left_in_trash / 3600)
            trashed_string = {"fp.factory_trashed", minutes_left_in_trash}
        end

        local invalid_string = (not self.valid) and {"fp.factory_invalid"} or ""
        tooltip = {"", {"fp.tt_title", caption}, trashed_string, invalid_string}
    end

    return caption, tooltip
end


---@param force LuaForce
---@param recipe_name string
---@return IntegerEffectValue productivity_bonus
function Factory:get_productivity_bonus(force, recipe_name)
    local custom_bonus = self.productivity_boni[recipe_name]
    if custom_bonus then return custom_bonus
    else return lib.effects.get_recipe_productivity(force, recipe_name) end
end


---@param desired_tick MapTick
---@param player LuaPlayer
function Factory:schedule_solver_update(desired_tick, player)
    -- A pending calculation reads the latest effects. Coalesce successive
    -- notifications without indefinitely postponing the same factory.
    local pending = self.tick_of_solver_update
    if pending then
        local event = storage.nth_tick_events[pending]
        if event and event.handler_name == "update_solver" and event.metadata.factory_id == self.id then
            if pending > game.tick and pending <= desired_tick then return pending end
            lib.nth_tick.cancel(pending)
        end
        self.tick_of_solver_update = nil
    end

    ---@class UpdateSolverMetadata
    ---@field player_index PlayerIndex
    ---@field factory_id ObjectID
    local metadata = {player_index=player.index, factory_id=self.id}

    local actual_tick = lib.nth_tick.register(desired_tick, "update_solver", metadata)
    self.tick_of_solver_update = actual_tick
    return actual_tick
end


---@param player LuaPlayer
---@param starting_tick MapTick?
---@return MapTick? running_tick
function Factory:refresh_lines(player, starting_tick)
    if not self.top_floor:refresh_lines(player) then return starting_tick end

    self:validate(player)  -- lines only repair themselves, validity is determined from here
    if not starting_tick then return nil end  -- callers that re-solve on their own pass no tick

    -- Keep the selected factory's data consistent until its scheduled UI refresh
    if lib.context.get(player, "Factory") == self then solver.update(player, self) end

    local scheduled = self:schedule_solver_update(starting_tick, player)
    return math.max(starting_tick, scheduled) + MAGIC_NUMBERS.factory_solver_update_delay
end

function Factory:clear_solver_cache()
    self.top_floor:clear_solver_cache()
end

function Factory:destroy_blueprints()
    local inventory = self.blueprints_inventory
    if inventory and inventory.valid then inventory.destroy() end
    local reserve = self.blueprint_reserve
    if reserve and reserve.valid then reserve.destroy() end
    self.blueprint_reserve = nil
end


---@class PackedFactory: PackedObject
---@field class "Factory"
---@field name string
---@field blueprint_strings table<integer, string> sparse
---@field blueprint_reserve_strings table<integer, string>? sparse
---@field notes string
---@field productivity_boni table<string, IntegerEffectValue>
---@field items PackedFactoryItem[]
---@field top_floor PackedFloor

---@param full boolean
---@return PackedFactory packed_self
function Factory:pack(full)
    return {
        class = self.class,
        name = self.name,
        blueprint_strings = blueprint_store.pack(self.blueprints_inventory),
        blueprint_reserve_strings = blueprint_store.pack(self.blueprint_reserve),
        notes = self.notes,
        productivity_boni = lib.flib.shallow_copy(self.productivity_boni),
        items = self:_pack(full),
        top_floor = self.top_floor:pack(full)
    }
end

---@param packed_self PackedFactory
---@return Factory factory
local function unpack(packed_self)
    local unpacked_self = init(packed_self.name, packed_self.top_floor.solver, true)
    unpacked_self.notes = packed_self.notes
    unpacked_self.productivity_boni = lib.flib.shallow_copy(packed_self.productivity_boni)

    unpacked_self.first = Object.unpack(packed_self.items, FactoryItem.unpack, unpacked_self)  ---@as FactoryItem

    unpacked_self.top_floor = Floor.unpack(packed_self.top_floor, 1)
    unpacked_self.top_floor.parent = unpacked_self

    -- Allocate inventories only after unpacking the plan; this factory owns both on failure.
    local ok, err = pcall(blueprint_store.unpack, unpacked_self, packed_self)
    if not ok then
        unpacked_self:destroy_blueprints()
        error(err, 0)
    end
    return unpacked_self
end

---@param player LuaPlayer
---@return Factory clone
function Factory:clone(player)
    local clone
    local ok, err = Object.try_without_index(function()
        clone = unpack(self:pack(false))
        clone:validate(player)
    end)
    if not ok then
        if clone then clone:destroy_blueprints() end
        error(err, 0)
    end
    return clone
end


---@param player LuaPlayer
---@return boolean valid
function Factory:validate(player)
    local previous_validity = self.valid
    self.valid = true

    self.valid = self:_validate(player) and self.valid
    self.valid = self.top_floor:validate(player) and self.valid

    -- Old copies can still share this map; validation must not edit another plan.
    self.productivity_boni = lib.flib.shallow_copy(self.productivity_boni)
    -- Remove any invalid boni, no need to mark the factory as invalid
    for recipe_name, _ in pairs(self.productivity_boni) do
        if not PRODUCTIVITY_RECIPES[recipe_name] then
            self.productivity_boni[recipe_name] = nil
        end
    end

    if self.valid then self.last_valid_modset = nil
    -- If this factory became invalid with the current configuration, retain the modset before the current one
    -- The one in storage is still the previous one as it's only updated after migrations
    elseif previous_validity and not self.valid then self.last_valid_modset = storage.installed_mods end

    return self.valid  ---@as boolean
end

---@param player LuaPlayer
---@return boolean success
function Factory:repair(player)
    self:_repair(player)
    self.top_floor:repair(player)

    self.last_valid_modset = nil
    self.valid = true
    return self.valid
end

return {init = init, unpack = unpack}

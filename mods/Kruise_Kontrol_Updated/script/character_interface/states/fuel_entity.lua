local State = {}

State.metatable = { __index = State }

local fuel_threshold = 5

local items = {}

local get_category_items = function(category)
    if items[category] then
        return items[category]
    end

    local unsorted = {}
    for item_name, item in pairs(prototypes.item) do
        -- Factorio 2.1: an item lists its fuel categories (fuel_categories, nil when empty).
        for _, item_category in pairs(item.fuel_categories or {}) do
            if item_category == category then
                table.insert(unsorted, { name = item_name, value = item.fuel_value })
                break
            end
        end
    end

    table.sort(unsorted, function(a, b)
        if a.value ~= b.value then return a.value > b.value end
        return a.name < b.name
    end)
    local map = {}
    for k, v in pairs(unsorted) do
        map[v.name] = true
    end
    items[category] = map

    return map
end

local get_burner_items = function(burner)
    local items = {}
    for key, value in pairs(burner.fuel_categories) do
        local name = type(key) == "string" and key or value
        for item in pairs(get_category_items(name)) do
            items[item] = true
        end
    end
    return items
end


function State.new(Character, target)
    local state =
    {
        type = "fuel_entity",
        character = Character,
        target = target or error("Нет цели?"),
        items = get_burner_items(target.burner),
        current_item = nil
    }
    return setmetatable(state, State.metatable)
end

function State:finish()
    self.character:pop_state()
end

function State:update()
    local body = self.character.entity
    if not self.target.valid or self.target.force ~= body.force or self.target.surface ~= body.surface
        or not self.target.burner or self.target.to_be_deconstructed(body.force) then
        self:finish()
        return
    end

    local inventory = self.target.get_fuel_inventory()

    if not inventory then
        self:finish()
        return
    end

    if not inventory.is_empty() then
        self:finish()
        return
    end


    if self.current_item and not prototypes.item[self.current_item] then self.put_attempted = true end
    if self.current_item and not self.put_attempted then
        if self.character:has_item(self.current_item, fuel_threshold) then
            self.put_attempted = true
            self.character:put_item(self.target, self.current_item, fuel_threshold)
            return
        end

        if not self.find_attempted then
            self.find_attempted = true
            self.character:find_item(self.current_item, fuel_threshold)
            return
        end
    end

    self.current_item = next(self.items, self.current_item)
    self.find_attempted = false
    self.put_attempted = false

    if not self.current_item then
        --We have gone through all items, none available.
        self:finish()
        return
    end
end

return setmetatable(State, { __call = function(this, ...) return State.new(...) end })

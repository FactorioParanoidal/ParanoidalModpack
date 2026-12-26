local Repair = {}

Repair.metatable = { __index = Repair }

function Repair.new(Character, target, distance)
    local state =
    {
        type = "repair",
        character = Character,
        target = target or error("Нет цели?"),
    }
    return setmetatable(state, Repair.metatable)
end

local approach_timeout = 30 * 60

local function matches_tool(cursor, tool)
    return tool and cursor and cursor.valid and cursor.valid_for_read
        and cursor.name == tool.name and cursor.quality.name == tool.quality
        and (not tool.number or cursor.item_number == tool.number)
end

function Repair:cleanup()
    local entity = self.character.entity
    if not entity.valid then return end

    if self.repairing then
        entity.repair_state = { repairing = false, position = entity.position }
    end
    local player = entity.player
    if player and player == self.character.player and player.controller_type == defines.controllers.character
        and player.character == entity and matches_tool(entity.cursor_stack, self.borrowed_tool) then
        player.clear_cursor()
    end
end

function Repair:finish()
    self:cleanup()
    self.character:pop_state()
end

local repair_tools

local get_repair_tools = function()
    if repair_tools then return repair_tools end
    repair_tools = {}
    for name, item in pairs(prototypes.item) do
        if item.type == "repair-tool" and item.speed then
            repair_tools[name] = true
        end
    end
    return repair_tools
end

function Repair:prepare_tool()
    local cursor = self.character.entity.cursor_stack
    if not (cursor and cursor.valid) then return false, true end
    if not matches_tool(cursor, self.borrowed_tool) then
        self.borrowed_tool = nil
    end
    if cursor.valid_for_read then
        if get_repair_tools()[cursor.name] then return true end
        return false, true
    end
    local player = self.character.entity.player
    -- Only the character controller can return a borrowed tool with clear_cursor.
    if not player or player.controller_type ~= defines.controllers.character or not player.is_cursor_empty() then
        return false, true
    end
    local main_inventory = self.character.entity.get_main_inventory()
    if not main_inventory then return false, true end
    for name in pairs(get_repair_tools()) do
        local stack = main_inventory.find_item_stack(name)
        if stack and stack.swap_stack(cursor) then
            self.borrowed_tool = { name = cursor.name, quality = cursor.quality.name, number = cursor.item_number }
            return true
        end
    end
    return false
end

function Repair:update()
    local body = self.character.entity
    local health = self.target.valid and self.target.get_health_ratio()
    if not health or health >= 1 or self.target.surface ~= body.surface or self.target.force ~= body.force
        or self.target.to_be_deconstructed(body.force) then
        self:finish()
        return
    end

    local ready, occupied = self:prepare_tool()
    if occupied then self:finish(); return end
    if not ready then
        local tools = get_repair_tools()
        if self.search_tool and not tools[self.search_tool] then self.search_tool = nil end
        self.search_tool = next(tools, self.search_tool)

        if not self.search_tool then
            self:finish()
            return
        end

        self.character:find_item(self.search_tool, 1)
        return
    end

    if not self.character:can_reach_entity(self.target) then
        -- approach_attempted is also present on repair jobs saved before this shared contract.
        if self.approach_attempted or not self.character:approach(self.target,
            self.character:get_repair_distance() - self.target.get_radius() - 0.5, approach_timeout) then
            self:finish()
        end
        return
    end

    self.character.entity.update_selected_entity(self.target.position)
    self.character.entity.repair_state = { repairing = true, position = self.target.position }
    self.repairing = true
end

return setmetatable(Repair, { __call = function(this, ...) return Repair.new(...) end })

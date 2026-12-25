local util = require("scripts.util")
local types = require("scripts.types")
local import_blueprint = {}

-- is_cursor_blueprint() also succeeds for the selected page of a book.
-- Inventory books and library records use different selection APIs.
local function selected_blueprint(player)
    local record = player.cursor_record
    if record then
        while record and record.valid and record.type == "blueprint-book" do
            record = record.get_selected_record(player)
        end
        if record and record.valid and record.type == "blueprint" and not record.is_preview then
            return record
        end
        return
    end
    local stack = player.cursor_stack
    while stack and stack.valid and stack.valid_for_read and stack.is_blueprint_book do
        local index = stack.active_index
        local items = stack.get_inventory(defines.inventory.item_main)
        if not (items and index and index >= 1 and index <= #items) then return end
        stack = items[index]
    end
    if stack and stack.valid and stack.valid_for_read and stack.is_blueprint then return stack end
end

local function same_module(a, b)
    if not a or not b then return a == b end
    return a.name == b.name and a.quality == b.quality
end

-- A position describes a quantity *at that slot*, not a run of slots.
-- Grid items and ingredients have no bearing on the machine's module plan.
local function read_modules(entity, inventory, slots)
    local modules = {}
    for _, request in ipairs(entity.items or {}) do
        for _, position in ipairs(request.items.in_inventory or {}) do
            if position.inventory == inventory and position.count ~= 0 then
                local i = position.stack + 1
                local id = request.id
                local item = prototypes.item[id.name]
                local quality = id.quality or "normal"
                if i < 1 or i > slots or (position.count or 1) ~= 1 or not item or item.type ~= "module"
                    or not prototypes.quality[quality] then return end
                local module = {name = id.name, quality = quality}
                if modules[i] and not same_module(modules[i], module) then return end
                modules[i] = module
            end
        end
    end
    return modules
end

local function same_slots(a, b, slots)
    for i = 1, slots do
        if not same_module(a[i], b[i]) then return false end
    end
    return true
end

-- Only like machines of like capacity compete for the same rule. Index the
-- observed recipe and quality separately so names can contain delimiters.
local function collect(entities)
    local machines, order = {}, {}
    for _, entity in ipairs(entities) do
        local name = util.convert_entity_name(entity.name)
        local proto = prototypes.entity[entity.name]
        if proto and storage.name_to_slot_count[name] then
            local slots = util.prototype_slots(proto, entity.quality)
            if slots > 0 then
                local modules = read_modules(entity, util.inventory_defines_map[proto.type], slots)
                if not modules then return nil, "blueprint-invalid-plan" end
                local sizes = machines[name] or {}
                machines[name] = sizes
                local machine = sizes[slots]
                if not machine then
                    machine = {name = name, slots = slots, recipes = {}, patterns = {},
                        match_slots = storage.use_slot_count_target and proto.quality_affects_module_slots}
                    -- Grounded aliases can share a rule name but not their capacity.
                    -- Do not let the first unrestricted row shadow a different layout.
                    if next(sizes) then
                        if not storage.use_slot_count_target or slots < storage.min_slot_count or slots > storage.max_slot_count then
                            return nil, "blueprint-conflict"
                        end
                        for size, previous in pairs(sizes) do
                            if size < storage.min_slot_count or size > storage.max_slot_count then return nil, "blueprint-conflict" end
                            previous.match_slots = true
                        end
                        machine.match_slots = true
                    end
                    sizes[slots] = machine
                    order[#order + 1] = machine
                end
                local recipe = entity.recipe or false
                local quality = entity.recipe_quality or "normal"
                if recipe and (not prototypes.recipe[recipe] or not prototypes.quality[quality]) then
                    return nil, "blueprint-invalid-plan"
                end
                local by_quality = machine.recipes[recipe] or {}
                machine.recipes[recipe] = by_quality
                local existing = by_quality[quality]
                if existing then
                    if not same_slots(existing.modules, modules, slots) then return nil, "blueprint-conflict" end
                else
                    local pattern
                    for _, candidate in ipairs(machine.patterns) do
                        if same_slots(candidate.modules, modules, slots) then pattern = candidate; break end
                    end
                    if not pattern then
                        pattern = {modules = modules, specific = {}, normal = {}}
                        machine.patterns[#machine.patterns + 1] = pattern
                    end
                    by_quality[quality] = pattern
                    if recipe then
                        local list = quality == "normal" and pattern.normal or pattern.specific
                        list[#list + 1] = {name = recipe, quality = quality}
                    else
                        pattern.unconditional = true
                    end
                end
            end
        end
    end
    return order
end

local function add_rule(rows, machine, pattern, recipes)
    local row = types.make_row_config()
    row.target.entities[1] = machine.name
    if machine.match_slots then row.target.slot_count = machine.slots end
    row.target.recipes = recipes or {}
    local list = row.module_configs.configs[1].module_list
    for slot = 1, machine.slots do
        local module = pattern.modules[slot]
        local last = list[#list]
        if last and same_module(last.module, module) then
            last.count = last.count + 1
        else
            list[#list + 1] = {count = 1, module = module}
        end
    end
    rows[#rows + 1] = row
end

--- @param player LuaPlayer
--- @return PresetConfig|string
function import_blueprint.import_blueprint(player)
    local blueprint = selected_blueprint(player)
    if not blueprint or not blueprint.is_blueprint_setup() then return "blueprint-unavailable" end
    local entities = blueprint.get_blueprint_entities()
    if not entities then return "blueprint-unavailable" end
    local machines, reason = collect(entities)
    if not machines then return reason end
    local name = blueprint.label
    if not name or name == "" then name = util.generate_random_name() end
    local preset = types.make_preset_config(name)
    preset.rows = {}
    for _, machine in ipairs(machines) do
        if #machine.patterns == 1 then
            -- Preserve the traditional machine-wide rule for a single layout.
            add_rule(preset.rows, machine, machine.patterns[1])
        else
            -- Normal recipe quality is a wildcard in the preset editor. Exact
            -- matches must precede it, and unconfigured machines come last.
            for _, category in ipairs({"specific", "normal"}) do
                for _, pattern in ipairs(machine.patterns) do
                    if #pattern[category] > 0 then add_rule(preset.rows, machine, pattern, pattern[category]) end
                end
            end
            for _, pattern in ipairs(machine.patterns) do
                if pattern.unconditional then add_rule(preset.rows, machine, pattern) end
            end
        end
    end
    -- add_preset normalizes once, including the trailing editable row.
    return preset
end

return import_blueprint

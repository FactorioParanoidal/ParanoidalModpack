-- Resolve precedence in a virtual plan; mutate each existing item at most once, at the end.
local C = require("__paranoidal-stack-sizes__/config")
local M = {}

function M.apply(raw, item_types, active_mods, startup, triggers, snapshot, requests)
    local plan, keys = {}, {}
    for kind in pairs(item_types) do
        for name, item in pairs(raw[kind] or {}) do
            local key = kind .. "/" .. name
            plan[key] = {name = name, item = item, size = item.stack_size, source = "declared"}
            keys[#keys + 1] = key
        end
    end
    table.sort(keys)
    local function setting(name)
        return startup[name] and startup[name].value
    end
    local function assign(entry, size, source, action)
        if not entry then return end -- Optional integrations may refer to absent prototypes.
        if not (type(size) == "number" and size >= 1 and size % 1 == 0) then
            error("Недопустимое правило размера стопки: " .. source)
        end
        if action == "minimum" then size = math.max(entry.size, size)
        elseif action == "maximum" then size = math.min(entry.size, size) end
        entry.size, entry.source = size, source
    end
    local function set(kind, name, size, source, action)
        assign(plan[kind .. "/" .. name], size, source, action)
    end
    local function triggered(spec)
        if not spec then return true end
        local part, material = spec:match("^([^:]+):(.+)$")
        if part == "ore" then return triggers.ores and triggers.ores[material] end
        local products = triggers.smelting_products and triggers.smelting_products[material]
        return products and products[part]
    end
    local function groups(list)
        for _, rule in ipairs(list) do
            if (not rule.mod or active_mods[rule.mod])
                and (not rule.also_mod or active_mods[rule.also_mod])
                and (not rule.setting or setting(rule.setting)) and triggered(rule.trigger) then
                local size = rule.initial and C.initial_size(rule.initial, startup) or rule.size
                for _, name in ipairs(rule.names) do
                    set(rule.kind or "item", name, size, rule.source, rule.action)
                end
            end
        end
    end

    groups(C.pre)
    for _, request in pairs(requests) do
        set(request.kind, request.name, request.size, request.source, "minimum")
    end
    if active_mods.Bio_Industries_2 then
        if setting("BI_Game_Tweaks_Stack_Size") then
            local five_dim = setting("5d-change-stack")
            for name, tweak in pairs(C.bi.tweaks) do
                if five_dim == 1 or not five_dim then
                    set("item", name, tweak.minimum, "bi-minimum", "minimum")
                end
                if active_mods["space-exploration"] then
                    set("item", name, tweak.se_limit, "bi-se-limit", "maximum")
                end
            end
        end
        if active_mods["space-exploration"] then
            for _, name in ipairs(C.bi.se_items) do set("item", name, C.bi.se_size, "bi-se-items") end
            if not active_mods.Natural_Evolution_Buildings then
                for _, name in ipairs(C.bi.se_ammo) do set("ammo", name, C.bi.se_size, "bi-se-ammo") end
            end
        end
    end
    groups(C.early)

    -- Retain the historical selection boundary, including zero = keep the prior rule/default.
    if C.categories["barrel-stack"] > 0 then
        for name in pairs(snapshot.barrels) do
            set("item", name, C.categories["barrel-stack"], "restack-barrel")
        end
    end
    for _, key in ipairs(keys) do
        local entry = plan[key]
        -- Later rules can override a category, but none of them changes flags.
        local flags = entry.item.flags
        if flags then
            for _, flag in pairs(flags) do
                if flag == "not-stackable" then entry.not_stackable = true; break end
            end
        end
        local selected = snapshot.categories[entry.name]
        if selected and selected.stack_size > 0 and not entry.not_stackable then
            -- Restored 2.1 matches must not shrink a stack that older saves
            -- could already contain. Later explicit pack rules remain authoritative.
            local new_match = selected.reverse or selected.native_ammo
            if not (new_match and selected.stack_size < entry.size) then
                assign(entry, selected.stack_size, "restack-" .. selected.type)
            end
        end
    end
    local module_kinds = {"item", "module", "tool"}
    for name, size in pairs(C.module_items) do
        for _, kind in ipairs(module_kinds) do set(kind, name, size, "modules-beta8") end
    end
    for name, size in pairs(C.created_ammo) do set("ammo", name, size, "created-ammo") end
    for size, names in pairs(C.ammo) do
        for name in pairs(names) do set("ammo", name, size, "ammo-beta8") end
    end
    groups(C.energy)
    for _, rule in ipairs(C.inherited_defaults) do
        local entry = plan[rule.kind .. "/" .. rule.name]
        if entry and entry.source == "declared" then
            local parent = assert(plan[rule.kind .. "/" .. rule.parent], "Не найден родительский элемент для размера стопки: " .. rule.parent)
            assign(entry, parent.size, "inherited-" .. rule.parent)
        end
    end
    groups(C.exceptions)

    local changed, sources, audit = 0, {}, {}
    for _, key in ipairs(keys) do
        local entry = plan[key]
        if entry.item.subgroup == "pd-legendary-relics" and not entry.not_stackable then
            assign(entry, C.relic_minimum[entry.name] or C.relic_minimum.default, "ruins-relics", "minimum")
        end
        if entry.not_stackable then
            if entry.size ~= 1 then error("Для нескладываемого предмета задано правило размера стопки: " .. key) end
            entry.not_stackable = nil
        end
        if not (entry.size >= 1 and entry.size % 1 == 0) then
            error("Недопустимый объявленный размер стопки: " .. key)
        end
        if entry.item.stack_size ~= entry.size then
            entry.item.stack_size = entry.size
            changed = changed + 1
        end
        sources[entry.source] = (sources[entry.source] or 0) + 1
        -- The audit owns the finished row. Never retain prototype references or
        -- write a 1.1 result inventory field to the 2.1 rocket silo.
        plan[key] = nil
        entry.stack_size, entry.size, entry.item, entry.name = entry.size, nil, nil, nil
        audit[key] = entry
    end
    return {count = #keys, changed = changed, sources = sources, items = audit}
end
return M

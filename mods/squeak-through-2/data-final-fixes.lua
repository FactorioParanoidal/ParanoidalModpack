local const = require('const')
local geometry = require('geometry')
local compatibility = require('compatibility')
local cmu = require('collision-mask-util')
local character = data.raw.character and data.raw.character.character
if not character then return end

for _, prototype in pairs(data.raw.character) do
    local box = geometry.character(prototype.collision_box)
    if box then prototype.collision_box = box end
end

local enabled = {}
for group, types in pairs(const.groups) do
    local active = not settings.startup['sqt-disable-modify-' .. group].value
    for _, kind in ipairs(types) do enabled[kind] = active end
end
local function csv(name)
    local values = {}
    for part in settings.startup['sqt-' .. name].value:gmatch('[^,]+') do
        local value = part:match('^%s*(.-)%s*$')
        if value ~= '' then values[value] = true end
    end
    return values
end
local skip_types, skip_names = csv('blacklist-types'), csv('blacklist-names')
local remove = settings.startup['sqt-remove-collision'].value
local remove_types, remove_names
if remove then remove_types, remove_names = csv('remove-collision-types'), csv('remove-collision-names') end

-- Default masks are shared only for reading. A new copy is made for each changed owner.
local defaults = {}
local function mask_of(p)
    if p.collision_mask then return p.collision_mask end
    local kind = p.type
    if not defaults[kind] then defaults[kind] = cmu.get_mask(p) end
    return defaults[kind]
end
local player_mask = mask_of(character)
local function same_mask(a, b)
    if a == b then return true end
    for k in pairs(a.layers) do if not b.layers[k] then return false end end
    for k in pairs(b.layers) do if not a.layers[k] then return false end end
    for _, k in ipairs({'colliding_with_tiles_only', 'consider_tile_transitions', 'not_colliding_with_itself'}) do
        if (not not a[k]) ~= (not not b[k]) then return false end
    end
    return true
end

-- Classify all direct requests before applying any. A late name-based removal must not
-- leave the first members of its upgrade chain with already-trimmed boxes.
local requests, trims, special = {}, {}, {}
local function classify(p)
    local kind, name = p.type, p.name
    if mask_of(p).colliding_with_tiles_only then return end
    if remove and remove_names[name] then requests[name] = true; return end
    if skip_names[name] then return end
    if remove and remove_types[kind] then requests[name] = true; return end
    if skip_types[kind] or not enabled[kind] or p.squeak_behaviour == false or not p.collision_box then return end
    if kind ~= 'tree' and p.flags then
        for _, flag in pairs(p.flags) do if flag == 'placeable-off-grid' then return end end
    end
    trims[name] = geometry.trim(p, const.overrides[kind] or 0.3)
end
for _, p in pairs(cmu.collect_prototypes_colliding_with_mask(player_mask)) do classify(p) end
for name, rule in pairs(compatibility) do
    local p = data.raw[rule.kind] and data.raw[rule.kind][name]
    if p and not mask_of(p).colliding_with_tiles_only and mask_of(p).layers[rule.layer] then special[name] = rule.layer end
end

if not (next(requests) or next(special) or next(trims)) then return end

-- Reverse edges are necessary for branches, cycles, and upgrades into another entity
-- type. Walk each affected connected component once; unlinked prototypes are singletons.
local entities, previous = {}, {}
for kind in pairs(defines.prototypes.entity) do
    for name, p in pairs(data.raw[kind] or {}) do
        entities[name] = p
        local target = p.next_upgrade
        if target then
            local sources = previous[target] or {}
            previous[target] = sources
            sources[#sources + 1] = p
        end
    end
end
local seen = {}
local function component(start)
    local list = {}
    local function add(p)
        if p and not seen[p.name] then
            seen[p.name] = true
            list[#list + 1] = p
        end
    end
    add(start)
    local i, removing, has_special = 1, false, false
    while i <= #list do
        local p = list[i]
        if requests[p.name] then removing = true end
        if special[p.name] then has_special = true end
        if p.next_upgrade then add(entities[p.next_upgrade]) end
        local sources = previous[p.name]
        if sources then for _, source in ipairs(sources) do add(source) end end
        i = i + 1
    end
    return list, removing, has_special
end

local function proposed_mask(p, removing)
    local old = mask_of(p)
    if old.colliding_with_tiles_only then return old end
    local layer = special[p.name]
    if not removing and not layer then return old end
    local mask = table.deepcopy(old)
    if layer then mask.layers[layer] = nil end
    if removing then
        for key in pairs(player_mask.layers) do
            if key ~= 'train' then mask.layers[key] = nil end
        end
        -- A gate may still block the character via the train layer. Never silently
        -- make the gate, or just part of its upgrade group, passable to rolling stock.
        if player_mask.layers.train and mask.layers.train then return nil end
    end
    return mask
end

local function apply_trim(p, trim)
    p.collision_box = trim.box
    if trim.width then p.tile_width = trim.width end
    if trim.height then p.tile_height = trim.height end
end

local function apply(list, removing, has_special)
    local masks = (removing or has_special) and {}
    local box, mask
    for i, p in ipairs(list) do
        local trim = not removing and trims[p.name]
        local candidate = trim and trim.box or p.collision_box
        if i > 1 and not geometry.same(box, candidate) then return false end
        box = candidate
        if masks then
            local next_mask = proposed_mask(p, removing)
            if not next_mask or (mask and not same_mask(mask, next_mask)) then return false end
            mask, masks[i] = next_mask, next_mask
        end
    end
    -- No mutation until the complete group has a compatible plan.
    for i, p in ipairs(list) do
        local trim = not removing and trims[p.name]
        if trim then apply_trim(p, trim) end
        if masks and masks[i] ~= mask_of(p) then p.collision_mask = masks[i] end
    end
    return true
end

local function visit(set)
    for name in pairs(set) do
        local p = entities[name]
        if p and not seen[name] then
            -- Mask requests run first. A remaining unlinked trim has no
            -- neighbour to validate and needs no component or mask plan.
            if set == trims and not p.next_upgrade and not previous[name] then
                apply_trim(p, trims[name])
            else
                local list, removing, has_special = component(p)
                if not apply(list, removing, has_special) then
                    log('Squeak Through 2: preserved collision for ' .. name .. ' and its upgrades (incompatible bounds, masks or protected train layer)')
                end
            end
        end
    end
end
visit(requests)
visit(special)
visit(trims)

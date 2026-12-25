-- Growing stages based on OwnlyMe's Robot Tree Farm (CC BY-SA 4.0).
-- https://mods.factorio.com/mod/robot_tree_farm
local masks = require('collision-mask-defaults')
local BioInd = require('common')('Bio_Industries_2')
local ignored = BioInd.get_tree_ignore_list()
local levels, seedlings = 4, 2
local additions, stumps = {}, {}
local function add(p) additions[#additions + 1] = p end

-- Scale the actual layers rather than an ignored scale on their parent. Some
-- animation variants share a layer, and shifts can be keyed vectors.
local function scale_animation(animation, factor, seen, scale_shift)
    if not animation or seen[animation] then return end
    seen[animation] = true
    if animation.layers then
        for _, layer in pairs(animation.layers) do scale_animation(layer, factor, seen, scale_shift) end
    elseif animation[1] then
        for _, variation in ipairs(animation) do scale_animation(variation, factor, seen, scale_shift) end
    else
        animation.scale = (animation.scale or 1) * factor
        local shift = animation.shift
        if scale_shift and shift then
            if shift.x ~= nil then animation.shift = {x=shift.x * factor, y=(shift.y or 0) * factor}
            else animation.shift = {(shift[1] or 0) * factor, (shift[2] or 0) * factor} end
        end
    end
end

local function particle(name, stage, factor)
    local source = data.raw['optimized-particle'][name]
    local copy = table.deepcopy(source)
    copy.name = 'bio-' .. name .. '-' .. stage
    local seen = {}
    scale_animation(copy.pictures, factor, seen, false)
    scale_animation(copy.shadows, factor, seen, false)
    add(copy)
end
for stage = 1, levels do
    particle('wooden-particle', stage, stage / levels)
    particle('branch-particle', stage, stage / levels)
    particle('leaf-particle', stage, math.max(2, stage) / levels)
end

local function stump_for(source, stage)
    local by_stage = stumps[source]
    if not by_stage then by_stage = {}; stumps[source] = by_stage end
    if not by_stage[stage] then
        local stump = table.deepcopy(source)
        stump.name = 'bio-tree-' .. source.name .. '-' .. stage
        stump.time_before_removed = 60 * 5
        scale_animation(stump.animation, stage / levels, {}, true)
        add(stump)
        by_stage[stage] = stump.name
    end
    return by_stage[stage]
end

local function variations(tree, stage)
    local fraction, seen = stage / levels, {}
    for _, v in pairs(tree.variations) do
        if stage <= seedlings then
            local tint = 0.7 - 0.5 * stage / seedlings
            v.trunk = {filename='__Bio_Industries_2__/graphics/icons/Seedling_a.png', priority='extra-high',
                width=64, height=64, scale=0.5, frame_count=1, tint={r=tint, g=tint, b=tint, a=tint}}
        else scale_animation(v.trunk, fraction, seen, true) end
        scale_animation(v.leaves, fraction, seen, true)
        scale_animation(v.shadow, fraction, seen, true)
        scale_animation(v.normal, fraction, seen, true)
        for _, kind in ipairs({'leaf', 'branch'}) do
            local emitter = v[kind .. '_generation']
            if emitter and not seen[emitter] then
                seen[emitter] = true
                emitter.scale = (emitter.scale or 1) * fraction
                emitter.offset_deviation = kind == 'leaf' and {{-0.5, -0.5}, {0.5, 0.5}}
                    or {{0.5 * fraction, 0.5 * fraction}, {0.5 * fraction, 0.5 * fraction}}
                emitter.initial_height = 2 * fraction
                emitter.initial_height_deviation = (kind == 'leaf' and 1 or 2) * fraction
                emitter.particle_name = 'bio-' .. kind .. '-particle-' .. stage
            end
        end
    end
end

local function growing_tree(source, stump, stage)
    local tree, f = table.deepcopy(source), stage / levels
    tree.name = 'bio-tree-' .. source.name .. '-' .. stage
    local label = stage <= seedlings and 'growing-tree' or 'young-tree'
    tree.localised_name = {'bi-misc.' .. label}
    tree.localised_description = {'bi-misc.' .. label .. '-desc'}
    tree.max_health = math.floor(50 * f)
    tree.flags = {'placeable-neutral', 'breaths-air'}
    tree.collision_mask = table.deepcopy(masks.tree)
    tree.autoplace = nil
    tree.selection_box = {{-0.9 * f, -2.2 * f}, {0.9 * f, 0.6 * f}}
    if BI.Settings.BI_Game_Tweaks_Small_Tree_Collisionbox then tree.collision_box = {{-0.1,-0.1},{0.1,0.1}} end
    local mining = tree.minable
    mining.mining_particle, mining.mining_time = 'bio-wooden-particle-' .. stage, 0.25 * stage
    mining.result, mining.count = nil, nil
    mining.results = {{type='item', name=stage < levels and 'seedling' or 'wood', independent_probability=f, amount=1}}
    tree.remains_when_mined = stump_for(stump, stage)
    tree.corpse = tree.remains_when_mined
    variations(tree, stage)
    add(tree)
end

-- Species without a compatible stump grow directly, as in control_tree. Never
-- grant a new mining product to a deliberately unmineable tree.
for name, source in pairs(data.raw.tree) do
    if source.variations and source.minable and not ignored[name] then
        local stump = data.raw.corpse[source.remains_when_mined]
        if stump then
            for i = 1, levels do growing_tree(source, stump, i) end
        end
    end
end
data:extend(additions)

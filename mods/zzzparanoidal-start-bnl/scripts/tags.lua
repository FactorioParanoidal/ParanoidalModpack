-- Chart tags of the BnL start. A tag needs a charted chunk: until then it waits and the
-- on_chunk_charted handler (registered only while something waits) creates it. Every tag has a
-- slot: setting a slot again replaces its tag, waiting or made.
local util = require("scripts.util")
local events = require("scripts.events")
local M = {}

local function state()
    return storage.bnl.tags
end

function M.init()
    storage.bnl.tags = storage.bnl.tags or {pending = {}, made = {}, next_slot = 0}
end

local function make(spec)
    local force = game.forces[spec.force]
    local surface = game.get_surface(spec.surface)
    if not (force and surface) then return true end
    -- icons only: the names are in the chat and the journal (user decision 2026-10-26)
    local tag = force.add_chart_tag(surface, {position = spec.position, icon = spec.icon})
    if not tag then return false end
    state().made[spec.slot] = tag
    return true
end

local function clear_slot(s, slot)
    s.pending[slot] = nil
    local tag = s.made[slot]
    if tag and tag.valid then tag.destroy() end
    s.made[slot] = nil
end

function M.set(slot, force, surface, position, key, icon, suffix)
    local s = state()
    if not slot then
        s.next_slot = s.next_slot + 1
        slot = "auto-" .. s.next_slot
    end
    local had_pending = next(s.pending) ~= nil
    clear_slot(s, slot)
    local spec = {slot = slot, force = force.index, surface = surface.index, position = util.pos(position), key = key,
        icon = icon or {type = "virtual", name = "signal-info"}, suffix = suffix}
    if not make(spec) then
        s.pending[slot] = spec
    end
    if had_pending ~= (next(s.pending) ~= nil) then events.refresh() end
    return slot
end

function M.remove(slot)
    local s = state()
    local was_pending = s.pending[slot] ~= nil
    clear_slot(s, slot)
    if was_pending and not next(s.pending) then events.refresh() end
end

-- A pending tag can lose its force or surface without its chunk ever being
-- charted. Resolve those transitions explicitly to retire the listener.
local function forget_surface(event)
    local s = storage.bnl and storage.bnl.tags
    if not s then return end
    for slot, spec in pairs(s.pending) do
        if spec.surface == event.surface_index then s.pending[slot] = nil end
    end
    for slot, tag in pairs(s.made) do
        if not tag.valid then s.made[slot] = nil end
    end
    if not next(s.pending) then events.refresh() end
end

events.on(defines.events.on_surface_deleted, forget_surface)
events.on(defines.events.on_surface_cleared, forget_surface)
events.on(defines.events.on_forces_merged, function(event)
    local s = storage.bnl and storage.bnl.tags
    if not s then return end
    for slot, spec in pairs(s.pending) do
        if spec.force == event.source_index then
            spec.force = event.destination.index
            if make(spec) then s.pending[slot] = nil end
        end
    end
    if not next(s.pending) then events.refresh() end
end)

local function on_chunk_charted(event)
    local s = storage.bnl.tags
    local area = event.area
    local force = event.force.index
    for slot, spec in pairs(s.pending) do
        local p = spec.position
        if spec.surface == event.surface_index and spec.force == force
            and p.x >= area.left_top.x and p.x < area.right_bottom.x and p.y >= area.left_top.y and p.y < area.right_bottom.y
            and make(spec) then
            s.pending[slot] = nil
        end
    end
    if not next(s.pending) then events.refresh() end
end

events.dynamic(defines.events.on_chunk_charted, on_chunk_charted, function()
    local s = storage.bnl and storage.bnl.tags
    return s ~= nil and next(s.pending) ~= nil
end)

return M

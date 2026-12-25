-- Record actual removals only: a retained branch, a hidden entity or a
-- third-party replacement must not lose its destruction effects.
local owners = {}
local M = {}

function M.remove(kind, name)
    local bucket = data.raw[kind]
    if not bucket[name] then return end
    owners[name] = kind
    bucket[name] = nil
end

function M.candidates()
    local collect = reskins and reskins.internal and reskins.internal.collect_skin_effects
    local candidates = {}
    if collect then
        for name, kind in pairs(owners) do
            if not data.raw[kind][name] then collect(name, candidates) end
        end
    end
    return candidates
end

return M

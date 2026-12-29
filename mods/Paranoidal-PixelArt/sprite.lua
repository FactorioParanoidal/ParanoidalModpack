-- Require once from a consumer's control stage. The first use of a signal kind
-- imports its read-only lookup into that Lua state, never into save storage.
local by_kind = {}
return function(kind, name)
    kind = kind == "virtual" and "virtual-signal" or kind or "item"
    local paths = by_kind[kind]
    if not paths then
        local registry = prototypes.mod_data["ppa-pixel-" .. kind]
        paths = registry and registry.data or {}
        by_kind[kind] = paths
    end
    return paths[name] or kind .. "/" .. name
end

local config_decoder = require('config_decoder')

-- Decode the virtual signals at first use, not during script load. Keep the
-- lazy lookup private: missing fields of the Lua table library are not settings.
local metatable = {}

function metatable.__index(_, key)
    local virtual_signals_prototypes = prototypes.virtual_signal
    local config_table = {}
    for i = 1, 1000000 do
        local virtual_signal_prototype = virtual_signals_prototypes['qol-config-dummy-' .. tostring(i)]
        if virtual_signal_prototype then
            config_table[#config_table + 1] = virtual_signal_prototype.order
        else
            break
        end
    end

    local decoded_config = config_decoder(table.concat(config_table))
    metatable.__index = decoded_config
    return decoded_config[key]
end

return setmetatable({}, metatable)

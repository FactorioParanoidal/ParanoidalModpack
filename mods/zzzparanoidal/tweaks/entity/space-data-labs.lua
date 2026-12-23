-- Run after lab input collectors and the restoration of the super labs.
-- Keep ERP data exclusive to its data center; ordinary white science is unchanged.
local samples = {"planetary-data", "station-science"}
for name, lab in pairs(data.raw.lab) do
    local inputs, seen = nil, {}
    if name ~= "erp-lab" then
        for _, sample in ipairs(samples) do seen[sample] = true end
    end
    for i, pack in ipairs(lab.inputs or {}) do
        if seen[pack] then
            if not inputs then
                inputs = {}
                for j = 1, i - 1 do inputs[j] = lab.inputs[j] end
            end
        else
            seen[pack] = true
            if inputs then inputs[#inputs + 1] = pack end
        end
    end
    -- A collector can replace (not just extend) inputs, or lend the very
    -- same list to the data centre and a restricted lab. Restore only real
    -- samples, without dropping other packs intentionally assigned to ERP.
    if name == "erp-lab" then
        for _, sample in ipairs(samples) do
            if not seen[sample] and bobmods.lib.item.exists("item", sample) then
                inputs = inputs or require("__boblibrary__/private-list")(lab.inputs)
                inputs[#inputs + 1] = sample
            end
        end
    end
    if inputs then lab.inputs = inputs end
end

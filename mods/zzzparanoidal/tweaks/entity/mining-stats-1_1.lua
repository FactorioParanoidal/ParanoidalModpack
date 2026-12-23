-- Oberhaul 1.1: area drills emitted 10 pollution/min and the player mined at speed 1.
-- Final 1.1 coal prototype: minable.mining_time = 1; override AAI's 0.9.
local coal = data.raw.resource.coal
if coal and coal.minable then
    local mining = {}
    for key, value in pairs(coal.minable) do mining[key] = value end
    mining.mining_time = 1
    coal.minable = mining
end

for name, entity in pairs(data.raw["mining-drill"] or {}) do
    local base = name:match("^(.-)___") or name
    if base:match("^bob%-area%-mining%-drill%-%d+$") and entity.energy_source then
        local energy = {}
        for k, v in pairs(entity.energy_source) do energy[k] = v end
        local emissions = table.deepcopy(energy.emissions_per_minute or {})
        emissions.pollution = 10
        energy.emissions_per_minute = emissions
        entity.energy_source = energy
    end
end

for name, character in pairs(data.raw.character or {}) do
    -- MiniMe's unplayable dummy also had speed 0.5 in the final 1.1 dump.
    if name ~= "minime_character_dummy" then character.mining_speed = 1 end
end

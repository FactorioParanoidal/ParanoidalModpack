--увеличиваем максимальное потребление топлива дизель-генератором, так как уменьшена его энергоёмкость
local generator = mods.KS_Power and data.raw.generator["petroleum-generator"]
if generator and generator.fluid_box and data.raw.fluid['diesel-fuel'] then
  generator.fluid_usage_per_tick = 5.1613 / 60
  -- 2026-11-05 user decision: diesel fuel only, 85% efficiency (was any fuel fluid at 100%).
  generator.effectivity = 0.85
  generator.fluid_box.filter = "diesel-fuel"
end
--Увеличиваем выработку энергии орбитальным приёмником, так как иначе он получается очень дорогим и невыгодным
local entity = data.raw["electric-energy-interface"]["orbital-power-reciver"]
if entity and entity.energy_source then
  local power = "1000MW"
  local buffer = "10GJ"
  entity.energy_source.buffer_capacity = buffer
  entity.energy_source.output_flow_limit = power
  entity.energy_production = power
end

local C = {
  prefix = "bnl-field-",
  mod = "paranoidal-my-droids",
  roles = {"repair", "courier", "scout", "lab", "power"},
  station = {}, bodies = {}, ports = {}, docks = {},
  slots = 64, buckets = 16, chest_size = 8, escrow_size = 4,
  traction = 1200000, dispatch_energy = 940000, reserve = 400000,
  freight = 2000000, terminal_cap = 2000000, efficiency = 0.8,
  travel_ticks = 2700, work_ticks = 840, retry_ticks = 180,
  travel_rate = 8000 / 60, work_rate = 10000 / 60,
  charge_rate = 40000 / 60, power_rate = 100000 / 60,
  fiber = "angels-cellulose-fiber",
  epsilon = 0.0001,
  role = {
    repair = {hp = 160, speed = 0.07, color = {r=0.96, g=0.65, b=0.25}, tech = "service"},
    courier = {hp = 220, speed = 0.07, color = {r=0.34, g=0.76, b=0.79}, tech = "courier", min = 8, max = 72},
    scout = {hp = 130, speed = 0.095, color = {r=0.60, g=0.85, b=0.42}, tech = "survey", min = 8, max = 96},
    lab = {hp = 160, speed = 0.07, color = {r=0.75, g=0.65, b=0.95}, tech = "assay", min = 6, max = 24},
    power = {hp = 240, speed = 0.07, color = {r=0.92, g=0.49, b=0.32}, tech = "power", min = 12, max = 64},
  },
  repair_names = {"stone-wall", "gate", "small-electric-pole", "medium-electric-pole", "big-electric-pole",
                  "substation", "pipe", "pipe-to-ground"},
  repair_allowed = {},
}
for _, role in ipairs(C.roles) do
  local d = C.role[role]
  d.dock = C.prefix .. role .. "-dock"
  d.body = C.prefix .. "bot-" .. role
  d.tech = C.prefix .. d.tech
  C.station[d.dock], C.bodies[d.body] = role, role
  C.docks[#C.docks + 1] = d.dock
end
C.role.courier.port = C.prefix .. "courier-receiver"
C.role.lab.port = C.prefix .. "lab-bench"
C.role.power.port = C.prefix .. "power-terminal"
for _, role in ipairs(C.roles) do
  if C.role[role].port then C.ports[C.role[role].port] = role end
end
for _, name in ipairs(C.repair_names) do C.repair_allowed[name] = true end
C.chassis = C.prefix .. "chassis"
C.kit = C.prefix .. "sampling-kit"
C.sample = C.prefix .. "flora-specimen"
C.charge = C.prefix .. "charge-input"
C.charge_power = C.prefix .. "charge-input-power"
C.terminal = C.role.power.port
C.tree_registry = C.prefix .. "survey-trees"
C.sound = C.prefix .. "signal-"
return C

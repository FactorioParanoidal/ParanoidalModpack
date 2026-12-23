-- КПД топлива локомотивов: расход выше, КПД растёт с уровнем. Мощность поднята только МК2 и МК3.
-- MU-копии «-mu» MultipleUnitTrainControl-reforged строит позже из итоговых локомотивов.

local EFFECTIVITY = {
  ["yir_usl"] = 0.20,
  ["locomotive"] = 0.25,
  ["bob-locomotive-2"] = 0.30,
  ["bob-locomotive-3"] = 0.35,
  ["bob-armoured-locomotive"] = 0.225,
  ["bob-armoured-locomotive-2"] = 0.275,
  ["bob-armoured-locomotive-3"] = 0.325,
  ["bet-locomotive"] = 0.40,
  ["hiend_loco"] = 0.45,
}

-- мощность в kW
local POWER_KW = {
  ["bob-locomotive-2"] = 1100,
  ["bob-locomotive-3"] = 1350,
}

for name, kw in pairs(POWER_KW) do
  local loco = data.raw.locomotive[name]
  if loco then loco.max_power = kw .. "kW" end
end

for name, effectivity in pairs(EFFECTIVITY) do
  local loco = data.raw.locomotive[name]
  local field = loco and loco.energy_source and "energy_source" or "burner"
  local source = loco and loco[field]
  if source and (not source.type or source.type == "burner") and source.effectivity ~= effectivity then
    -- Cloned locomotives may share the same burner, including its smoke and
    -- category arrays. Never let the last tier change the donor's efficiency.
    local private = table.deepcopy(source)
    private.effectivity = effectivity
    loco[field] = private
  end
end

local inserters = data.raw.inserter
local burner, electric = inserters["burner-inserter"], inserters.inserter
-- Do not displace a tier inserted between these two inserters by another mod.
if burner and electric and not burner.next_upgrade and not electric.hidden
    and burner.fast_replaceable_group and burner.fast_replaceable_group == electric.fast_replaceable_group then
  burner.next_upgrade = electric.name
end

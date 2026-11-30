local graphics = "__paranoidal-deep-storage__/graphics/"
local icon = graphics .. "technology/memory-unit.png"
local press_tech_icon = graphics .. "technology/compress-memory-unit-256.png"
local function badge(tint)
	return {{icon=icon, icon_size=128, tint=tint}}
end
local work = table.deepcopy(data.raw["electric-energy-interface"]["memory-unit-powersource"])
work.name = "pds-archive-workpower"
work.localised_name = {"pds-archive.work-power"}
work.localised_description = nil
work.energy_usage = "0W"
work.energy_source.output_flow_limit = "0W"
work.flags = {"placeable-off-grid", "not-on-map", "not-blueprintable", "not-deconstructable", "not-upgradable", "not-selectable-in-game"}
local cancel = table.deepcopy(data.raw["utility-sprites"].default.close)
cancel.type, cancel.name, cancel.scale = "sprite", "pds-archive-cancel-mark", 0.5
cancel.tint = {r=1, g=0.32, b=0.30, a=1}

data:extend {
	work, cancel,
	{type="sprite", name="pds-archive-compress", filename=graphics .. "gui/compress-128.png", size=128, flags={"gui-icon"}},
	{
		type="virtual-signal", name="pds-archive-busy", icon=icon, icon_size=128,
		subgroup="virtual-signal-special", order="z[pds-archive-busy]"
	},
	{
		type="technology", name="pds-memory-archive", icon=press_tech_icon, icon_size=256,
		prerequisites={"memory-unit", "production-science-pack"},
		unit={count=400, time=45, ingredients={
			{"automation-science-pack",1}, {"logistic-science-pack",1},
			{"chemical-science-pack",1}, {"production-science-pack",1}
		}}, effects={{type="nothing", effect_description={"pds-archive.unlock-effect"}}}, order="e-a-z[pds-archive]"
	},
	{
		type="technology", name="pds-memory-archive-auto",
		icons={{icon=press_tech_icon, icon_size=256},
			{icon="__base__/graphics/icons/decider-combinator.png", icon_size=64, scale=0.27, shift={9, 8}}},
		prerequisites={"pds-memory-archive"},
		unit={count=300, time=45, ingredients={
			{"automation-science-pack",1}, {"logistic-science-pack",1},
			{"chemical-science-pack",1}, {"production-science-pack",1}
		}}, effects={{type="nothing", effect_description={"pds-archive.auto-effect"}}}, order="e-a-z[pds-archive]-b[auto]"
	},
	{
		type="technology", name="pds-memory-archive-speed-1", icons=badge({0.72, 1, 0.94}),
		localised_name={"technology-name.pds-memory-archive-speed"},
		localised_description={"technology-description.pds-memory-archive-speed"},
		prerequisites={"pds-memory-archive", "utility-science-pack"}, upgrade=true, max_level="infinite",
		unit={count_formula="1000*2^(L-1)", time=60, ingredients={
			{"automation-science-pack",1}, {"logistic-science-pack",1}, {"chemical-science-pack",1},
			{"production-science-pack",1}, {"utility-science-pack",1}
		}}, effects={{type="nothing", effect_description={"pds-archive.speed-effect"}}}, order="e-a-z[pds-archive]-a[speed]"
	}
}

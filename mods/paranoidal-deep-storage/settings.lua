data:extend {{
	type = "string-setting",
	name = "memory-unit-power-usage",
	setting_type = "runtime-global",
	default_value = "300kW",
	allowed_values = {"0W", "60kW", "180kW", "300kW", "480kW", "600kW", "1.2MW", "2.4MW", "3.6MW", "5MW", "10MW", "20MW", "50MW"}
}, {
	type = "bool-setting",
	name = "pds-world-indicators",
	setting_type = "runtime-global",
	default_value = true
}}

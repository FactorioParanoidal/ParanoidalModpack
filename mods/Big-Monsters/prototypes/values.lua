	impact_resistance = 
    {
     type = "impact",
     percent = 90,
    }
	
-- fraqueza fogo
    acid_resistances = 
    {
				{
					type = "fire",
					decrease = -10,
					percent =  -250
				},
				{
					type = "explosion",
					decrease = 0,
					percent =  40
				},
				{
					type = "laser",
					decrease = -10,
					percent = -20
				},
				{
					type = "physical",
					decrease = 15,
					percent = 60
				},
				{
					type = "acid",
					decrease = 15,
					percent = 90
				},
				impact_resistance
    }

	-- fraqueza fisica
	fire_resistances = 
	{
				{
					type = "fire",
					decrease = 50,
					percent  = 99
				},
				{
					type = "explosion",
					decrease = 50,
					percent =  80
				},
				{
					type = "laser",
					decrease = 50,
					percent =  50
				},
				{
					type = "electric",
					decrease = 50,
					percent =  50
				},				
				{
					type = "physical",
					decrease = -10,
					percent  = -180
				},
				{
					type = "acid",
					decrease = 0,
					percent = 50
				},
				impact_resistance
	}

	-- fraqueza fogo,acido, veneno
	acidweak_resistances = 
	{
				{
					type = "fire",
					decrease = -10,
					percent =  -150
				},
				{
					type = "explosion",
					decrease = 30,
					percent =  30
				},
				{
					type = "laser",
					decrease = 50,
					percent =  50
				},
				{
					type = "electric",
					decrease = 50,
					percent =  50
				},				
				{
					type = "electric",
					decrease = 40,
					percent  = 70
				},
				{
					type = "physical",
					decrease = 40,
					percent  = 90
				},
				{
					type = "poison",
					decrease = -20,
					percent =  -250
				},	
				{
					type = "acid",
					decrease = -20,
					percent =  -250
				},				
				impact_resistance
	}
	
	energy_resistances =
	{
				{
					type = "fire",
					decrease = -20,
					percent =  -200
				},
				{
					type = "explosion",
					decrease = -30,
					percent = -250
				},
				{
					type = "laser",
					decrease = 90,
					percent = 99
				},
				{
					type = "electric",
					decrease = 90,
					percent =  90
				},				
				{
					type = "physical",
					decrease = 50,
					percent = 90
				},
				impact_resistance
	}


	strong_resistances =
	{
				{
					type = "explosion",
					decrease = 50,
					percent = 50
				},
				{
					type = "fire",
					decrease = 90,
					percent =  90
				},
				{
					type = "laser",
					decrease = -10,
					percent = -200
				},
				{
					type = "electric",
					decrease = -10,
					percent =  -200
				},				
				{
					type = "physical",
					decrease = 50,
					percent =  99
				},
				impact_resistance

	}

	volcano_resistances =
	{
				{
					type = "explosion",
					percent =  50
				},
				{
					type = "fire",
					percent =  100
				},
				{
					type = "laser",
					decrease = 20,
					percent =  20
				},
				{
					type = "electric",
					decrease = 20,
					percent =  20
				},				
				{
					type = "physical",
					percent =  50
				},
				{
					type = "poison",
					percent =  100
				},	
				{
					type = "acid",
					decrease = 20,
					percent =  20
				},					
				impact_resistance

	}	
	
	
	
	
-- A provider may load before or after this mod. Keep the early templates for
-- consumers of the family helpers and use the same rule for late registration.
local function add_pierce(resistances, volcano)
    if not data.raw["damage-type"]["bob-pierce"] then return end
    for _, row in pairs(resistances) do
        if row.type == "bob-pierce" then return end
    end
    resistances[#resistances + 1] = volcano and {type = "bob-pierce", percent = 100}
        or {type = "bob-pierce", decrease = 15, percent = 90}
end

add_pierce(energy_resistances)
add_pierce(strong_resistances)
add_pierce(acidweak_resistances)
add_pierce(volcano_resistances, true)
return add_pierce
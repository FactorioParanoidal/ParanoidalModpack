-- Registration order for both tiers, then their interchangeable heads.
-- Radar has two heads, no pretargeting and uses the second base at both tiers.
return {
  {name = "hmg",     kind = "ammo-turret",     order = "a", head_order = "c", front = 35, back = 40},
  {name = "gatling", kind = "ammo-turret",     order = "b", head_order = "d", front = 40, back = 45},
  {name = "lcannon", kind = "ammo-turret",     order = "c", head_order = "e", front = 50, back = 55},
  {name = "dcannon", kind = "ammo-turret",     order = "d", head_order = "f", front = 65, back = 70},
  {name = "hcannon", kind = "ammo-turret",     order = "e", head_order = "g", front = 80, back = 85},
  {name = "rocket",  kind = "ammo-turret",     order = "f", head_order = "h", front = 95, back = 100},
  {name = "plaser",  kind = "electric-turret", order = "g", head_order = "i", front = 45, back = 50},
  {name = "tlaser",  kind = "electric-turret", order = "h", head_order = "j", front = 60, back = 65},
  {name = "beam",    kind = "electric-turret", order = "i", head_order = "k", front = 35, back = 55},
  {name = "radar",   kind = "radar", head_order = "l", second_head_order = "m"},
}

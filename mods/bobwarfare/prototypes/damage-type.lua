-- Bob's Enemies can already own these types. Do not replace its prototypes
-- (including any translations or flags installed by an earlier provider).
for _, name in ipairs({"bob-pierce", "bob-plasma"}) do
  if not data.raw["damage-type"][name] then data:extend({{type = "damage-type", name = name}}) end
end

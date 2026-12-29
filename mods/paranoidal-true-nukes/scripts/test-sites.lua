-- Production modes replace the machine. The twins inherit the site's created_effect
-- and recipes, but are separate prototypes for event filters and LuaEntity.name.
local sites = {names = {}, all = {}, fusion = {}, physical = {}}
for _, base in ipairs({"nuclear-test-site", "fusion-test-site"}) do
  for _, suffix in ipairs({"", "-ic-mode-careful", "-ic-mode-precise"}) do
    local name = base .. suffix
    if suffix == "" or prototypes.entity[name] then
      sites.names[name] = true
      local filter = {filter = "name", name = name}
      sites.all[#sites.all + 1] = filter
      if base == "fusion-test-site" then
        sites.fusion[#sites.fusion + 1] = filter
        -- AND binds more tightly than OR: constrain every alternative, not just the last.
        sites.physical[#sites.physical + 1] = filter
        sites.physical[#sites.physical + 1] = {filter = "damage-type", mode = "and", type = "physical"}
      end
    end
  end
end
return sites

-- Shared by the two power armour owners, personal equipment and vehicles.
-- No registration at require time: providers install their own changes in
-- their own phase. A prototype's recipe and technology may have different IDs.
local raw, api, tech = data.raw, bobmods.lib.recipe, bobmods.lib.tech
local exists = bobmods.lib.item.exists
local M = {}
function M.item(name, amount) return {type = "item", name = name, amount = amount or 1} end
function M.gate(owner, parent)
  if parent and raw.technology[owner] and raw.technology[parent] then tech.add_prerequisite(owner, parent) end
end
function M.remove_gate(owner, parent)
  if raw.technology[owner] then tech.remove_prerequisite(owner, parent) end
end
function M.replace(name, old, target, gate, owner)
  if raw.recipe[name] and exists("item", target) and api.replace_ingredient(name, old, target, "item") then
    M.gate(owner or name, gate)
    return true
  end
end
function M.add(name, target, amount, gate, owner)
  if raw.recipe[name] and exists("item", target) and api.add_ingredient(name, M.item(target, amount)) then
    M.gate(owner or name, gate)
    return true
  end
end
function M.once(name, target, amount, gate, owner)
  if raw.recipe[name] and exists("item", target) and api.add_new_ingredient(name, M.item(target, amount)) then
    M.gate(owner or name, gate)
    return true
  end
end
-- Some upgrades have a fixed cost instead of carrying the old quantity over.
-- Establish the replacement before dropping the old input. Other ingredients,
-- including a namesake fluid, keep their original slots and attributes.
function M.fixed(name, old, target, amount, gate, owner)
  if old ~= target and M.add(name, target, amount, gate, owner) then
    api.remove_ingredient(name, old, "item")
    return true
  end
end
function M.fluid(name, target, amount, gate, owner)
  local recipe = raw.recipe[name]
  if not recipe or not raw.fluid[target] or not raw["recipe-category"]["crafting-with-fluid"] then return end
  if api.add_ingredient(name, {type = "fluid", name = target, amount = amount}) then
    api.set_main_category(recipe, "crafting-with-fluid")
    M.gate(owner or name, gate)
    return true
  end
end

-- A colour set is one family. A third party might supply the coloured tools
-- but not the common sample. Do not put that missing sample in a lab bill.
local gold, alien = "bob-science-pack-gold", "bob-alien-science-pack"
function M.alien_family()
  if not (exists("item", gold) and exists("item", alien)) then return false end
  for _, color in ipairs({"blue", "orange", "purple", "yellow", "green", "red"}) do
    if not exists("item", alien .. "-" .. color) then return false end
  end
  return true
end
-- Callers select the family once before applying the tier schedule.
function M.science(name, ...)
  local research = raw.technology[name]
  if not (research and research.unit) then return end
  local packs = {{gold, 1}, {alien, 1}}
  for _, color in ipairs({...}) do
    local pack = color == "space" and "space-science-pack" or alien .. "-" .. color
    if not exists("item", pack) then return end
    packs[#packs + 1] = {pack, 1}
  end
  tech.set_science_packs(name, packs)
  return true
end
function M.shields(stem)
  for tier = 5, 6 do
    local name, module = stem .. tier, "bob-productivity-module-" .. (tier - 1)
    if raw.module[module] then M.gate(name, module) end
  end
end
return M

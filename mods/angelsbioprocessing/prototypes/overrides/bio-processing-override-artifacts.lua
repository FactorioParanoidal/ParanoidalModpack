local api, trigger = angelsmods.functions, angelsmods.trigger
local OV, plates = api.OV, bobmods and bobmods.plates
local group = "angels-bio-processing-alien"
local function apply(family)
  local color = family.color
  local suffix = color == "base" and "" or "-" .. color
  local pre = "angels-alien-pre-artifact-" .. color
  local small = "angels-small-alien-artifact" .. suffix
  if not trigger.artifacts[color] then
    api.hide(pre)
    OV.disable_recipe({pre, small})
    return
  end

  local paste = trigger.bio_pastes[family.metal]
  if plates and family.gem and (not family.needs_paste or paste) then
    local gem = "bob-" .. family.gem .. "-4"
    if data.raw.item[gem] then OV.modify_input(pre, {type = "item", name = gem, amount = 1}) end
  end
  local target = "bob-small-alien-artifact" .. suffix
  if not data.raw.item[target] then
    OV.disable_recipe(small)
    return
  end
  OV.modify_output(small, {type = "item", name = target, amount = "angels-void"})
  if paste or (color == "base" and angelsmods.exploration) then
    api.move_item(target, group .. "-small", family.order)
  end
  api.move_item("bob-alien-artifact" .. suffix, group .. "-large", family.order)
  if color ~= "base" then
    OV.patch_recipes({{name = "angels-alien-artifact" .. suffix .. "-from-basic", subgroup = group .. "-large-convert"}})
  end
end
for _, family in ipairs(require("prototypes.artifact-families")) do apply(family) end

if not trigger.artifacts.base then
  OV.disable_technology("angels-bio-processing-alien-3")
elseif data.raw.technology["bob-artifact-processing"] then
  OV.add_prereq("bob-artifact-processing", "angels-bio-processing-alien-3")
end
local resources = data.raw["item-subgroup"]["bob-alien-resource"]
if plates and resources then
  resources.group, resources.order = group, "e[alien-products]-d[resources]"
end

local function enable_filters(chest)
  if not chest then return end
  -- Upgrade barred inventories without overriding special or opt-out modes.
  local mode = chest.inventory_type
  if mode == nil or mode == "with_bar" then
    chest.inventory_type = "with_filters_and_bar"
  end
end

local containers = data.raw.container
local logistic = data.raw["logistic-container"]
for _, name in ipairs({
  "wooden-chest", "iron-chest", "steel-chest", "bob-brass-chest", "bob-titanium-chest",
  "bi-wooden-chest-large", "bi-wooden-chest-huge", "bi-wooden-chest-giga", "mini-steel-chest"
}) do
  enable_filters(containers[name])
end

local modes = {"active-provider", "passive-provider", "storage", "buffer", "requester"}
for _, mode in ipairs(modes) do
  local name = mode .. "-chest"
  enable_filters(logistic[name])
  enable_filters(logistic["bob-" .. name .. "-2"])
  enable_filters(logistic["bob-" .. name .. "-3"])
  enable_filters(logistic["mini-logistic-chest-" .. mode])
end

if mods.Warehousing then
  local linked = data.raw["linked-container"]
  for _, family in ipairs({"warehouse", "storehouse"}) do
    enable_filters(containers[family .. "-basic"])
    enable_filters(linked and linked["linked-" .. family])
    for _, mode in ipairs(modes) do
      enable_filters(logistic[family .. "-" .. mode])
    end
  end
end

if mods.WideChests then
  -- WideChests registers each generated shape on its split tool, including add-on shapes.
  local tool = data.raw["selection-tool"]["WideChests_merge-chest-selector"]
  local merged = tool and tool.alt_select and tool.alt_select.entity_filters
  if merged then
    for _, name in ipairs(merged) do
      enable_filters(containers[name] or logistic[name])
    end
  end
end

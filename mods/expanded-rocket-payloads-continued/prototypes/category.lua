local groups = {{
    type = 'item-group', name = 'satellites', order = 'xx',
    icon = '__expanded-rocket-payloads-continued__/graphic/advanced-probe-128.png', icon_size = 128,
}}
-- Historical spellings are referenced by recipes and the pack's menu layer.
for index, name in ipairs({'buildings', 'satellites', 'satellite-intermediaries', 'Space-Shuttles',
    'shuttle-processies', 'space-mining', 'building-recipies', 'satellite-data'}) do
    groups[#groups + 1] = {type = 'item-subgroup', name = name, group = 'satellites',
        order = string.char(string.byte('a') + index - 1) .. '-' .. index}
end
data:extend(groups)

-- Late copy: other mods can change the logistic-system unit during data-updates.
-- The pack may independently replace the science packs after this step.
if not settings.startup['Warehousing-copy-logistic-system'].value then return end
local technology = data.raw.technology
local source = technology['logistic-system']
local target = technology['warehouse-logistics-research-2']
if not (source and source.unit and target and target.unit) or source.research_trigger or target.research_trigger then return end
local bill = source.unit
if not (bill.ingredients and bill.ingredients[1]) or type(bill.time) ~= 'number' or bill.time <= 0 then return end
-- A compatibility layer can remove a pack or leave an unfinished override.
-- Never propagate a broken list to an otherwise independent research.
local seen = {}
for _, row in ipairs(bill.ingredients) do
    local name, amount = row.name or row[1], row.amount or row[2]
    if not name or seen[name] or type(amount) ~= 'number' or amount <= 0 then return end
    seen[name] = true
end
local unit = table.deepcopy(bill)
if unit.count and not unit.count_formula then
    if type(unit.count) ~= 'number' or unit.count < 1 or unit.count % 1 ~= 0 or unit.count >= 2 ^ 63 then return end
    unit.count = math.floor(unit.count * 2)
elseif not unit.count and type(unit.count_formula) == 'string' and unit.count_formula ~= '' then
    -- The unnumbered source starts at level 1, while the destination ends in -2.
    -- Substitute only the level variable, never the first letter of log2 or another name.
    local cost = unit.count_formula:gsub('%f[%a_][lL]%f[^%w_]', '(1)')
    unit.count_formula = '2*(' .. cost .. ')'
else
    return
end
target.unit = unit

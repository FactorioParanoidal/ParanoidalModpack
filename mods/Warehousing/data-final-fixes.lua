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
local count, formula = bill.count, bill.count_formula
if count and not formula then
    if type(count) ~= 'number' or count < 1 or count % 1 ~= 0 or count >= 2 ^ 63 then return end
    count = math.floor(count * 2)
elseif not count and type(formula) == 'string' and formula ~= '' then
    -- The unnumbered source starts at level 1, while the destination ends in -2.
    -- Substitute only the level variable, never the first letter of log2 or another name.
    local cost = formula:gsub('%f[%a_][lL]%f[^%w_]', '(1)')
    formula = '2*(' .. cost .. ')'
else
    return
end
local unit = table.deepcopy(bill)
unit.count, unit.count_formula = count, formula
target.unit = unit

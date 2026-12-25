-- Each viewer owns a quantity draft; the actual order belongs to the post.
-- Keep baselines on the controls themselves, not on the shared record.
local post = require("scripts.expansion.post")
local M = {}

local function baseline(record)
    local order = record.order
    return {unit = record.id, revision = record.order_revision or 0, item = order.item or "",
        quality = order.quality, required = order.required, repeating = order.repeating}
end

local function matches(tags, record)
    local order = record.order
    return tags and tags.unit == record.id and tags.revision == (record.order_revision or 0)
        and tags.item == (order.item or "") and tags.quality == order.quality
        and tags.required == order.required and tags.repeating == order.repeating
end

function M.snapshot(record)
    local tags = baseline(record)
    tags.state, tags.facing = record.state, record.facing
    tags.circuit, tags.payment = record.circuit, post.operations_per_material()
    return tags
end

function M.current(tags, record)
    return matches(tags, record) and tags.state == record.state and tags.facing == record.facing
        and tags.circuit == record.circuit and tags.payment == post.operations_per_material()
end

function M.chances_current(tags, record)
    return tags and tags.unit == record.id and tags.item == (record.order.item or "") and tags.quality == record.order.quality
        and tags.payment == post.operations_per_material()
end

function M.draft(frame, unit)
    if not frame or frame.tags.unit ~= unit then return end
    local inside = frame.ic_inside
    local body = inside and inside.ic_body
    local row = body and body.ic_recipe
    local field = row and row.ic_post_required
    if field and field.text ~= tostring(field.tags.required) then
        return {text = field.text, tags = field.tags}
    end
end

function M.field_tags(record)
    local tags = baseline(record)
    tags.ic = "post-required"
    return tags
end

-- A second confirmation after seeing the new authoritative value is an
-- explicit overwrite. Both Enter and the check mark use this same path.
function M.confirm(player, record, field)
    if not (field and field.valid) then return end
    local value = tonumber(field.text)
    if not value or value < 1 or value > 1000000 or value ~= math.floor(value) then
        player.print({"ic-quality.order-invalid-count"})
        return
    end
    if not matches(field.tags, record) then
        player.print({"ic-quality.order-changed", record.order.required})
        field.tags = M.field_tags(record)
        return
    end
    post.set_order(record, {required = value})
    field.tags = M.field_tags(record)
    field.text = tostring(record.order.required)
end

return M

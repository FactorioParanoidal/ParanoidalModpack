-- Never recreate freight from a descriptor. A live stack has exactly one owning inventory.
local C = require("field.shared")
local U = require("field.runtime.common")
local M = {}
local supported = {item=true, tool=true, ["repair-tool"]=true, ammo=true}

function M.chest(e)
  if U.valid(e) and e.type == "container" and (C.station[e.name] or C.ports[e.name]) then
    local inventory = e.get_inventory(defines.inventory.chest)
    if U.valid(inventory) then return inventory end
  end
end

function M.free(inv)
  if not U.valid(inv) then return end
  -- The mod's containers are normal unfiltered inventories. Honoring a bar here also keeps recovery safe
  -- if a later pack version gives a port a limiter; no insertion into red slots.
  local stack, index = inv.find_empty_stack()
  if stack and (not inv.supports_bar() or index < inv.get_bar()) then return stack end
end

function M.swap(src, dst)
  return src and dst and src.valid and dst.valid and src.valid_for_read and not dst.valid_for_read
    and dst.swap_stack(src) and not src.valid_for_read and dst.valid_for_read
end

-- A partial unload is allowed. Report a watched slot only after its stack actually moved;
-- an already empty slot (e.g. a removed prototype) is not evidence of delivery.
function M.move_all(src, dst, watched)
  if not (U.valid(src) and U.valid(dst)) then return false end
  local delivered
  for i = 1, #src do
    local s = src[i]
    if s.valid_for_read then
      local to = M.free(dst)
      if not (to and M.swap(s, to)) then return false, delivered end
      if i == watched then delivered = to end
    end
  end
  return true, delivered
end

function M.shippable(s)
  if not (s and s.valid_for_read and supported[s.prototype.type]) then return false end
  return s.prototype.get_spoil_ticks(s.quality) == 0 and not s.is_item_with_tags
    and not s.is_item_with_inventory and not s.is_item_with_entity_data and not s.grid
end

function M.plain(s, name)
  return s and s.valid_for_read and s.name == name and s.prototype.type == "item" and s.health == 1
    and s.prototype.get_spoil_ticks(s.quality) == 0
end

function M.repair(s)
  return s and s.valid_for_read and s.is_repair_tool and not s.prototype.infinite and s.durability > C.epsilon
    and s.prototype.get_spoil_ticks(s.quality) == 0
end

-- A normal receiver stays exclusive. Supply points accept only their own inputs
-- and can be shared by multiple couriers (e.g. cuttings and soil for one bench).
local repair, scout, bench = C.role.repair.dock, C.role.scout.dock, C.role.lab.port
M.supply = {[repair]=true,[scout]=true,[bench]=true}
M.destinations = {C.role.courier.port,repair,scout,bench}
function M.accepts(name, item)
  if name==C.role.courier.port then return true end
  if name==repair then
    local tool=prototypes.item[item]
    return tool and tool.type=="repair-tool" and not tool.infinite
  end
  if name==scout then return item==C.kit or (item==C.seedling and script.active_mods["Bio_Industries_2"]~=nil) end
  return name==bench and (item==C.sample or item=="wood" or (item==C.soil and script.active_mods["Bio_Industries_2"]~=nil))
end

-- Recheck demand on arrival as well. Never reserve another service's last empty
-- slot: a returning tool, a sample or the product must still fit after delivery.
function M.delivery_slot(inv, target, stack, demand, partner)
  local to=M.free(inv)
  if not to then return nil,"full" end
  if not M.supply[target] then return to end
  if not (stack.valid_for_read and M.accepts(target,stack.name) and
      (target==repair and M.repair(stack) or M.plain(stack,stack.name))) then return nil,"wrong-supply" end
  local free=inv.count_empty_stacks(false,false)
  if free<2 then return nil,"supply-full" end
  local name,quality=stack.name,stack.quality.name
  local need=demand or (name=="wood" and 3 or name==C.seedling and 4 or 1)
  for i=1,#inv do
    local s=inv[i]
    if s.valid_for_read and s.quality.name==quality then
      if s.name==name and (target==repair and M.repair(s) or M.plain(s,name)) then
        need=need-s.count
        if need<=0 then return nil,"stocked" end
      elseif partner and M.plain(s,partner) then partner=nil end
    end
  end
  -- A two-input table also needs room for the missing half of the batch.
  -- The second-to-last slot is for a matching pair, not a sixth spare grade.
  if partner and free<3 then return nil,"pair-room" end
  return to,nil,partner~=nil
end

function M.take(src, dst, n)
  if not (src and src.valid_for_read and dst and dst.valid and src.count >= n and n > 0) then return false end
  local before = dst.valid_for_read and dst.count or 0
  local previous = src.count
  local name, quality = src.name, src.quality.name
  dst.transfer_stack(src, n)
  -- A rejected partial still lives in one of the two inventories. The caller returns actual holdings.
  return dst.valid_for_read and dst.name == name and dst.quality.name == quality
    and dst.count - before == n and previous - (src.valid_for_read and src.count or 0) == n
end

function M.index(inv, accept, argument)
  if not U.valid(inv) then return end
  for i = 1, #inv do if accept(inv[i], argument) then return i end end
end

function M.convert(inv, input_slots, output_slot, name, count, quality)
  local dest = inv[output_slot]
  if dest.valid_for_read or not (prototypes.item[name] and prototypes.quality[quality]) then return false end
  for _, i in ipairs(input_slots) do
    if not inv[i].valid_for_read or inv[i].quality.name ~= quality then return false end
  end
  -- The new object is private until escrow commits. No calls outside the mod during the conversion.
  local ok = dest.set_stack{name=name, count=count, quality=quality}
  if not (ok and dest.valid_for_read and dest.count == count and dest.name == name and dest.quality.name == quality) then
    if dest.valid_for_read then dest.clear() end
    return false
  end
  for _, i in ipairs(input_slots) do inv[i].clear() end
  return true
end

return M

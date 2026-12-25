-- Shield payments share the live balances until the scheduled volley ends.
-- An intercept must secure a survivable amount before it can drain ANY tower.
return function(joules, cooldown)
  local balances, pending = {}, {}

  local function available(g)
    local balance = balances[g]
    if balance then return balance end
    local buf = g.buf
    if not (buf and buf.valid) then return 0 end
    return buf.energy
  end

  local function debit(g, amount, balance, tick, stats)
    -- An already empty donor did not pay and was not broken by this hit.
    if amount <= 0 then return end
    if not balances[g] then pending[#pending + 1] = g end
    local left = balance - amount
    balances[g], g.est = left, left
    g.paid = g.paid + amount
    if left == 0 then
      g.broken = tick + cooldown
      stats.broken = stats.broken + 1
    end
  end

  local function flush()
    for i = #pending, 1, -1 do
      local g = pending[i]
      if g.buf and g.buf.valid then g.buf.energy = balances[g] end
      balances[g], pending[i] = nil, nil
    end
  end

  local function ready(g, tick)
    return g and g.on and g.broken < tick and g.buf and g.buf.valid
  end

  -- t.gens is in distance, then unit order. Original index breaks charge ties.
  local function fuller(a, b)
    if a.charge == b.charge then return a.order < b.order end
    return a.charge > b.charge
  end

  local function pay(t, gens, stats, hp, tick, minimum)
    minimum = minimum or 0
    if hp <= 0 or hp < minimum then return 0 end
    local first, best
    local list = t.gens
    for i = 1, #list do
      local g = gens[list[i]]
      if ready(g, tick) then
        local charge = g.est / g.cap
        if not first or charge > best then first, best = g, charge end
      end
    end
    if not first then return 0 end
    local need = hp * joules
    local amount = available(first)
    if amount >= need then
      debit(first, need, amount, tick, stats)
      return hp
    end
    -- Most repairs finish above, without a sort or temporary tables. Only the
    -- fallback orders donors; never search all links again for each empty one.
    local others
    if #list > 1 then
      others = {}
      for i = 1, #list do
        local g = gens[list[i]]
        if g ~= first and ready(g, tick) then
          others[#others + 1] = {gen = g, charge = g.est / g.cap, order = i}
        end
      end
      if #others > 1 then table.sort(others, fuller) end
    end
    local total, used = amount, 0
    if others then
      for i = 1, #others do
        local entry = others[i]
        entry.balance = available(entry.gen)
        total, used = total + entry.balance, i
        if total >= need then break end
      end
    end
    if total <= 0 or total < minimum * joules then return 0 end
    debit(first, amount, amount, tick, stats)
    if used > 0 then stats.fallback = stats.fallback + 1 end
    local remaining = need - amount
    for i = 1, used do
      local entry = others[i]
      local take = math.min(remaining, entry.balance)
      debit(entry.gen, take, entry.balance, tick, stats)
      remaining = remaining - take
    end
    if total >= need then return hp end
    return total / joules
  end

  return pay, flush
end

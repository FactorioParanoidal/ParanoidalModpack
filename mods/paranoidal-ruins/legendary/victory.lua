-- The manifest closes to new teams when the hall is solved. A discovery,
-- a later visit or the right to recover abandoned cargo is not an entry.
local V = {}

function V.teams(site)
  local receipt = site.cargo
  if not site.forced and receipt and not receipt.claim_only then return receipt.teams end
end

-- A lost entrance keeps its history. An older hall can own the only receipt,
-- or finish after its entrance disappeared. Never count the room separately.
function V.won_at(home, index, sites)
  if not home.portal or home.forced then return end
  local owner, tick = home, home.solved
  if home.room and (not home.cargo or not tick) then
    local room = sites[home.room]
    if room and room.parent == home.id and not room.forced then
      -- As for collection, only a missing receipt delegates to the room.
      -- Never override an explicit claim-only receipt with another roster.
      if not home.cargo then owner = room end
      tick = tick or room.solved
    end
  end
  local teams = V.teams(owner)
  if teams and teams[index] then return tick end
end

function V.summary(sites, index, eligible)
  local wins, first_found, first_won = {}, nil, nil
  for _, site in pairs(sites) do
    local found = not site.parent and not site.forced and site.found and site.found[index]
    if found then
      if type(found) == "number" and (not first_found or found < first_found) then first_found = found end
      local won = V.won_at(site, index, sites)
      -- Old outdoor vaults have no crew list. Keep their original discovery
      -- rule, except where the dates prove the visit came after the win.
      if not site.portal and (site.state == "solved" or site.solved) then
        if not (type(site.solved) == "number" and type(found) == "number" and found > site.solved) then
          won = site.solved or true
        end
      end
      if won and eligible[site.kind] then
        wins[site.kind] = true
        if type(won) == "number" and (not first_won or won < first_won) then first_won = won end
      end
    end
  end
  return table_size(wins), first_found, first_won
end

return V

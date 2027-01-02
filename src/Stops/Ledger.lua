-- Accounts for what we sell, what comes back, and what it cost.
local _, ns = ...
local L = {}
ns.Ledger = L

-- Real profit so far, in whole copper. Nil until goods we posted have sold, or expired with a known deposit.
function L.Earned() return ns.char.earned and math.floor(ns.char.earned) end

local LATE = 300 -- seconds that our estimate of when the money comes can be late, or a sale may show longer than told
local function sooner(a, b) return a.due < b.due end
-- The sales that money in the mail at this time can be for. Match the invoice price before comparing payout times.
local function salesPaid(name, at, unit)
  local out = {}
  for _, k in ipairs(ns.char.sold) do
    if k.name == name and k.left > 0 and k.due <= at + LATE then out[#out + 1] = k end
  end
  table.sort(out, function(a, b)
    local am, bm = a.unit == unit, b.unit == unit
    if am ~= bm then return am end
    return sooner(a, b)
  end)
  return out
end

-- Money still to come, in copper: in the mailbox, from auctions if all of them sell, and from those that sold but whose
-- money is not in the mail yet. As last seen, plus the sales that were paid out since.
-- The last: { copper, due, { name, qty, copper }... }, one for each product, the first to come first. due: when that one comes.
function L.Coming()
  local seen, now, auctions = ns.char.cash or { copper = 0, at = 0 }, time(), 0
  local mailbox, sales, byName = seen.copper, { copper = 0 }, {}
  for id, n in pairs(ns.char.listed) do auctions = auctions + n * (ns.char.asked[id] or 0) end
  local mailed = {} -- units of each sale whose money we saw in the mailbox
  for name, prices in pairs(seen.units or {}) do
    local candidates = salesPaid(name, seen.at)
    local function match(n, unit)
      for _, k in ipairs(candidates) do
        if not unit or k.unit == unit then
          local counted = mailed[k] or 0
          local qty = math.min(n, k.left - counted)
          mailed[k], n = counted + qty, n - qty
        end
      end
      return n
    end
    local rest = 0
    for unit, qty in pairs(prices) do rest = rest + match(qty, unit) end
    match(rest)
  end
  local sold = { unpack(ns.char.sold) }
  table.sort(sold, sooner)
  for _, k in ipairs(sold) do
    local left = k.left - (mailed[k] or 0)
    if left > 0 then
      local net = ns.Planner.Net(k.unit * left)
      if k.due > now then
        sales.due = sales.due or k.due
        local s = byName[k.name]
        if not s then s = { name = k.name, qty = 0, copper = 0 } byName[k.name], sales[#sales + 1] = s, s end
        s.qty, s.copper, sales.copper = s.qty + left, s.copper + net, sales.copper + net
      elseif k.due > seen.at then mailbox = mailbox + net end
    end
  end
  return mailbox, auctions, sales
end

-- Adds to Earned, and to what the log shows of this product under Status. profit: nil when unknown.
local function tally(id, sold, unsold, profit, gap)
  if profit then ns.char.earned = (ns.char.earned or 0) + profit end
  if id then ns.Total(id, sold, unsold, profit, gap) end
end

-- An enchant makes no goods to sell, so what its materials cost is lost at once.
function L.Enchanted(name, spent)
  tally(nil, 0, 0, -spent)
  ns.char.enchantCost = (ns.char.enchantCost or 0) + spent
  ns.Log("crafted", { name = name, qty = 1, copper = -spent, profit = -spent })
end

-- The most one of our unsold goods cost, by name: old and new ones look the same. Nil for goods we did not post.
function L.UnitCost(name) return (ns.char.posted[name] or {}).most end

-- The highest known deposit in the pool, for a cancel that must pay even for the dearest one.
function L.PostingDeposit(name) return (ns.char.posted[name] or {}).maxDeposit end

-- What the player bought for himself is in the log, but is no profit of ours.
local function logOwn(kind, id, name, qty, copper)
  if qty ~= 0 then ns.Log(kind, { id = id, name = name, qty = qty, copper = copper, why = "Bought by you" }) end
end

-- gain: what the plan expects of each one sold. loss: what each may lose, the least of all that are unsold.
-- own: how many of them the player bought for himself.
function L.Posted(id, qty, unitCost, gain, loss, own, deposit)
  local name = ns.Name(id)
  local most = math.max(L.UnitCost(name) or 0, unitCost)
  local p = ns.char.posted[name] or { qty = 0, cost = 0, loss = loss, deposit = 0, maxDeposit = 0 }
  local totalDeposit = p.deposit and deposit and p.deposit + qty * deposit
  ns.char.posted[name] = { id = id, qty = p.qty + qty, cost = p.cost + qty * unitCost, most = most, gain = gain,
    loss = p.loss and loss and math.min(p.loss, loss), own = (p.own or 0) + (own or 0), deposit = totalDeposit,
    maxDeposit = totalDeposit and math.max(p.maxDeposit, deposit) }
end

-- Goods that sold or came back: how many of them we posted, what those cost, their ID, which a sale does not tell,
-- and how many of them the player bought for himself: ours go first.
-- Their auctions ended, maybe since we last counted them: no more are on sale than we still have unsold, less the
-- returned ones in the mail.
local function settle(name, qty)
  local p = ns.char.posted[name]
  if not p then return 0, 0, nil, 0 end
  local n = math.min(qty, p.qty)
  local own = math.max(0, (p.own or 0) - (p.qty - n))
  local cost = p.cost * n / p.qty
  local deposit = p.deposit and p.deposit / p.qty
  local left = p.qty - n
  if left == 0 then ns.char.posted[name] = nil
  else
    p.qty, p.cost, p.own = left, p.cost - cost, (p.own or 0) - own
    p.deposit = deposit and deposit * left
  end
  local before = ns.Listed(p.id)
  ns.CountAtMost("listed", p.id, math.max(0, left - ns.Returning(p.id)))
  if ns.Listed(p.id) ~= before then ns.Auction.ForgetUndercut(p.id) end
  return n, cost, p.id, own, deposit
end

-- Returns the ID of goods we posted, nil for others, and the part of the sale that is our work.
local function sold(m)
  local p = ns.char.posted[m.item]
  local ours, part
  if m.unit then
    local n, cost, id, own = settle(m.item, m.count)
    logOwn("sold", id, m.item, own, m.cash * own / m.count)
    if n > own then
      ours, part = id, (n - own) / m.count
      -- The money includes the deposit we paid when posting.
      local profit = (m.cash - m.deposit) * part - cost * (n - own) / n
      tally(id, n - own, 0, profit, p.gain and profit - p.gain * (n - own))
      ns.Log("sold", { id = id, name = m.item, qty = n - own, copper = m.cash * part, profit = profit })
    end
  elseif p then ns.Log("sold", { id = p.id, name = m.item, copper = m.cash }) end -- without a count, the cost is unknown too
  ns.Sources.AddSales(m.item, m.count, 0, m.unit)
  return ours, part
end

-- The Auction House shows each sale until its money is mailed, about an hour later: count it at once.
-- char.sold: { key, name, left, due, unit, id, part }. left: units whose mail has not come. due: when it comes.
-- unit: the price we counted for one. id: only for goods we posted.
-- part: how much of the sale is our work, all of it when not told.
local KEPT = 30 * ns.DAY -- mail is kept for 30 days
-- auctions: all sold ones on show. False when a name still has to load: then they must be read again.
function L.CountSold(auctions)
  local now, known, seen, all = time(), {}, {}, true
  for _, k in ipairs(ns.char.sold) do
    if now < k.due + (k.left > 0 and KEPT or LATE) then known[#known + 1] = k end
  end
  ns.char.sold = known
  for _, a in ipairs(auctions) do
    local name, total, wait = ns.Name(a.itemKey.itemID), a.buyoutAmount, a.timeLeftSeconds or 0
    local key = table.concat({ a.auctionID or 0, a.quantity, total or 0 }, ":")
    local old
    for _, k in ipairs(known) do old = old or not seen[k] and k.key == key and now < k.due + LATE and k end
    if old then
      seen[old] = true
    elseif name == ns.LOADING then
      all = false
    -- Left to the mail: a sale by bid has another price, and a random suffix another name.
    elseif total and wait > 0 and not a.bidAmount and (a.itemKey.itemSuffix or 0) == 0 then
      local new = { key = key, name = name, left = a.quantity, due = now + wait, unit = total / a.quantity }
      known[#known + 1], seen[new] = new, true
      new.id, new.part = sold({ item = name, count = a.quantity, unit = new.unit, cash = ns.Planner.Net(total), deposit = 0 })
    end
  end
  return all
end

-- A mail with the money of a sale: only what was not counted at the Auction House is new.
function L.Paid(m)
  local rest = m.count
  for _, k in ipairs(m.unit and salesPaid(m.item, time(), m.unit) or {}) do
    local n = math.min(rest, k.left)
    k.left, rest = k.left - n, rest - n
    -- The invoice has the actual cut and includes the deposit we already paid when posting.
    if n > 0 and k.id then
      local change = ((m.cash - m.deposit) * (n / m.count) - ns.Planner.Net(k.unit * n)) * (k.part or 1)
      if change ~= 0 then
        tally(k.id, 0, 0, change, change)
        if math.abs(change) >= 1 then -- do not log a second sale for copper rounding
          ns.Log("sold", { id = k.id, name = m.item, copper = change, profit = change }) -- nothing more was sold
        end
      end
    end
  end
  local part = rest / m.count
  if rest > 0 then sold({ item = m.item, count = rest, unit = m.unit, cash = m.cash * part, deposit = m.deposit * part }) end
end

-- Where goods that come back are counted, by the kind of their mail.
L.BACK = { cancelled = "returning", expired = "expired" }
function L.Returned(m, count)
  local before = ns.Unsold(m.id)
  if m.kind == "cancelled" then ns.Auction.CollectedCancel(m.id, count) end
  ns.Count(L.BACK[m.kind], m.id, -count) -- in the bags now
  ns.Brought(m.id, count)
  local unit, loss = L.UnitCost(m.item), (ns.char.posted[m.item] or {}).loss
  local n, _, _, own, deposit = settle(m.item, count)
  ns.Count("own", m.id, own)
  logOwn(m.kind, m.id, nil, own)
  local ours = n - own
  if ours > 0 then
    local lost = deposit and -ours * deposit -- the goods keep their value, the deposit is gone
    tally(m.id, 0, m.kind == "expired" and ours or 0, lost)
    ns.Log(m.kind, { id = m.id, qty = ours, copper = lost, profit = lost })
  end
  if m.kind == "expired" then ns.Sources.AddSales(m.item, 0, count) end -- a cancel says nothing about demand
  if unit and unit > 0 then ns.Pay(m.id, unit) end
  local l = ns.Line(m.id)
  if l then
    if unit then ns.Planner.Inherit(l, { toPost = 0, unitCost = unit, loss = loss }) end -- they may allow less of a loss
    return ns.Planner.Returned(l, count, count - (before - ns.Unsold(m.id)))
  end
  if not unit or unit == 0 and not ns.Core.Cleans() then return end -- loot is the player's own again
  -- Ours, but no longer in the plan: a line of its own, only to post them again.
  local new = ns.GoodsLine(m.id, n, unit, loss)
  if unit == 0 then ns.Planner.Spare(new) end
  ns.Core.AddLine(new)
end

-- own: how many of them the player bought for himself. Less than zero for goods that came back.
local function vendored(id, qty, own, unit, cost)
  logOwn("vendored", id, nil, own, unit * own)
  qty = qty - own
  if qty == 0 then return end
  local profit = (unit - cost) * qty
  tally(id, qty, 0, profit)
  ns.Log("vendored", { id = id, qty = qty, copper = unit * qty, profit = profit })
end
-- Paid goods went to a vendor. unit: what he pays for one. cost: what we paid. Returns how many were the player's own.
function L.Vendored(id, qty, unit, cost)
  local own = ns.TakeOwn(id, qty)
  vendored(id, qty, own, unit, cost)
  return own
end
-- The player bought them back: as if they were never sold.
function L.BoughtBack(id, qty, own, unit, cost)
  vendored(id, -qty, -own, unit, cost)
  ns.Count("own", id, own)
  ns.Unlog("vendored", id)
  if cost > 0 then ns.Pay(id, cost) end -- a new plan may have forgotten it. Loot stays unpaid
end

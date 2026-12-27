-- Plays random visits, and checks what must always hold. A failure names its run and what was done.
local G, S = ...
local RUNS, STEPS = 60, 40

local state -- our own random numbers, so that a run is the same on every machine
local function random(n) state = (state * 16807) % 2147483647 return state % n + 1 end

local function char() return OneButtonGoldCharDB end
local CLOSED = { ah = "AUCTION_HOUSE_CLOSED", mail = "MAIL_CLOSED", merchant = "MERCHANT_CLOSED" }
local function leave() for where, event in pairs(CLOSED) do if G.ns.at[where] then G.fire(event) end end end
-- All our auctions of Item5 end, and the goods come back by mail.
local function back(kind)
  local n = char().listed[5]
  if not n or G.ns.at.mail then return end
  if kind == "cancelled" then G.ns.Count("returning", 5, n) G.ns.Count("listed", 5, -n) end
  G.owned = {}
  table.insert(G.inbox, { kind = kind, id = 5, n = n })
end

local ACTS = {
  { "click", function() G.ns.Core.Run() end },
  { "Auction House", function() leave() G.fire("AUCTION_HOUSE_SHOW") G.second() end },
  { "listings", function() local live = G.ns.Auction.live if live and G.market[live.id] then G.results(live.id) end end },
  { "wait", function() G.clock = G.clock + 1 G.second() end },
  { "mailbox", function() leave() G.fire("MAIL_SHOW") G.fire("MAIL_INBOX_UPDATE") G.deliver() end },
  { "vendor", function() leave() G.fire("MERCHANT_SHOW") end },
  { "leave", leave },
  { "to the bank", function() G.bag[5], G.bank[5] = 0, (G.bank[5] or 0) + (G.bag[5] or 0) end },
  { "from the bank", function() G.bag[5], G.bank[5] = (G.bag[5] or 0) + (G.bank[5] or 0), 0 end },
  { "expired", function() back("expired") end },
  { "cancelled", function() back("cancelled") end },
  { "skip", function() local l = G.ns.Lines()[1] if l then G.ns.Core.Skip(l) end end },
  { "plan", function() G.ns.Core.MakePlan() end },
  { "reload", function() -- changes nothing
    leave()
    local before = G.ns.Core.NextStep().text
    G.login()
    G.eq(G.ns.Core.NextStep().text, before, "the step after a reload")
  end },
  { "bags", function() G.slots = random(7) - 1 end },
}

-- What is wrong, nil when all is well.
local function broken()
  local ns, ready, inBags, seen = G.ns, false, false, {}
  for _, where in ipairs({ "mail", "listed", "returning" }) do
    for _, n in pairs(char()[where]) do if n <= 0 then return "a count of nothing: " .. where end end
  end
  for _, l in ipairs(ns.Lines()) do
    if l.left < 0 or l.toPost < 0 or l.runs < l.left then return "the counts of a line" end
    if not l.part and seen[l.output] then return "two lines for one product" end
    seen[l.output] = seen[l.output] or not l.part
    if ns.ReadyToPost(l) then ready, inBags = true, inBags or ns.Bags(l.output) > 0 end
  end
  local line, posted = ns.Line(5), char().posted.Item5
  local spare = math.max(0, ns.Bags(5) + ns.Bank(5) - (line and line.toPost or 0))
  if ns.Incoming(5) > spare + (char().mail[5] or 0) then return "goods to post count as materials" end
  if (char().listed[5] or 0) > (posted and posted.qty or 0) then return "more on sale than unsold" end
  local text = ns.Core.NextStep().text
  if text:find("at a mailbox", 1, true) then
    if #ns.ToCollect() == 0 then return "nothing to collect" end
    if inBags and not ns.FitAll(ns.ToCollect()) then return "to the mailbox with full bags" end
  end
  if text:find("from your bank", 1, true) and #ns.ToWithdraw() == 0 then return "nothing in the bank" end
  if text == "Go to the Auction House to post" and not ready then return "nothing to post" end
end

for run = 1, RUNS do
  state = run
  if run % 2 == 0 then S.two() else S.bought() end
  G.stack, G.slots = 20, 40 G.scanner(false)
  -- Some goods are on sale already, so that they can come back while others wait in the bags.
  char().listed[5], char().posted.Item5, G.owned = 60, { id = 5, qty = 60, cost = 3000 }, { { 5, 60 } }
  local done = {}
  for step = 1, STEPS do
    local act = ACTS[random(#ACTS)]
    done[step] = act[1]
    local ok, why = pcall(function() act[2]() return broken() end)
    if why or not ok then error(("run %d: %s, after: %s"):format(run, tostring(why), table.concat(done, ", ")), 0) end
  end
end

-- Exercises the presentation of the activity log.
local G, S = ...
local eq, has = G.eq, G.has
local line, entry, arrive, bought, materials = S.line, S.entry, S.arrive, S.bought, S.materials
local purchase = S.purchase
local C

do -- The log shares the main window's chrome without the empty toolbar and button areas.
  G.start(true)
  local main, log = OneButtonGoldFrame, OneButtonGoldLogFrame
  eq(log.template, main.template, "same native frame and drag template")
  eq(log.strata, main.strata, "same strata")
  eq(log.portraitHidden, main.portraitHidden, "same portrait treatment")
  eq(log.TopTileStreaks.shown, main.TopTileStreaks.shown, "same native streaks")
  eq(log.grip.template, main.grip.template, "same resize grip")
  eq(log.list.template, main.list.template, "same scroll list")
  for _, corner in ipairs({ "TOPLEFT", "BOTTOMRIGHT" }) do
    local _, _, _, x = main.Inset:GetPointByName(corner)
    local _, _, _, logX = log.Inset:GetPointByName(corner)
    eq(logX, x, "same horizontal inset at " .. corner)
  end
  eq(log.Inset.points.TOPLEFT[4], -28, "no toolbar gap")
  eq(log.Inset.points.BOTTOMRIGHT[4], 30, "no button bar gap: only the gold bar, as high as where the main window's button starts above its own")
  eq(log.gold.template, main.gold.template, "same gold bar") eq(log.gold.points.BOTTOMLEFT[2], 8, "just above the edge") eq(log.gold.points.BOTTOMLEFT[2], main.gold.points.BOTTOMLEFT[2], "at the same height")
  main:Show()
  local sounds = #G.windowSounds
  main.log.scripts.OnClick()
  eq(#G.windowSounds, sounds + 1, "opening the log plays a sound")
  eq(G.windowSounds[#G.windowSounds], SOUNDKIT.IG_CHARACTER_INFO_OPEN, "the log draw hook preserves the shared open sound")
  eq(log.list.rows[1].text, "Nothing happened yet", "the shared show hook still lets the log draw")
  table.remove(UISpecialFrames, 1) -- Let Escape close the log directly, not through the main window.
  G.escape()
  eq(main.shown, true, "Escape did not close the main window in this check")
  eq(log.shown, false, "Escape closes the log directly")
  eq(G.windowSounds[#G.windowSounds], SOUNDKIT.IG_CHARACTER_INFO_CLOSE, "plays the shared close sound")
end

do -- The total and hourly forecast use the same quest gain.
  G.start(true)
  local ns = G.ns
  OneButtonGoldCharDB.deliveryOwner = { round = 700 }
  ns.Time.Left = function() return 3600 end
  local plan = { spend = 1, profit = 100, time = 3600 }
  local rows = ns.UI.LogPlanStats(plan, ns.Time.PerHour(plan))
  eq(rows[2].note, ns.Signed(800, ns.Rounded), "the total includes the quest round")
  eq(rows[4].note, rows[2].note, "the one-hour plan shows the same gain per hour")
end

do -- A pouch is cash received, not profit.
  G.start(true)
  local ns = G.ns
  ns.Log("looted", { id = 5, qty = 1, copper = 57000 })
  OneButtonGoldLogFrame:Show()
  local day, receipt = unpack(OneButtonGoldLogFrame.list.rows)
  eq(day.note, nil, "gross loot does not add to the day's Earned total")
  eq(receipt.row.lead.text, "Looted", "the activity names the source")
  eq(receipt.note, "Received " .. ns.Rounded(57000), "gross loot is shown as received")
  eq(OneButtonGoldLogFrame.gold.earned.text, "Nothing earned yet", "the earned bar does not include gross cash")
end

-- The log: what really happened, once, newest first.
do
  local function rows() local out = {} for i, r in ipairs(OneButtonGoldLogFrame.list.rows or {}) do out[i] = (r.lead and r.row.lead.text .. " " or "") .. r.row.text:gsub("|T.-|t ", "") .. " | " .. (r.note or "") end return out end
  local function show() OneButtonGoldLogFrame:Hide() OneButtonGoldFrame:Show() OneButtonGoldFrame.log.scripts.OnClick() return rows() end
  local function count(kind) local n = 0 for _, e in ipairs(OneButtonGoldCharDB.log) do if e.kind == kind then n = n + 1 end end return n end
  G.start(true) eq(OneButtonGoldLogFrame.shown, false, "starts closed") eq(show()[1], "Nothing happened yet | ", "says so") eq(#rows(), 1, "in a row, as the main window")
  OneButtonGoldFrame.log.scripts.OnClick() eq(OneButtonGoldLogFrame.shown, false, "a second click closes it")
  show() OneButtonGoldFrame:Hide() eq(OneButtonGoldLogFrame.shown, false, "closes with the main window")
  OneButtonGoldFrame:Show() eq(OneButtonGoldLogFrame.shown, false, "and stays closed")

  C = bought() eq(count("planned"), 1, "the plan") eq(count("bought"), 1, "five stacks, one row") eq(entry("bought").qty, 100, "all of them") eq(entry("bought").copper, -5000, "what they cost")
  C_AuctionHouse.CalculateCommodityDeposit = function(_, _, qty) return 2 * qty end
  arrive(5) C.Run() eq(entry("posted").qty, 100, "posted") eq(entry("posted").unit, 1000, "for this much") G.fire("AUCTION_HOUSE_CLOSED")

  -- Mail collected by hand counts too, and once.
  local function hand(m, left) G.inbox = { m } G.openMail() G.looted = nil G.inbox = left or {} G.fire("MAIL_INBOX_UPDATE") G.tick() G.fire("MAIL_INBOX_UPDATE") G.closeMail() G.tick() end
  hand({ kind = "seller", id = 5, n = 60, cash = 60000, bid = 60000 })
  eq(OneButtonGoldCharDB.earned, 57000, "earned") eq(entry("sold").copper, 60000, "received") eq(entry("sold").profit, 57000, "profit") eq(entry("sold").id, 5, "which item") eq(OneButtonGoldDB.sales["PvP Horde"].Item5.sold, 60, "once")
  hand({ kind = "seller", id = 5, n = 10, cash = 10000, bid = 10000 }) eq(count("sold"), 1, "the same again adds up") eq(entry("sold").qty, 70, "both")
  eq(OneButtonGoldCharDB.totals[5].gap, 3500, "each earned 950, and the plan expected 900 after the cut")
  hand({ kind = "seller", id = 4, n = 3, cash = 300, bid = 300 }) eq(entry("sold").qty, 70, "not ours") eq(OneButtonGoldDB.sales["PvP Horde"].Item4.sold, 3, "but learned")
  hand({ kind = "expired", id = 5, n = 10, stacks = 2 }, { { kind = "expired", id = 5, n = 5 } }) eq(entry("expired").qty, 5, "one attachment out")
  hand({ kind = "expired", id = 5, n = 5 }) eq(entry("expired").qty, 10, "then the other") eq(entry("expired").copper, -20, "the deposit is lost") eq(line().toPost, 10, "to post again")
  local before = OneButtonGoldCharDB.earned
  G.inbox = { { kind = "seller", id = 5, n = 1, cash = 9, bid = 9 } } G.openMail() G.looted, G.hidden = nil, 9 G.inbox = { { kind = "letter", id = 4, n = 1 } } G.fire("MAIL_INBOX_UPDATE")
  eq(OneButtonGoldCharDB.earned, before, "pushed out of view by new mail: not collected") G.hidden = 0 G.closeMail() G.tick()

  -- What the window shows, after a /reload.
  G.login(true) local r = show() eq(r[1], "Current plan | ", "first") eq(r[2], "Spend | 5000c") has(r[3], "Expect | +") has(r[4], "Time | ") has(r[5], "Expect per hour | +") eq(r[6], "Items | Earned +66500c", "a section of their own") eq(r[7], "Sold Item5 x70 | +66500c")
  -- What was earned in all is no section of the list: it is in the bar under it, the same one as under the main window.
  local foot = OneButtonGoldLogFrame.gold eq(foot.moneyType, "STATIC", "the bar of the main window") has(foot.earned.text, "Earned +")
  eq(foot.rate.text, "Gold at work 1000c", "not what sold or came back since the auctions were counted") has(G.tip(foot), "In your bags")
  for _, row in ipairs(r) do eq(row:find("Status", 1, true), nil, "no section for it") end
  local function click(i) local b = OneButtonGoldLogFrame.list.rows[i].row G.click(b) r = rows() end
  for _, i in ipairs({ 2, 3, 4, 5 }) do -- all figures look the same: a label, its value, and nothing else
    local b = OneButtonGoldLogFrame.list.rows[i].row eq(b.font, GameFontHighlight, "one font") eq(b.text:find("|", 1, true), nil, "no icon and no color")
  end
  for _, i in ipairs({ 6, 1 }) do local b = OneButtonGoldLogFrame.list.rows[i].row G.click(b) end r = rows() has(r[2], "Items | Earned +") has(r[3], "Today | Earned +") has(r[4], "Expired Item5 x10 | <red>-20c") has(r[5], "Sold Item5 x70 | +66500c") has(r[6], "Posted Item5 x100 | 1000c each") has(r[7], "Bought Item5 x100 | -5000c") has(r[8], "New plan Spend 5000c | Expect +")
  do -- an item looks the same in Items and in a day
    click(2)
    local item, day = OneButtonGoldLogFrame.list.rows[3].row, OneButtonGoldLogFrame.list.rows[6].row
    eq(item.text, day.text, "icon, colour, name and amount") has(item.text, "|T") eq(item.lead.text, day.lead.text, "and the column before it")
    local tip = G.tip
    has(tip(day), "Profit +66500c") eq(tip(day):find("Sold %d%d:%d%d") ~= nil, true, "when") has(tip(item), "Profit +66480c") -- less the deposit of what expired
    for _, b in ipairs({ item, day }) do has(tip(b), "Sold ") has(tip(b), "Profit for each sold +950c") end click(2)
  end
  local row = OneButtonGoldLogFrame.list.rows[5].row has(G.tip(row), "Profit") has(table.concat(GameTooltip.lines), "Received")
  -- One row for each product and day, whatever happened in between. A log saved before is put together at login.
  do
    local kept = OneButtonGoldCharDB.log OneButtonGoldCharDB.log = {}
    local function sale(id, qty, copper, profit) return { id = id, name = "Item" .. id, qty = qty, copper = copper, profit = profit } end
    G.ns.Log("sold", sale(5, 2, 900, 800)) G.ns.Log("sold", sale(4, 2, 50, -10)) G.ns.Log("sold", sale(5, 1, 500, 400)) G.ns.Log("sold", { name = "Item5", copper = 900 }) G.ns.Refresh() G.frameEnds() r = rows()
    eq(#r, 6, "a row each") has(r[4], "Sold Item5 | Received 900c") has(OneButtonGoldLogFrame.list.rows[4].row.text, "|T1:16:16:0:0|t ") has(r[5], "Sold Item5 x3 | +1200c") has(r[6], "Sold Item4 x2 | <red>-10c") eq(entry("sold").copper, 900, "the newest last") local b0 = OneButtonGoldLogFrame.list.rows[4].row has(G.tip(b0), "Received")
    -- What was left out says what it lacked: a tool, or an item to enchant.
    G.ns.Log("skipped", { name = "Hammer", why = "No vendor known" }) G.ns.Log("targetless", { name = "2 enchants", why = G.ns.Sources.NO_TARGET })
    G.ns.Refresh() G.frameEnds() r = rows() has(r[4], "No item 2 enchants | ") has(r[5], "No tool Hammer | No vendor known")
    local now, a, b, c = G.clock, sale(5, 2, 900, 800), sale(4, 2, 50, -10), sale(5, 1, 500, 400) for _, e in ipairs({ a, b, c }) do e.kind, e.at = "sold", now end
    OneButtonGoldCharDB.log = { a, b, c } G.login(true) eq(#OneButtonGoldCharDB.log, 2, "put together") eq(OneButtonGoldCharDB.log[2].qty, 3, "nothing lost") eq(OneButtonGoldCharDB.log[2].profit, 1200, "nor its profit")
    OneButtonGoldCharDB.log = kept show() for _, i in ipairs({ 6, 1 }) do local b = OneButtonGoldLogFrame.list.rows[i].row G.click(b) end r = rows()
  end
  local drawn = OneButtonGoldLogFrame.list.rows G.ns.Refresh() G.frameEnds() eq(OneButtonGoldLogFrame.list.rows, drawn, "nothing new: not drawn again")
  -- Sections open and close. All start open. Items has the results of each product.
  local all = #r click(3) eq(#r, 3, "a day closes") has(r[3], "Today | Earned +") click(3) eq(#r, all, "and opens")
  click(1) eq(#r, all + 4, "the plan opens") click(6) eq(#r, all + 5, "and Items") eq(r[7], "Sold Item5 x70 | +66500c")
  row = OneButtonGoldLogFrame.list.rows[7].row has(G.tip(row), "Expired 10") has(table.concat(GameTooltip.lines), "Sales against the plan")
  G.ns.Total(4, 0, 2, -30) OneButtonGoldCharDB.earned = OneButtonGoldCharDB.earned + 470 click(1) click(1)
  has(G.tip(foot), "Earlier sales +500c") -- what Earned has besides the products: told by the bar, as the gold at work is
  eq(r[6], "Items | Earned +66500c", "rounded") has(r[8], "Expired Item4 x2 | <red>-30c")
  click(6) click(1)
  G.clock = G.clock + 24 * 3600 G.ns.Log("crafted", { id = 5, qty = 1 }) G.ns.Refresh() G.frameEnds() r = rows() has(r[3], "Today | ") has(r[4], "Crafted Item5 x1") has(r[5], "Yesterday | Earned +")
  G.clock = G.clock + 13.5 * 24 * 3600 G.login(true) eq(#OneButtonGoldCharDB.log, 1, "older than 14 days is gone") has(show()[9], "/") eq(OneButtonGoldCharDB.totals[5].sold, 70, "but still counted")

  -- Purchases at the Auction House, with the price that was confirmed. One that fails says so.
  purchase() eq(entry("bought").qty, 200, "logged when paid") eq(entry("bought").copper < 0, true, "with the price")
  materials() C_AuctionHouse.StartCommoditiesPurchase(1, 10) G.fire("COMMODITY_PRICE_UPDATED", 90, 900) C_AuctionHouse.ConfirmCommoditiesPurchase(1, 10) eq(entry("bought").copper, -900, "by hand too")
  G.fire("COMMODITY_PURCHASE_FAILED") eq(entry("failed").qty, 10, "failed")
end

do -- Blizzard's own sell window allows a bid with no buyout.
  bought() G.items[5], G.asks = true, true
  arrive(5) C_AuctionHouse.PostItem({ id = 5 }, 2, 1, 900, nil) G.add(5, -1)
  eq(entry("posted").qty, 1, "tracked like a manual buyout listing")
  G.login(true)
  OneButtonGoldFrame:Show() OneButtonGoldLogFrame:Show()
  local note
  for _, r in ipairs(OneButtonGoldLogFrame.list.rows) do
    if r.item and r.item.logged and r.item.logged.kind == "posted" then note = r.note end
  end
  eq(note, "No buyout", "the log can show a posted item without a fixed price")
end

-- Items: the most profit first, then by item. What has no item gets the icon of a note.
do
  C = bought()
  C_AuctionHouse.CalculateCommodityDeposit = function(_, _, qty) return 2 * qty end
  arrive(5) C.Run() G.fire("AUCTION_HOUSE_CLOSED")
  G.inbox = { { kind = "cancelled", id = 5, n = 100 } }
  G.fire("MAIL_SHOW") C.Run() G.deliver() G.closeMail()
  G.login(true) OneButtonGoldFrame:Show() OneButtonGoldLogFrame:Show()
  local found
  for _, r in ipairs(OneButtonGoldLogFrame.list.rows) do
    local e = r.item and r.item.logged
    if e and e.total and r.id == 5 then found = e end
  end
  assert(found, "the cancellation loss still belongs to the item")
  eq(found.kind, "cancelled", "Items names the cancellation")
  eq(found.qty, nil, "no false count")
  eq(found.profit, -200, "shows the lost deposit")
end

do
  G.start(true)
  for id, profit in pairs({ 10, 30, 20, 30 }) do G.ns.Total(id, 1, 0, profit) end
  local order = {}
  for _, d in ipairs(G.ns.UI.LogRows({})) do if d.item and d.item.logged.total then order[#order + 1] = d.id end end
  eq(table.concat(order, " "), "2 4 3 1", "the best first")
  eq(G.ns.UI.Item({ id = 5 }).icon, nil, "an item has its own icon")
end

-- The day changes even when nothing else in the log does.
do
  G.start(true) G.clock = os.time({ year = 2026, month = 12, day = 25, hour = 23, min = 59 })
  G.ns.Log("crafted", { id = 5, qty = 1 })
  OneButtonGoldFrame:Show() OneButtonGoldLogFrame:Show()
  eq(OneButtonGoldLogFrame.list.rows[1].text, "Today", "before midnight")
  G.clock = G.clock + 120 G.fire("PLAYER_MONEY")
  eq(OneButtonGoldLogFrame.list.rows[1].text, "Yesterday", "an open log refreshed after midnight relabels the day")
end

-- Gold at work changes when goods leave the bags without a log entry.
do
  G.start(true) G.ns.Pay(5, 1200) G.add(5, 2)
  OneButtonGoldFrame:Show() OneButtonGoldLogFrame:Show()
  local function atWork() return OneButtonGoldLogFrame.gold.rate.text end
  eq(atWork(), "Gold at work 2400c", "all paid goods in the bags")
  local logged = G.ns.logged
  G.add(5, -1) eq(G.ns.logged, logged, "no new log entry")
  eq(atWork(), "Gold at work 1200c", "an open log updates when paid goods leave the bags")
  G.add(5, -1) eq(atWork(), "", "nothing is said when no gold is at work")
end

-- A plan using only materials we already own still earns gold and takes time.
do
  local core = G.start(true)
  G.bag[1], G.bag[2] = 1000, 1000
  S.planCraft()
  local plan = OneButtonGoldCharDB.plan
  eq(plan.spend, 0, "all materials are in the bags")
  eq(plan.profit > 0, true, "there is profit to estimate")
  OneButtonGoldFrame:Show() OneButtonGoldLogFrame:Show()
  has(OneButtonGoldFrame.gold.rate.text, "per hour")
  local shown = {}
  for _, r in ipairs(OneButtonGoldLogFrame.list.rows) do shown[r.text] = r.note end
  eq(shown.Spend, "0c", "the log shows no new spending")
  assert(shown.Time and shown["Expect per hour"], "the log shows both estimates")
  for _, line in ipairs(plan.lines) do G.ns.Planner.Retire(line, 0) end
  eq(G.ns.Time.PerHour(plan), nil, "no rate after the plan is done")
  eq(core.Lines()[1].left, 0, "nothing left to craft")
end

-- The profession can change while its expected skill, gold, and time stay the same.
do
  G.start(true) S.planCraft()
  local plan = OneButtonGoldCharDB.plan
  plan.points = { Leatherworking = 2 }
  OneButtonGoldFrame:Show() OneButtonGoldLogFrame:Show()
  local log = OneButtonGoldLogFrame
  local function skillLabel()
    for _, r in ipairs(log.list.rows) do if r.note == "about +2 skill" then return r.row.text end end
  end
  eq(skillLabel(), "Expect Leatherworking", "the first profession in the log")
  plan.points = { Tailoring = 2 }
  G.ns.UI.Refresh()
  eq(skillLabel(), "Expect Tailoring", "the open log uses the current profession")
end

---------------------------------------------------------------- how far the plan is, and what other addons add
do
  C = G.start(true) G.cast = 2000 G.learn() G.meetMerchant() OneButtonGoldFrame:Show()
  local function progress() return table.concat({ C.Progress() }, " of ") end
  eq(progress(), "0 of 1", "the plan follows by itself") eq(OneButtonGoldFrame.title, "One Button Gold", "the title is only the name, however far the plan is")
  C.MakePlan() G.draw() eq(progress(), "0 of 1", "nothing done yet")
  -- The plan in the log: its time gets less with each step, but what it earns an hour stays.
  local function stat(name)
    OneButtonGoldLogFrame:Hide() OneButtonGoldFrame.log.scripts.OnClick()
    for _, r in ipairs(OneButtonGoldLogFrame.list.rows) do if r.text == name then return r.note end end
  end
  local plan, ns = OneButtonGoldCharDB.plan, G.ns eq(plan.time > 0, true, "timed while the log was closed")
  local rate = ns.Signed(plan.profit * 3600 / plan.time, ns.Rounded) eq(stat("Time"), plan.time .. "s") eq(stat("Expect per hour"), rate)
  eq(ns.Rounded(40087), "40100c", "no coppers in a sum of gold") eq(ns.Rounded(1234567), "1230000c", "nor silver in a hundred")
  local function head() for _, r in ipairs(G.rows) do if r.phase == "craft" then return r.note end end end
  eq(line().left, 100, "100 crafts of 2 seconds") eq(head(), "1 item, 200s", "the time they take")
  line().left = 31 eq(stat("Time"), G.ns.Time.Left() .. "s") eq(stat("Expect per hour"), rate, "the same") eq(G.ns.Time.Left() < plan.time, true, "less left") G.fire("PLAYER_MONEY") eq(head(), "1 item, 90s", "less with each craft") line().left = 29 G.fire("PLAYER_MONEY") eq(head(), "1 item", "under a minute says nothing")
  line().left, line().toPost = 0, 5 G.fire("PLAYER_MONEY") eq(progress(), "0 of 1", "not before it is posted")
  line().toPost = 0 G.fire("PLAYER_MONEY") eq(progress(), "0 of 1", "posted: the next plan") eq(OneButtonGoldCharDB.plan ~= plan, true, "by itself")
  C.MakePlan() G.ns.Planner.Cut(line(), 0) G.fire("PLAYER_MONEY") eq(progress(), "0 of 0", "what a check took off does not count") G.cast = 0
  -- Goods that came back are only posted: done as well.
  C = S.bought() OneButtonGoldCharDB.plan.lines = { G.ns.GoodsLine(5, 100, 50) }
  eq(progress(), "0 of 1", "to post again") G.ns.Posted(5, 100) eq(progress(), "1 of 1", "posted") eq(C.Continue(), true, "the next plan follows by itself")
end

do -- where the clock goes back that night, this day has 25 hours
  G.start(true) G.clock = os.time({ year = 2026, month = 10, day = 24, hour = 12 }) G.ns.Log("crafted", { id = 5, qty = 1 })
  G.clock = os.time({ year = 2026, month = 10, day = 25, hour = 23, min = 30 })
  OneButtonGoldFrame:Show() OneButtonGoldLogFrame:Show() eq(OneButtonGoldLogFrame.list.rows[1].text, "Yesterday", "after a day of 25 hours")
end

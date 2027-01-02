-- Exercises the action button with real plan steps.
local G, S = ...
local eq, has = G.eq, G.has
local plan = S.plan
local C

---------------------------------------------------------------- the real window on the real steps
do -- A purchase must match the quantity the mouse click or key was shown.
  for _, click in ipairs({ function() G.click(OneButtonGoldFrame.go) end, function() OneButtonGold_Next() end }) do
    C = G.start(true)
    local qty = 200
    C.NextStep = function() return G.ns.Auction.OrderStep(1, qty, qty * 100, 30000) end
    OneButtonGoldFrame:Show()
    local button = OneButtonGoldFrame.go
    eq(button.text, "Buy 200 Item1, 20000c", "the original offer was drawn")
    qty = 150 -- the new offer is available before the next redraw
    click()
    eq(G.started, 0, "the first click does not ask for a different purchase")
    eq(button.text, "Buy 150 Item1, 15000c", "redraws with the fresh offer")
    click()
    eq(G.quote and G.quote[2], 150, "the next click asks for the displayed quantity")
    eq(G.confirmed, 0, "it still takes a separate click to buy")
  end
end

do -- Many events in one frame draw everything once, the button first. A click works out the step once before it acts, and once after.
  G.new() G.realFrames = true
  C = G.login(true)
  local looks, order, runs, real = 0, {}, 0, G.ns.UI.ShowRows
  C.NextStep = function()
    looks, order[#order + 1] = looks + 1, "button"
    return G.ns.Step("sell", "Sell " .. runs, function() runs = runs + 1 end)
  end
  G.ns.UI.ShowRows = function(...) order[#order + 1] = "lists" return real(...) end
  OneButtonGoldFrame:Show() G.frameEnds()
  looks, order = 0, {}
  for _ = 1, 5 do G.fire("PLAYER_MONEY") G.fire("BAG_UPDATE_DELAYED") end
  eq(#order, 0, "nothing is drawn between the events")
  G.frameEnds() eq(table.concat(order, " "), "button lists", "one redraw, the button first")
  G.frameEnds() eq(#order, 2, "and no other")
  looks, order = 0, {}
  OneButtonGoldFrame.go.scripts.OnClick()
  eq(OneButtonGoldFrame.go.text, "Sell 1", "a click shows the next step at once") eq(looks, 2, "looked before the click, and once after it")
  G.frameEnds() eq(looks, 2, "the lists follow without another look") eq(order[3], "lists", "on the next frame")
  OneButtonGoldFrame.go.scripts.OnClick() G.fire("PLAYER_MONEY") G.frameEnds()
  eq(looks, 5, "what happens after the click is looked at again") eq(runs, 2, "each click ran once")
end

do -- A secure spell is offered again when combat ends, not during the fight.
  G.start(true) G.professions = { "Mining" } OneButtonGoldFrame:Show() G.frameEnds()
  local cast, button = OneButtonGoldCastButton, OneButtonGoldFrame.go
  eq(cast.shown, true, "the spell is offered before combat")
  G.fire("PLAYER_REGEN_DISABLED") G.combat = true G.frameEnds()
  eq(cast.shown, false, "the cast button lets go before combat")
  eq(button.enabled, false, "there is no spell to click")
  button.scripts.OnEnter()
  G.has(GameTooltip.lines[2], "Waits until the fight is over")
  eq(#GameTooltip.lines, 2, "a spell blocked by combat has no key hint")
  G.combat = false G.fire("PLAYER_REGEN_ENABLED")
  eq(cast.shown, true, "the spell returns on the combat event")
  eq(G.keys.F, "OneButtonGoldCastButton", "the key can cast again")
  OneButtonGoldFrame:Hide()
  local old = button.text
  for _, name in ipairs({ "SetText", "ClearAllPoints", "SetAllPoints", "SetShown", "SetAttribute" }) do
    cast[name] = function() error("combat touched the hidden secure button: " .. name) end
  end
  G.fire("PLAYER_REGEN_DISABLED") G.combat = true G.frameEnds()
  eq(button.text, old, "a closed window is not redrawn")
  eq(G.keys.F, nil, "a closed window does not take the key")
end

do -- A hovered spell can change its explanation without changing which spell it casts.
  C = G.start(true)
  local about = "Needs a forge nearby"
  C.NextStep = function() local step = G.ns.Step("craft", "Open Mining", nil, about) step.spell = "Smelting" return step end
  OneButtonGoldFrame:Show()
  local cast = OneButtonGoldCastButton
  cast.scripts.OnEnter()
  eq(GameTooltip.lines[2], about, "the secure button has its own tooltip")
  about = "Opens Mining"
  G.ns.UI.ShowStep()
  eq(GameTooltip.lines[2], about, "the secure tooltip follows the step under the mouse")
  eq(GameTooltip:IsOwned(cast), true, "the secure button still owns it")
  has(table.concat(GameTooltip.lines, "\n"), "Your key: <F>")
end

do -- A disabled button explains itself without implying that a key can activate it.
  C = G.start(true)
  C.NextStep = function() return G.ns.Step("room", "Free 1 bag slot", nil, "No room for 2 Item1") end
  OneButtonGoldFrame:Show()
  local button = OneButtonGoldFrame.go
  eq(button.enabled, false, "no action to click")
  button.scripts.OnEnter()
  eq(GameTooltip.lines[2], "No room for 2 Item1", "the reason stays visible")
  eq(#GameTooltip.lines, 2, "only the title and reason, with no key hint")
end

do -- The key still works when the game handles interaction instead of a click.
  C = G.start(true)
  local step = G.ns.Step("collect", "Go to the mailbox")
  step.near = { name = "Mailbox", map = 11, x = 0.5, y = 0.5, continent = 1, at = { x = 0, y = 0 }, folk = { GameObject2 = true } }
  C.NextStep = function() return step end
  G.reach = "GameObject-0-1-1-1-2-00AB" OneButtonGoldFrame:Show()
  local button = OneButtonGoldFrame.go
  eq(button.enabled, false, "the mouse button has no action")
  eq(G.keys.F, "INTERACTTARGET", "the key is lent to the game")
  button.scripts.OnEnter()
  eq(GameTooltip.lines[2], "Your key: <F>", "the borrowed key stays in the tooltip")
  G.reach = nil G.fire("PLAYER_SOFT_INTERACT_CHANGED")
  eq(#GameTooltip.lines, 1, "walking away removes the key hint")
end

do -- A click on a step that leads to an NPC also targets and pings him, without ending a talk or casting.
  C = G.start(true)
  local runs, goodbyes, step = 0, 0, nil
  C_PlayerInteractionManager = { ClearInteraction = function() goodbyes = goodbyes + 1 end }
  local function lead(unit)
    step = G.ns.Step("vendor", "Buy from Ann", function() runs = runs + 1 end)
    step.near = { name = "Ann", map = 11, x = 0.5, y = 0.5, continent = 1, at = { x = 0, y = 0 }, folk = { Creature7 = true }, unit = unit }
    G.ns.UI.ShowStep()
  end
  C.NextStep = function() return step or G.ns.Step("plan", "Nothing") end
  OneButtonGoldFrame:Show()
  local cast = OneButtonGoldCastButton
  lead("Creature7") eq(cast.shown, false, "not with pings off in the game's options")
  G.pings = true
  lead("GameObject7") eq(cast.shown, false, "an object cannot be a target")
  lead(nil) eq(cast.shown, false, "nor can a place known only by its service")
  lead("Creature7") eq(cast.shown, true, "the NPC can") eq(cast.text, "Buy from Ann", "the button reads the same")
  eq(cast.attributes.type, "macro", "by a macro of the game")
  eq(cast.attributes.macrotext, "/cleartarget\n/targetexact Ann\n/ping [@target,exists,nodead]", "never pings the former target")
  eq(G.keys.F, "OneButtonGoldCastButton", "the key pings too")
  cast.scripts.PreClick(cast, "LeftButton", true) cast.scripts.PostClick(cast, "LeftButton", true) eq(runs, 0, "not on the press")
  local exists, target = UnitExists, true
  UnitExists = function(unit) eq(unit, "target", "asks for the target") return target end
  local ping = "/cleartarget\n/targetexact Ann\n/ping [@target,exists,nodead]"
  cast.scripts.PreClick(cast, "LeftButton", false) eq(cast.attributes.macrotext, ping .. "\n/targetlasttarget [noexists]", "keeps him as the target, or the player's own when he is too far away")
  target = false
  cast.scripts.PreClick(cast, "LeftButton", false) eq(cast.attributes.macrotext, ping, "never an older target when the player has none")
  UnitExists = exists
  cast.scripts.PostClick(cast, "LeftButton", false)
  eq(runs, 1, "the step still runs, once") eq(goodbyes, 0, "an open window stays open")
  G.reach = "Creature-0-1-1-1-7-00AB" G.fire("PLAYER_SOFT_INTERACT_CHANGED")
  eq(cast.shown, false, "in reach there is nothing left to find") eq(G.keys.F, "INTERACTTARGET", "the key talks to him")
  G.reach = nil G.fire("PLAYER_SOFT_INTERACT_CHANGED") eq(cast.shown, true, "again when walking away")
  G.fire("PLAYER_REGEN_DISABLED") eq(cast.shown, false, "lets go before a fight") eq(G.keys.F, nil, "the key too")
end

-- One click opens the profession and starts the whole batch. The spell opens it before PostClick runs.
do
  G.start(true) S.planCraft("Mining")
  G.bag, G.professions = { [1] = 20, [2] = 10 }, { "Mining" } OneButtonGoldFrame:Show() G.fire("PLAYER_MONEY")
  local cast, asked, craft = OneButtonGoldCastButton, {}, C_TradeSkillUI.CraftRecipe
  C_TradeSkillUI.CraftRecipe = function(_, n) asked[#asked + 1] = n end
  has(cast.text, "Craft 10 ") eq(cast.attributes.spell, "Smelting", "opens it first")
  G.bag[1] = 18 G.fire("BAG_UPDATE_DELAYED")
  eq(cast.text, "Craft 9 Item3", "the visible button shows the new count without changing profession")
  G.bag[1] = 20 G.fire("BAG_UPDATE_DELAYED")
  eq(cast.text, "Craft 10 Item3", "the original count comes back with the materials")
  local goodbyes = 0 C_PlayerInteractionManager = { ClearInteraction = function() goodbyes = goodbyes + 1 end }
  cast.scripts.PreClick(cast, "LeftButton", true) eq(goodbyes, 0, "not on the press") cast.scripts.PreClick(cast, "LeftButton", false) eq(goodbyes, 1, "ends the talk with a vendor first")
  G.ns.at.ah = true cast.scripts.PreClick(cast, "LeftButton", false) eq(goodbyes, 1, "but keeps the Auction House open") G.ns.at.ah = nil
  cast.scripts.PostClick(cast, "LeftButton", false) eq(#asked, 0, "not when the profession did not open")
  G.profession = "Mining"
  cast.scripts.PostClick(cast, "LeftButton", true) eq(#asked, 0, "not on the press")
  cast.scripts.PostClick(cast, "LeftButton", false) eq(#asked, 1, "one craft order") eq(asked[1], 10, "for the whole batch") eq(cast.shown, false, "no spell left to cast")
  C_TradeSkillUI.CraftRecipe, G.profession = craft, nil
end

-- A cast can finish before the bags report the materials it used. Nothing may order those materials twice.
for _, order in ipairs({ "CBI", "BCI", "CIB", "BIC" }) do
  for _, last in ipairs({ false, true }) do
    G.start(true) S.planCraft()
    G.bag[1], G.bag[2] = last and 2 or 4, last and 1 or 2
    S.open("Leatherworking") OneButtonGoldFrame:Show()
    local button, orders = OneButtonGoldFrame.go, {}
    C_TradeSkillUI.CraftRecipe = function(_, n) orders[#orders + 1] = n end
    button.scripts.OnClick()
    eq(button.enabled, false, "the first order waits")
    local what = order .. (last and " last craft" or " interrupted batch")
    eq(orders[1], last and 1 or 2, "one click orders the initial batch")
    for event in order:gmatch(".") do
      if event == "B" then G.bag[1], G.bag[2] = G.bag[1] - 2, G.bag[2] - 1 G.add(3, 1)
      elseif event == "C" then G.fire("UNIT_SPELLCAST_SUCCEEDED", "player", "g", 77)
      else G.fire("UNIT_SPELLCAST_INTERRUPTED", "player", "g", 77) end
      button.scripts.OnClick()
      eq(#orders, 1, "a dispatched mouse click cannot order another craft early: " .. what)
      OneButtonGold_Next()
      eq(#orders, 1, "the key cannot order another craft early: " .. what)
      G.fire("PLAYER_SOFT_INTERACT_CHANGED")
      eq(button.enabled, false, "soft interact cannot offer a craft from half-updated bags: " .. what)
      G.second()
      eq(button.enabled, false, "the ticker cannot offer a craft from half-updated bags: " .. what)
      if order == "CBI" and event == "C" and not last then has(button.text, "(2 of 2)") end -- a running batch still shows its progress
    end
    G.tick()
    eq(button.enabled, not last, "the next step uses settled counts: " .. what)
    if not last then
      if order:sub(1, 1) == "B" then OneButtonGold_Next() else button.scripts.OnClick() end
      eq(orders[2], 1, "one click orders only what fits")
    end
    eq(#orders, last and 1 or 2, "no extra order: " .. what)
  end
end

-- Once the cast and its goods are both counted, the next craft is offered without the fixed wait.
for _, first in ipairs({ "cast", "bags" }) do
  G.start(true) S.planCraft()
  G.bag[1], G.bag[2] = 4, 2
  S.open("Leatherworking") OneButtonGoldFrame:Show()
  local button, craft = OneButtonGoldFrame.go, C_TradeSkillUI.CraftRecipe
  local function cast() G.fire("UNIT_SPELLCAST_SUCCEEDED", "player", "g", 77) end
  local function bags() G.bag[1], G.bag[2] = G.bag[1] - 2, G.bag[2] - 1 G.add(3, 1) end
  G.fire("UNIT_SPELLCAST_START", "player", "g", 77) -- by hand: one craft
  if first == "cast" then cast() else bags() end
  eq(button.enabled, false, "waits for the other half, first: " .. first)
  G.fire("BAG_UPDATE_DELAYED") eq(button.enabled, false, "another bag update does not end the wait, first: " .. first)
  if first == "cast" then bags() else cast() end
  eq(button.enabled, true, "at once, first: " .. first) has(button.text, "Craft 1 Item3")
  G.tick() eq(button.enabled, true, "the old timer changes nothing")
  -- The bags never tell: the fixed wait still ends.
  G.fire("UNIT_SPELLCAST_START", "player", "g", 77) cast()
  eq(button.enabled, false, "waits") G.tick() eq(button.enabled, true, "but not for ever")
  C_TradeSkillUI.CraftRecipe = craft
end

do -- A manual success can arrive while a secure craft offer is still on the button.
  G.start(true) S.planCraft("Mining")
  G.bag[1], G.bag[2], G.professions = 4, 2, { "Mining" }
  OneButtonGoldFrame:Show()
  local cast = OneButtonGoldCastButton
  eq(cast.shown, true, "the profession spell is offered")
  G.fire("UNIT_SPELLCAST_SUCCEEDED", "player", "g", 77)
  eq(cast.shown, false, "the old spell is removed even before another redraw")
  eq(G.keys.F, nil, "the key is given back at once")
  G.fire("PLAYER_REGEN_DISABLED") G.combat = true
  G.fire("PLAYER_SOFT_INTERACT_CHANGED")
  eq(cast.shown, false, "a settling craft is not restored in combat")
  G.combat = false G.fire("PLAYER_REGEN_ENABLED")
  eq(cast.shown, false, "combat ending does not end settlement")
  G.bag[1], G.bag[2] = 2, 1 G.add(3, 1) G.tick()
  eq(cast.shown, true, "the next spell is restored by the timer")
  has(cast.text, "Craft 1 Item3")
end

do -- Mail has its own progress, even while a bag update keeps the lists steady.
  G.start(true) OneButtonGoldFrame:Show()
  G.inbox = { { kind = "seller", id = 5, n = 1, cash = 100, bid = 100 }, { kind = "seller", id = 5, n = 2, cash = 200, bid = 200 } }
  G.openMail()
  local button = OneButtonGoldFrame.go
  eq(button.text, "Collecting mail: Item5 (1 of 2)", "collection begins")
  G.fire("BAG_UPDATE_DELAYED")
  table.remove(G.inbox, G.looted) G.looted = nil
  G.tick()
  eq(button.text, "Collecting mail: Item5 (2 of 2)", "the button advances after settlement")
  G.deliver()
  eq(button.text:find("Collecting", 1, true), nil, "then collection finishes")
end

do -- A recipe in the bags is used by the same button, and a spell can follow it.
  G.start(true) OneButtonGoldFrame:Show()
  local cast = OneButtonGoldCastButton
  G.ns.UI.OfferSpell({ text = "Learn", item = 50 }) eq(cast.attributes.type, "item", "uses it") eq(cast.attributes.item, "item:50", "by its ID") eq(G.keys.F, "OneButtonGoldCastButton", "with the key too")
  G.ns.UI.OfferSpell({ text = "Open", spell = "Smelting" }) eq(cast.attributes.type, "spell", "then casts") eq(cast.attributes.spell, "Smelting", "the spell")
end

C = G.start(true)
G.goods = { { id = 5, price = 50, stock = -1 } } G.scan = { ["5"] = 1000 } G.market[5] = { { 1000, 50 } }
G.fire("MERCHANT_SHOW") eq(OneButtonGoldFrame:IsShown(), false, "stays closed without a plan")
C.MakePlan()
G.fire("MERCHANT_CLOSED") G.fire("MERCHANT_SHOW") eq(OneButtonGoldFrame:IsShown(), true, "opens where there is something to do")
eq(G.bag[5], 100, "and has bought it")
G.fire("MERCHANT_CLOSED") eq(OneButtonGoldFrame.go.enabled, false, "nothing to click on the way")
G.fire("AUCTION_HOUSE_SHOW") G.results(5) eq(OneButtonGoldFrame.go.text, "Post 100 Item5 at 1000c", "ready to post")
OneButtonGoldFrame.go.scripts.OnClick() eq(#G.posted, 1, "posted from the window") eq(OneButtonGoldFrame.go.text, "Nothing to do now", "done")

for _, event in ipairs({ "COMMODITY_PRICE_UPDATED", "COMMODITY_PRICE_UNAVAILABLE" }) do -- a late answer frees the button by itself
  G.start(true) S.planCraft() G.bag[2] = 100
  OneButtonGoldFrame:Show() G.fire("AUCTION_HOUSE_SHOW") G.results(3) G.results(1) OneButtonGoldFrame.go.scripts.OnClick()
  G.clock = G.clock + 10 G.second() G.results(1) eq(OneButtonGoldFrame.go.text, "No answer yet. Reopen the Auction House to buy", "a late answer is still possible")
  G.fire(event, 100, 20000) has(OneButtonGoldFrame.go.text, "Buy 200 Item1") eq(G.confirmed, 0, "nothing bought by a late answer")
end

G.start(true) G.learn() -- a throttled lookup is tried again by itself
plan() G.fire("MERCHANT_CLOSED") G.gold = 0 G.fire("MERCHANT_SHOW") OneButtonGoldFrame:Show()
G.fire("PLAYER_MONEY") eq(OneButtonGoldFrame.go.enabled, false, "no gold")
G.gold = 1000000 G.fire("PLAYER_MONEY") eq(OneButtonGoldFrame.go.text, "Buy 100 Item2, 5000c", "gold again") G.fire("MERCHANT_CLOSED") G.bag[2] = 100
G.throttled = true G.fire("AUCTION_HOUSE_SHOW") eq(#G.searches, 0, "throttled") G.throttled = false G.second() eq(table.concat(G.searches, " "), "3 1", "tried again, with the material it needs next")
G.results(3) G.results(1) G.throttled = true G.fire("PLAYER_MONEY") eq(OneButtonGoldFrame.go.enabled, false, "no click while the game is busy")
G.throttled = false G.fire("AUCTION_HOUSE_THROTTLED_SYSTEM_READY") eq(OneButtonGoldFrame.go.enabled, true, "at once when it is ready")
G.throttled = true G.fire("AUCTION_HOUSE_THROTTLED_MESSAGE_SENT") G.frameEnds() eq(OneButtonGoldFrame.go.enabled, false, "a request in the background greys it out before a click is lost")
G.throttled = false G.fire("AUCTION_HOUSE_THROTTLED_SYSTEM_READY") eq(OneButtonGoldFrame.go.enabled, true, "and it comes back")
OneButtonGoldFrame.go.scripts.OnClick() eq(OneButtonGoldFrame.go.text, "Getting final price for 200 Item1...", "shows the next step at once")

-- Between the click and the plan, the window says what it waits for.
do
  G.start(true) G.learn() G.meetMerchant() G.bind = nil C = G.login(true) OneButtonGoldFrame:Show() S.drop()
  C.MakePlan() G.draw() for _, r in ipairs(G.rows) do eq((r.text or ""):find("Loading your items"), nil, "nothing said twice") end eq(OneButtonGoldFrame.go.text, "Loading your items...", "the button tells") eq(OneButtonGoldFrame.go.enabled, false, "waits")
  G.bind = 0 G.retry() eq(#C.Lines() > 0, true, "planned") eq(#G.rows > 0, true, "then the plan")
end

do -- Our own work goes faster than anybody reads: a text stays for a moment, then the newest follows. What the game does shows at once.
  C = G.start(true)
  local ns, what, count, ours, rate = G.ns, "Comparing 84 products", nil, true, nil
  C.NextStep = function() local s = ns.Waiting("plan", what, count, nil, ours) s.rate = rate return s end
  OneButtonGoldFrame:Show()
  local button = OneButtonGoldFrame.go
  local bar = setmetatable({}, { __index = function() return G.tip(button) end }) -- the button's tooltip tells the best plan so far
  eq(button.text, "Comparing 84 products...", "what happens")
  what, count, rate = "Better without Item1?", ns.Turn(1, 3), 500 ns.RefreshStep() eq(button.text, "Comparing 84 products...", "too soon to read")
  what, count, rate = "Better without Item2?", ns.Turn(2, 3), 700 ns.RefreshStep() G.ms = G.ms + 500 G.tick()
  eq(button.text, "Better without Item2? (2 of 3)", "the newest one") has(bar.text, "Best so far") has(bar.text, "700c") has(bar.text, "per hour")
  ns.UI.Refresh() has(bar.text, "700c", "a redraw keeps it")
  ours, rate, what, count = nil, nil, "Collecting mail: Item1", ns.Turn(1, 2) ns.RefreshStep() count = ns.Turn(2, 2) ns.RefreshStep()
  eq(button.text, "Collecting mail: Item1 (2 of 2)", "the game at once")
  ns.UI.Refresh() eq(bar.text:find("Best so far"), nil, "gone with the planning")
  eq(ns.Turn(1, 1), nil, "one of one tells nothing") eq(ns.Waiting("plan", "Better without Item1?").text, "Better without Item1?", "no dots after a question")
end

-- A scan loads thousands of items: only the button follows it, the list is not drawn again each time.
do
  C = G.start(true) S.planCraft() OneButtonGoldFrame:Show() G.scanner(true)
  G.throttled = true G.fire("AUCTION_HOUSE_SHOW") G.second() eq(OneButtonGoldFrame.go.text, "Counting your auctions...", "waiting for the auction count") G.throttled = false G.second() G.second() eq(C.Scanning(), true, "scans") local drawn = G.rows
  for i = 11, 90 do G.fire("ITEM_KEY_ITEM_INFO_RECEIVED", i) G.fire("AUCTION_HOUSE_THROTTLED_SYSTEM_READY") end G.second()
  eq(G.rows, drawn, "drawn once") eq(OneButtonGoldFrame.go.text, "Reading prices (0 goods)", "the button follows")
  G.finish() eq(G.rows ~= drawn, true, "drawn again when done") G.second() has(OneButtonGoldFrame.go.text, "Checking")
end

do -- A button that cannot be clicked says why. A short wait does not change its text.
  C = G.start(true)
  C.NextStep = function() return G.ns.Auction.WhenReady(G.ns.Step("post", "Post 5 Item5", function() end)) end
  G.throttled = true OneButtonGoldFrame:Show()
  local button = OneButtonGoldFrame.go
  local function tip() button.scripts.OnEnter() return table.concat(GameTooltip.lines, "\n") end
  eq(button.enabled, false, "busy") eq(button.text, "Post 5 Item5", "no flicker at first") has(tip(), "The Auction House is busy")
  G.ms = G.ms + 500 G.tick() eq(button.text, "Busy, then: Post 5 Item5", "then the label tells too")
  G.throttled = false G.ns.RefreshStep() eq(button.enabled, true, "ready") eq(button.text, "Post 5 Item5") eq(tip():find("busy", 1, true), nil, "no longer busy")
  G.throttled = true G.ns.RefreshStep() eq(button.text, "Post 5 Item5", "a new wait starts again")
  C.NextStep = function() return C.Go("bank", "Go to the bank") end G.ns.RefreshStep()
  eq(button.enabled, false, "nowhere to lead to") has(tip(), "not on your map")
end

-- A visit moves on with the game's events. The look each second is only for one that got lost.
do
  local function arrive()
    C = G.start(true) S.planCraft() OneButtonGoldFrame:Show() G.scanner(true)
    G.unanswered = true G.fire("AUCTION_HOUSE_SHOW") G.frameEnds()
    eq(G.asked, 1, "our auctions are asked for at once") eq(C.Scanning(), false, "but not a scan before they are counted")
  end
  arrive() G.fire("OWNED_AUCTIONS_UPDATED") G.frameEnds()
  eq(C.Scanning(), true, "the scan follows the count without waiting for a second") eq(G.scans, 1, "asked once")
  arrive() G.throttled = true G.fire("OWNED_AUCTIONS_UPDATED") G.frameEnds() eq(G.scans, 0, "the game is busy")
  G.throttled = false G.fire("AUCTION_HOUSE_THROTTLED_SYSTEM_READY") eq(G.scans, 1, "asked as soon as it is ready")
  arrive() G.clock = G.clock + 11 G.unanswered = nil G.second() G.second() eq(C.Scanning(), true, "a lost answer does not stop the visit")
  G.unanswered = nil
end

-- Setting up: the professions and the first scan in one list, and the key as an extra.
do
  local function fresh(profs) C = G.start(true) G.professions = profs OneButtonGoldCharDB.scanned = nil OneButtonGoldFrame:Show() G.fire("PLAYER_MONEY") end
  fresh({ "Mining" }) eq(G.rows[1].note, "0 of 2", "both to do") eq(G.rows[3].text, "Scan prices at the Auction House", "the scan is listed")
  G.learn("Mining") eq(G.rows[1].note, "1 of 2", "one done") eq(OneButtonGoldFrame.go.text, "Go to the Auction House to plan", "then the scan")
  G.fire("AUCTION_HOUSE_SHOW") eq(OneButtonGoldFrame.go.text, "Scan prices", "one click there") C.Run() eq(G.scans, 1, "scans")
  G.finish() eq(OneButtonGoldFrame.go.text, "Nothing to do now", "all done") eq(G.rows[1].text, OneButtonGoldCharDB.plan.why[1][1], "the plan follows, instead of the list")
  fresh({}) eq(#G.rows, 2 + #G.ns.MissingAddons(), "no profession: only the scan, then the addons")
  local gear = OneButtonGoldFrame.amount
  eq(gear.shown, true, "settings are available before the first scan")
  G.click(gear)
  eq(G.settings().options.profile:IsShown(), true, "the gear opens settings during setup")
  eq(G.settings().options.collect:GetText(), NONE, "a character without professions sees the native empty label")
  G.settings():Hide()
  C = G.start(true) S.planCraft() OneButtonGoldCharDB.scanned = nil
  OneButtonGoldFrame:Show() eq(C.Setup(), nil, "never hides a plan in progress")

  fresh({ "Mining" }) local addons = #G.ns.MissingAddons() eq(#G.rows, 3 + addons, "has a key: no row for it") G.key = nil G.fire("PLAYER_MONEY")
  local function row() return G.rows[4] end
  local function click() row().row.scripts.OnClick(row().row, "LeftButton") end
  eq(row().note, "Click to set", "offered") eq(G.rows[1].note, "0 of 2", "does not count")
  click() eq(G.settings().options.key.text, "Not bound", "the settings have it") G.settings():Hide()
  G.key = "G" G.fire("UPDATE_BINDINGS") eq(#G.rows, 3 + addons, "set: the row is gone") eq(G.keys.G, "OneButtonGoldCastButton", "and it works for the spell already offered")
end
-- The skip button beside the main one: leaves out what that one shows, the same way as the menu of a row.
do
  local function skip() local b = OneButtonGoldFrame.skip G.click(b) end
  local function planned()
    C = G.start(true) S.planCraft() OneButtonGoldFrame:Show()
    return OneButtonGoldFrame.go, OneButtonGoldFrame.skip
  end
  local go, button = planned()
  eq(button.icon, "RIGHT", "an icon without a label") eq(button.text, nil, "no text")
  has(go.text, "Buy 100 Item2 from") eq(button.enabled, true, "a purchase can be skipped")
  button.scripts.OnEnter() eq(GameTooltip.lines[1], "Skip this time", "named like the menu") has(GameTooltip.lines[2], "Item2")
  skip() eq(go.text:find("Item2", 1, true), nil, "goes on without it") eq(S.phase("craft"), nil, "nor what needs it")
  eq(C.Planning(), false, "no new plan offers it again at once")

  go = planned() -- the offer changed since it was drawn
  local before, real = go.text, C.NextStep
  C.NextStep = function() return G.ns.Step("vendor", "Buy something else", nil, nil, { goods = 1 }) end
  skip() eq(go.text, "Buy something else", "a stale click only redraws") C.NextStep = real
  G.ns.UI.ShowStep() eq(go.text, before, "and skips nothing")

  planned() real = C.NextStep -- the same words can be about another item
  C.NextStep = function() return C.CapStep("plan", 1) end G.ns.UI.ShowStep()
  local item, skipped = C.SkipItem, nil C.SkipItem = function(i) skipped = i.goods end
  C.NextStep = function() return C.CapStep("plan", 2) end skip() eq(skipped, nil, "not an item the button did not name")
  skip() eq(skipped, 2, "once it is shown") C.SkipItem, C.NextStep = item, real

  go = planned() -- a trip to the mailbox
  OneButtonGoldCharDB.mail[2], OneButtonGoldCharDB.coming = 100, true G.ns.Refresh() G.frameEnds() G.ns.UI.ShowStep()
  eq(go.text, "Collect your purchases at a mailbox", "first the mail")
  skip() eq(go.text:find("mailbox", 1, true), nil, "then the rest") eq(C.Passed("mail"), true, "passed over")
  G.fire("MAIL_SHOW") eq(C.Passed("mail"), nil, "until he is there anyway")

  go = planned() G.fire("AUCTION_HOUSE_SHOW") G.bag[2] = 100 G.fire("BAG_UPDATE_DELAYED") G.results(3) G.results(1) G.ns.UI.ShowStep()
  has(go.text, "Buy 200 Item1") skip() eq(go.text:find("Item1", 1, true), nil, "a material of the Auction House too") eq(G.started, 0, "and spends nothing")

  C = G.start(true) G.goods = { { id = 5, price = 50, stock = -1 } } G.scan = { ["5"] = 1000 } G.market[5] = { { 1000, 50 } }
  G.fire("MERCHANT_SHOW") C.MakePlan() G.fire("MERCHANT_CLOSED") G.meetMerchant()
  OneButtonGoldFrame:Show() S.arrive(5) G.ns.UI.ShowStep() go = OneButtonGoldFrame.go
  has(go.text, "Post 100 Item5") skip() eq(go.text:find("Post", 1, true), nil, "goods to post wait") eq(G.ns.ToPost(5), 100, "and are not forgotten")

  _, button = planned() C.NextStep = function() return G.ns.Step("ah", "Buying Item1...") end G.ns.UI.ShowStep()
  eq(button.enabled, false, "not while waiting") button.scripts.OnEnter() eq(GameTooltip.lines[2], "Nothing to skip now", "and says so")
end

do -- a recipe has a name of its own, but its item may still load: its colour follows by itself
  C = G.start(true) S.planCraft()
  local name, quality, request, loaded, asked = C_Item.GetItemNameByID, C_Item.GetItemQualityByID, C_Item.RequestLoadItemDataByID, false, 0
  C_Item.GetItemNameByID = function(id) if id ~= 50 or loaded then return name(id) end end
  C_Item.GetItemQualityByID = function(id) if id ~= 50 then return quality(id) elseif loaded then return 3 end end
  C_Item.RequestLoadItemDataByID = function(id) if id == 50 then asked = asked + 1 end end
  OneButtonGoldCharDB.learn = { { item = 50, recipe = 90, name = "Robe", from = "vendor", title = "Shop", stop = "vendorShop", cost = 10, gain = 900, worth = 5 } }
  G.ns.UI.open.learn = true OneButtonGoldFrame:Show() G.ns.UI.Refresh()
  local function robe() for _, r in ipairs(OneButtonGoldFrame.list.rows) do if r.id == 50 then return r.row.text end end end
  has(robe(), "Robe") eq(robe():find("<blue>"), nil, "no colour yet")
  G.ns.UI.Refresh() eq(asked, 1, "asks for the item, once")
  loaded = true G.fire("ITEM_DATA_LOAD_RESULT", 50, true) G.frameEnds(2) has(robe(), "<blue>Robe")
  C_Item.GetItemNameByID, C_Item.GetItemQualityByID, C_Item.RequestLoadItemDataByID = name, quality, request
end

-- Exercises the action button with real plan steps.
local G, S = ...
local eq, has = G.eq, G.has
local said, plan = S.said, S.plan
local C

---------------------------------------------------------------- the real window on the real steps
-- One click opens the profession and starts the whole batch. The spell opens it before PostClick runs.
do
  C = G.start(true) G.learn("Mining") G.fire("MERCHANT_SHOW") G.fire("MERCHANT_CLOSED") C.MakePlan()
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

do -- A recipe in the bags is used by the same button, and a spell can follow it.
  G.start(true) OneButtonGoldFrame:Show()
  local cast = OneButtonGoldCastButton
  G.ns.UI.OfferSpell({ text = "Learn", item = 50 }) eq(cast.attributes.type, "item", "uses it") eq(cast.attributes.item, "item:50", "by its ID") eq(G.keys.F, "OneButtonGoldCastButton", "with the key too")
  G.ns.UI.OfferSpell({ text = "Open", spell = "Smelting" }) eq(cast.attributes.type, "spell", "then casts") eq(cast.attributes.spell, "Smelting", "the spell")
end

C = G.start(true)
G.goods = { { id = 5, price = 50, stock = -1 } } G.scan = { ["5"] = 1000 } G.market[5] = { { 1000, 50 } }
G.fire("MERCHANT_SHOW") eq(OneButtonGoldFrame:IsShown(), false, "stays closed without a plan")
C.MakePlan() S.agreed()
G.fire("MERCHANT_CLOSED") G.fire("MERCHANT_SHOW") eq(OneButtonGoldFrame:IsShown(), true, "opens where there is something to do")
eq(G.bag[5], 100, "and has bought it")
G.fire("MERCHANT_CLOSED") eq(OneButtonGoldFrame.go.enabled, false, "nothing to click on the way")
G.fire("AUCTION_HOUSE_SHOW") G.results(5) eq(OneButtonGoldFrame.go.text, "Post 100 Item5 at 1000c", "ready to post")
OneButtonGoldFrame.go.scripts.OnClick() eq(#G.posted, 1, "posted from the window") eq(OneButtonGoldFrame.go.text, "Nothing to do now", "done")

for _, event in ipairs({ "COMMODITY_PRICE_UPDATED", "COMMODITY_PRICE_UNAVAILABLE" }) do -- a late answer frees the button by itself
  C = G.start(true) G.learn() G.fire("MERCHANT_SHOW") G.fire("MERCHANT_CLOSED") C.MakePlan() G.bag[2] = 100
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
OneButtonGoldFrame.go.scripts.OnClick() eq(OneButtonGoldFrame.go.text, "Getting final price for 200 Item1...", "shows the next step at once")

-- Between the click and the plan, the window says what it waits for.
do
  C = G.start(true) G.learn() G.fire("MERCHANT_SHOW") G.fire("MERCHANT_CLOSED") OneButtonGoldFrame:Show() S.drop() G.bind = nil
  C.MakePlan() eq(G.rows[1].text, "Loading your items...", "no empty window") eq(OneButtonGoldFrame.go.text, "Making your plan...", "the button too") eq(OneButtonGoldFrame.go.enabled, false, "waits")
  G.bind = 0 G.retry() eq(#C.Lines() > 0, true, "planned") eq(G.rows[1].text ~= "Loading your items...", true, "then the plan")
end

-- A scan loads thousands of items: only the button follows it, the list is not drawn again each time.
do
  C = G.start(true) G.learn() G.fire("MERCHANT_SHOW") G.fire("MERCHANT_CLOSED") C.MakePlan() OneButtonGoldFrame:Show() G.scanner(true)
  G.throttled = true G.fire("AUCTION_HOUSE_SHOW") G.second() eq(OneButtonGoldFrame.go.text, "Making your plan...", "waiting for the auction count") G.throttled = false G.second() G.second() eq(C.Scanning(), true, "scans") local drawn = G.rows
  for i = 11, 90 do G.fire("ITEM_KEY_ITEM_INFO_RECEIVED", i) G.fire("AUCTION_HOUSE_THROTTLED_SYSTEM_READY") end G.second()
  eq(G.rows, drawn, "drawn once") eq(OneButtonGoldFrame.go.text, "Reading prices for your next plan (0%)...", "the button follows")
  G.finish() eq(G.rows ~= drawn, true, "drawn again when done") G.second() has(OneButtonGoldFrame.go.text, "Checking")
end

-- Setting up: the professions and the first scan in one list, and the key as an extra.
do
  local function fresh(profs) C = G.start(true) G.professions = profs OneButtonGoldCharDB.scanned = nil OneButtonGoldFrame:Show() G.fire("PLAYER_MONEY") end
  fresh({ "Mining" }) eq(G.rows[1].note, "0 of 2", "both to do") eq(G.rows[3].text, "Scan prices at the Auction House", "the scan is listed")
  G.learn("Mining") eq(G.rows[1].note, "1 of 2", "one done") eq(OneButtonGoldFrame.go.text, "Go to the Auction House to plan", "then the scan")
  G.fire("AUCTION_HOUSE_SHOW") eq(OneButtonGoldFrame.go.text, "Scan prices", "one click there") C.Run() eq(G.scans, 1, "scans")
  G.finish() eq(OneButtonGoldFrame.go.text, "Nothing to do now", "all done") eq(G.rows[1].text, OneButtonGoldCharDB.plan.why[1][1], "the plan follows, instead of the list")
  fresh({}) eq(#G.rows, 2, "no profession: only the scan") eq(OneButtonGoldFrame.amount.shown, false, "no plan without prices")
  C = G.start(true) G.learn() G.fire("MERCHANT_SHOW") G.fire("MERCHANT_CLOSED") C.MakePlan() OneButtonGoldCharDB.scanned = nil
  OneButtonGoldFrame:Show() eq(C.Setup(), nil, "never hides a plan in progress")

  fresh({ "Mining" }) eq(#G.rows, 3, "has a key: no row for it") G.key = nil G.fire("PLAYER_MONEY")
  local function row() return G.rows[4] end
  local function click() row().row.scripts.OnClick(row().row, "LeftButton") end
  eq(row().note, "Click to set", "offered") eq(G.rows[1].note, "0 of 2", "does not count")
  G.combat = true click() eq(G.options, nil, "not in a fight") G.combat = false
  click() eq(G.options[1], 7, "the game's own page") eq(G.options[2], "AddOns", "at our keys")
  G.key = "G" G.fire("UPDATE_BINDINGS") eq(#G.rows, 3, "set: the row is gone") eq(G.keys.G, "OneButtonGoldCastButton", "and it works for the spell already offered")
end

do
  G.start(true) eq(said("Questie"), false, "not before the window opens") OneButtonGoldFrame:Show()
  eq(said("Questie: "), true, "what is missing") eq(said("TomTom: "), true, "and what it adds") eq(said("TradeSkillMaster"), true, "all three")
  G.said = {} G.login(true) OneButtonGoldFrame:Show() eq(#G.said, 0, "once, ever")
  G.start(true) TomTom = {} OneButtonGoldFrame:Show() eq(said("TomTom"), false, "not what is there") eq(said("Questie: "), true, "only the rest") TomTom = nil
end

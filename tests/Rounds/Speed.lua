-- Plays a whole round through the real window, frame by frame, and limits the work and the waits of our own code.
-- Counts frames, redraws and looks for the next step, never the time of this computer.
local G = ...
local eq = G.eq

local FRAMES = 3 -- after an answer the next step must be there: 50 ms at 60 frames a second, and no timer runs meanwhile
-- The most redraws for one click: what it did, and the count of our auctions that a post asks for.
-- The step is worked out before the click, after it, and once for each redraw.
local DRAWS = 2
local LOOKS = 2 + DRAWS
local ROUND_LOOKS, ROUND_DRAWS = 32, 18 -- for the whole round, as measured: raise them only for a step that needs it

-- how: "prompt", "late" (after we stopped waiting), "lost" (the first answer of each kind never comes) or "swapped"
-- (the game tells of a cast before the bags show it). Every click is a double click, except when prompt.
local function round(how)
  G.new() G.realFrames = true
  local C = G.login(true)
  local looks, draws, next, rows = 0, 0, C.NextStep, G.ns.UI.ShowRows
  C.NextStep = function(...) looks = looks + 1 return next(...) end
  G.ns.UI.ShowRows = function(...) draws = draws + 1 return rows(...) end
  local go = OneButtonGoldFrame.go
  local function frames(n) for _ = 1, n or FRAMES do G.frameEnds() end end
  local function click() go.scripts.OnClick(go, "LeftButton") end

  -- The game tells that a cast began, and of the cast and the bags in any order.
  local crafts = 0
  C_TradeSkillUI.CraftRecipe = function(id, n)
    crafts = crafts + 1
    for _ = 1, n do
      G.fire("UNIT_SPELLCAST_START", "player", "g", id)
      if how == "swapped" then G.fire("UNIT_SPELLCAST_SUCCEEDED", "player", "g", id) end
      G.bag[1], G.bag[2] = G.bag[1] - 2, G.bag[2] - 1
      G.add(3, G.yield)
      if how ~= "swapped" then G.fire("UNIT_SPELLCAST_SUCCEEDED", "player", "g", id) end
    end
  end
  local bought, buy = 0, BuyMerchantItem
  BuyMerchantItem = function(...) bought = bought + 1 return buy(...) end

  OneButtonGoldFrame:Show() G.learn() G.meetMerchant() C.Fresh() frames(20)
  G.market[3] = { { 990, 50 } }

  local lost = {}
  local function answer(kind, tell)
    if how == "lost" and not lost[kind] then
      lost[kind] = true
      G.clock = G.clock + G.ns.ANSWER + 1 G.second()
      return
    end
    if how == "late" then G.clock = G.clock + G.ns.ANSWER + 1 G.second() end
    tell()
  end
  local function leave()
    for where, event in pairs({ ah = "AUCTION_HOUSE_CLOSED", merchant = "MERCHANT_CLOSED" }) do if G.ns.at[where] then G.fire(event) end end
    if G.ns.at.mail then G.closeMail() end
    if G.profession then G.closeProfession() end
  end
  local PLACES = {
    { "from Trader Bob", function() leave() G.fire("MERCHANT_SHOW") end },
    { "Auction House", function() leave() G.fire("AUCTION_HOUSE_SHOW") end },
    { "at a mailbox", function() leave() G.openMail() end },
    { "^Checking prices", function() answer("price", function() local id = G.ns.Auction.LookupItem() if id then G.results(id) end end) end },
    { "^Getting final price", function() answer("quote", function() G.fire("COMMODITY_PRICE_UPDATED", 100, 20000) end) end },
    { "^Buying ", function() answer("purchase", function() G.fire("COMMODITY_PURCHASE_SUCCEEDED") end) end },
    { "^Collecting mail", function() answer("mail", G.deliver) end },
  }
  local seen, allLooks, allDraws = {}, 0, 0
  for _ = 1, 60 do
    local text = go.text
    if #G.posted > 0 then break end
    seen[#seen + 1] = text
    looks, draws = 0, 0
    if OneButtonGoldCastButton.shown then -- the click casts the spell, which opens the profession
      G.profession = "Leatherworking" G.fire("TRADE_SKILL_LIST_UPDATE")
    elseif go.enabled then
      click()
      if how ~= "prompt" then click() end
      frames()
      if how == "prompt" and (looks > LOOKS or draws > DRAWS) then
        error(("a click on %q looked %d times and drew %d times"):format(text, looks, draws), 0)
      end
      if go.text == text then error(("%s: a click on %q did nothing"):format(how, text), 0) end
    else
      local known
      for _, p in ipairs(PLACES) do if text:find(p[1]) then known = true p[2]() break end end
      if not known then error(("%s: waits at %q after %s"):format(how, text, table.concat(seen, " > ")), 0) end
      frames()
      if (how == "prompt" or how == "swapped") and go.text == text then error(("%s: still %q after the answer"):format(how, text), 0) end
    end
    frames()
    allLooks, allDraws = allLooks + looks, allDraws + draws
    if how ~= "lost" and G.ns.Settling() then error(("%s: our own wait goes on after %q"):format(how, text), 0) end
  end
  if how == "prompt" and (allLooks > ROUND_LOOKS or allDraws > ROUND_DRAWS) then
    error(("a round looked %d times and drew %d times"):format(allLooks, allDraws), 0)
  end
  local steps = how .. ": " .. table.concat(seen, " > ")
  eq(#G.posted, 1, "posted once, " .. steps) eq(G.posted[1][2], 100, "all of it, " .. steps)
  eq(crafts, 1, "crafted once, " .. steps) eq(G.confirmed, 1, "paid once, " .. steps)
  eq(bought, 5, "five stacks from the vendor, none twice, " .. steps)
end

for _, how in ipairs({ "prompt", "late", "lost", "swapped" }) do
  round(how)
end

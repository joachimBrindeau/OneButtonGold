-- Simulates Auction House searches, purchases, posts.
local G, none = ...

-- The Auction House answers the lookup of this item.
function G.results(id)
  if G.items[id] then G.fire("ITEM_SEARCH_RESULTS_UPDATED", C_AuctionHouse.MakeItemKey(id, 0)) else G.fire("COMMODITY_SEARCH_RESULTS_UPDATED", id) end
end

return function()
  Enum.AuctionHouseNotification = { AuctionRemoved = 1, AuctionExpired = 5 }
  Enum.AuctionHouseError = { NotEnoughMoney = 0, ItemNotFound = 4, DatabaseError = 10 }
  G.postWarning = nil
  local accepted
  local function sellFrame(how)
    return how == "commodity" and AuctionHouseFrame.CommoditiesSellFrame or AuctionHouseFrame.ItemSellFrame
  end
  StaticPopup_FindVisible = function(which) return which == "AUCTION_HOUSE_POST_WARNING" and G.postWarning or G.question and G.question.which == which and G.question or nil end
  _G.StaticPopup_OnHide = none
  function G.warnPost()
    G.postWarning = { which = "AUCTION_HOUSE_POST_WARNING" } -- the native popup has timeout = 0
    G.fire("AUCTION_HOUSE_POST_WARNING")
  end
  function G.dismissPost()
    local popup = assert(G.postWarning, "only a visible warning can be dismissed")
    G.postWarning = nil
    _G.StaticPopup_OnHide(popup)
  end
  function G.acceptPost()
    assert(G.postWarning, "only a visible warning can be accepted")
    local commodity = sellFrame("commodity").pendingPost
    if commodity then C_AuctionHouse.ConfirmPostCommodity(unpack(commodity, 1, 4))
    else C_AuctionHouse.ConfirmPostItem(unpack(sellFrame("item").pendingPost, 1, 5)) end
    G.dismissPost()
  end
  function G.finishPost()
    assert(accepted, "the pending auction must be confirmed first")
    local loc, qty = accepted[1], accepted[3]
    accepted = nil
    G.add(loc.id, -qty)
  end
  hooksecurefunc = function(t, name, hook)
    if type(t) == "string" then t, name, hook = _G, t, name end -- a global function
    local original = t[name]
    t[name] = function(...) local result = original(...) hook(...) return result end
  end
  AuctionHouseFrame = G.frame()
  local results = G.frame() results.ItemList = G.frame() results.ItemList:Hide() results:RegisterEvent("AUCTION_HOUSE_BROWSE_FAILURE")
  AuctionHouseFrame.BrowseResultsFrame = results
  EventUtil = { ContinueOnAddOnLoaded = function(name, fn) assert(name == "Blizzard_AuctionHouseUI") fn() end } -- as when another addon loaded it
  AuctionHouseFrame.SetDisplayMode = function(_, mode) G.shown = assert(mode, "no such view") end
  local function cache(how) -- must be given exactly what was posted
    local frame = G.frame(AuctionHouseFrame)
    frame:Hide()
    frame.GetItem = function(self) return self.itemLocation end
    frame.CachePendingPost = function(self, l, duration, n, a, b)
      local p, unit = G.posted[#G.posted], a
      if how == "item" then assert(a == nil, "no bid") unit = b end
      assert(p.how == how and p[1] == l.id and p[2] == n and p[3] == unit and duration == 2, "not the post that was asked")
      self.pendingPost = { l, duration, n, a, b }
      G.cached[how] = G.cached[how] + 1
    end
    return frame
  end
  AuctionHouseFrame.CommoditiesSellFrame, AuctionHouseFrame.ItemSellFrame = cache("commodity"), cache("item")
  local function post(how, l, duration, n, unit)
    assert(duration == 2, "posted for 24 hours")
    assert(G.unknownPost ~= l.id, "cannot post before the game's commodity status is known")
    G.posted[#G.posted + 1] = { l.id, n, unit, how = how }
    if G.asks then return true end
    G.add(l.id, -n)
  end
  local function confirm(how, ...)
    local frame = sellFrame(how)
    assert(frame.pendingPost and frame.pendingPost[1] == (...), "only the cached post can be confirmed")
    accepted, frame.pendingPost = { ... }, nil
  end
  AuctionHouseUtil = { ConvertItemSellItemKey = function(key) key.itemLevel, key.itemSuffix = 0, 0 return key end, CompareItemKeys = function(a, b)
    return a.itemID == b.itemID and a.itemLevel == b.itemLevel and a.itemSuffix == b.itemSuffix and a.battlePetSpeciesID == b.battlePetSpeciesID
  end }
  C_AuctionHouse = {
    SearchForItemKeys = function(keys, sorts)
      assert(#keys > 0 and #keys <= 100, "the game takes 1 to 100 items") assert(sorts, "sorts are required") assert(not G.throttled, "not ready")
      G.wanted, G.scans, G.more = keys, G.scans + 1, false
    end,
    SendBrowseQuery = function(query) -- {}: the search of another addon
      if not query.searchString then return end
      assert(query.sorts and query.filters and query.itemClassFilters, "the whole query is required") assert(not G.throttled, "not ready")
      G.wanted, G.scans, G.more = {}, G.scans + 1, false
      for id in pairs(G.scan) do G.wanted[#G.wanted + 1] = C_AuctionHouse.MakeItemKey(tonumber(id)) end
    end,
    SearchForFavorites = none, ReplicateItems = none,
    RequestMoreBrowseResults = function() assert(G.more, "there is no more") G.pages = G.pages + 1 end,
    GetBrowseResults = function() return G.found end, HasFullBrowseResults = function() return not G.more end,
    IsThrottledMessageSystemReady = function() return not G.throttled end,
    MakeItemKey = function(id, level, suffix, species) return { itemID = id, itemLevel = level or G.items[id] and 15 or 0, -- the game may add one
      itemSuffix = suffix or 0, battlePetSpeciesID = species or 0 } end,
    GetItemKeyInfo = function(k) return not G.loading and { isEquipment = G.items[k.itemID] or k.itemID == G.thrown, isCommodity = not G.items[k.itemID] } or nil end,
    SendSearchQuery = function(k, sorts) assert(not G.items[k.itemID], "gear needs the other search") assert(sorts[1].sortOrder == 0, "sold in bulk: by unit price") G.searches[#G.searches + 1] = k.itemID end,
    SendSellSearchQuery = function(k, sorts) assert(G.items[k.itemID], "only for gear") assert(k.itemLevel == 0, "all item levels") assert(sorts[1].sortOrder == 4, "sold one by one: by buyout") G.searches[#G.searches + 1] = k.itemID end,
    HasSearchResults = function() return true end, HasFullCommoditySearchResults = function() return not G.empty end, HasFullItemSearchResults = function() return not G.empty end,
    GetCommoditySearchResultsQuantity = function() return G.empty and 0 or 1 end, GetItemSearchResultsQuantity = function() return G.empty and 0 or 1 end,
    GetNumCommoditySearchResults = function(id) return #G.market[id] end,
    GetCommoditySearchResultInfo = function(id, i) -- the third number is how many are our own
      local m = G.market[id][i]
      if not m then return end
      -- the fourth is how many sellers, us included. Without it nothing is known about them
      return { unitPrice = m[1], quantity = m[2], numOwnerItems = m[3], totalNumberOfOwners = m[4] or 0, containsOwnerItem = m[4] and (m[3] or 0) > 0 }
    end,
    GetNumItemSearchResults = function(k) return #G.market[k.itemID] end,
    GetItemSearchResultInfo = function(k, i)
      local m = G.market[k.itemID][i]
      if not m then return end
      return { auctionID = k.itemID * 100 + i, buyoutAmount = m[1] or nil, quantity = m[2], containsOwnerItem = m[3] }
    end,
    QueryOwnedAuctions = function() G.asked = G.asked + 1 if not G.unanswered then G.fire("OWNED_AUCTIONS_UPDATED") end end,
    CanCancelAuction = function() return true end, GetCancelCost = function() return 0 end,
    CancelAuction = function(auction) G.withdrawn = auction end,
    HasFullOwnedAuctionResults = function() return not G.partial end,
    GetOwnedAuctions = function()
      local out = {}
      for i, o in ipairs(G.owned) do
        out[i] = { itemKey = { itemID = o[1] }, quantity = o[2], status = o.sold and 1 or 0,
          auctionID = o.auction or i, buyoutAmount = o.total, bidAmount = o.bid, bidder = o.bidder, timeLeftSeconds = o.wait }
      end
      return out
    end,
    PlaceBid = function(auction, copper) G.bid = { auction, copper } end, GetAuctionInfoByID = function(auction) if auction ~= 404 then return { itemKey = { itemID = auction > 1000 and math.floor(auction / 100) or 8 } } end end,
    StartCommoditiesPurchase = function(id, n) G.quote = { id, n } G.started = G.started + 1 end,
    GetQuoteDurationRemaining = function() return G.held or 30 end,
    CancelCommoditiesPurchase = function() G.cancelled = G.cancelled + 1 end,
    ConfirmCommoditiesPurchase = function(id, n)
      assert(G.quote[1] == id and G.quote[2] == n, "only what was quoted can be confirmed")
      G.confirmed = G.confirmed + 1 G.inbox[#G.inbox + 1] = { kind = "buyer", id = id, n = n }
    end,
    GetAvailablePostCount = function(l) return math.min(G.unbound(l.id), G.available or math.huge) end,
    GetItemCommodityStatus = function(l) return G.unknownPost == l.id and 0 or G.items[l.id] and 1 or 2 end,
    PostCommodity = function(l, duration, n, unit) return post("commodity", l, duration, n, unit) end,
    ConfirmPostCommodity = function(...) confirm("commodity", ...) end,
    ConfirmPostItem = function(...) confirm("item", ...) end,
    CalculateCommodityDeposit = function(_, _, n) return n end, CalculateItemDeposit = function(_, _, n) return n end,
    PostItem = function(l, duration, n, bid, unit) assert(bid == nil or unit == nil, "bid-only manual post") return post("item", l, duration, n, unit) end }
end

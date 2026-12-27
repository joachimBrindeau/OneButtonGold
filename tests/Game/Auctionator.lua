-- Simulates Auctionator prices, scans, event delivery.
local G, none = ...

-- Auctionator's scan. It tells how far it is, then that it is done, then that the prices are stored.
function G.progress(part, kind) local e = (kind or "summary_") .. "progress" G.listeners[e]:ReceiveEvent(e, part) end
function G.finish(kind) local e = (kind or "summary_") .. "complete" G.listeners[e]:ReceiveEvent(e, {}) G.scanned() end
function G.scanner(old)
  local scan = { runs = 0, IsAutoscanReady = function() return old end }
  function scan:InitiateScan() self.runs = self.runs + 1 G.listeners.summary_start:ReceiveEvent("summary_start") G.progress(0.1) end
  Auctionator.State.IncrementalScanFrameRef = scan
  return scan
end

return function()
  AUCTIONATOR_SAVEDVARS = { TimeOfLastBrowseScan = 900 }
  local function events(kind) return { ScanStart = kind .. "start", ScanProgress = kind .. "progress", ScanComplete = kind .. "complete" } end
  local bus = { Register = function(_, listener, names) for _, n in ipairs(names) do G.listeners[n] = listener end end }
  G.listeners = {}
  Auctionator = { State = { CurrentRealm = "PvP" }, EventBus = bus, IncrementalScan = { Events = events("summary_") }, FullScan = { Events = events("full_") }, API = { v1 = { RegisterForDBUpdate = function(_, f) G.scanned = f end, GetAuctionPriceByItemID = function(_, id) return G.scan[tostring(id)] end,
    GetAuctionAgeByItemID = function() return G.age end, GetVendorPriceByItemID = none,
    MultiSearchAdvanced = function(who, terms) G.shopped = terms end } },
    Database = { GetPriceHistory = function(_, k)
      local h = {}
      for i = 1, G.days do h[i] = { minSeen = G.scan[k], available = 5000 } end
      return h
    end } }
end

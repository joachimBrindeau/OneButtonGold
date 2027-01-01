-- Exercises that one error never keeps the rest of the addon from hearing what happened.
local G = ...
local eq = G.eq

G.start()
local ns, real, errors = G.ns, securecallfunction, {}
-- As in the game: the error is shown, and the caller goes on.
securecallfunction = function(fn, ...)
  local ok, why = pcall(fn, ...)
  if not ok then errors[#errors + 1] = why end
end
local function broken() error("broken") end
local function shown(n, what) eq(#errors, n, what .. ": the error is still shown") errors = {} end

local heard
ns.On("TEST_EVENT", broken)
ns.On("TEST_EVENT", function(...) heard = { n = select("#", ...), ... } end)
G.fire("TEST_EVENT", 1, nil, 3)
eq(heard and heard.n, 3, "the next handler still runs, with all it was told") eq(heard[3], 3, "in order") shown(1, "event")

-- The counts are read before the first watch is told, so a change it misses would be lost for good.
local told = {}
for _, id in ipairs({ 1, 2 }) do ns.Watch(id, function(change) told[id] = change error("broken") end) end
G.bag[1], G.bag[2] = (G.bag[1] or 0) + 5, (G.bag[2] or 0) + 7
G.fire("BAG_UPDATE_DELAYED")
eq(told[1], 5, "one item") eq(told[2], 7, "and the other") shown(2, "bags")
ns.Watch(nil)

ns.at.ah = true
local count, arrive, came = ns.Auction.CountListed, ns.Core.Arrive, false
ns.Auction.CountListed, ns.Core.Arrive = broken, function() came = true end
G.second()
eq(came, true, "the visit goes on when our auctions cannot be counted") shown(1, "each second")
ns.Auction.CountListed, ns.Core.Arrive, ns.at.ah = count, arrive, nil

securecallfunction = real

do -- one rule for how long ago something was
  G.start() local A, now = G.ns.Recent, G.clock
  eq(A(nil), false, "nothing was asked") eq(A(nil, math.huge), false, "whatever the limit") eq(A(now), true, "just asked")
  eq(A(now - G.ns.ANSWER), false, "too long ago") eq(A(now - 4, 5), true, "within its own limit") eq(A(now - 5, 5), false, "and past it")
end

do -- what still loads is looked at less and less often
  local next = G.ns.NextLook
  eq(next(), G.ns.ANSWER, "the first look") eq(next(G.ns.ANSWER), 2 * G.ns.ANSWER, "then later") eq(next(G.ns.PATIENCE - 1), G.ns.PATIENCE, "up to a limit")
end

do -- what we ask of the game is drawn again once it is too late for an answer
  G.start() local after, wait, fn = C_Timer.After, nil, nil
  C_Timer.After = function(seconds, run) wait, fn = seconds, run end
  eq(G.ns.Asked(), G.clock, "when it was asked") eq(wait, G.ns.ANSWER, "looks again after the wait") eq(fn, G.ns.Refresh, "and draws all")
  local function late() end
  eq(G.ns.Asked(late, 5), G.clock, "with something else to do then") eq(wait, 5 + G.ns.ANSWER, "counted from when the game begins") eq(fn, late, "and does that instead")
  C_Timer.After = after
end

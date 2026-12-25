# Next Gold: module contract

Refactor goal: split `Core.lua` by responsibility with **no behaviour change**. Same button texts, same
chat messages, same saved variables (`NextGoldDB`, `NextGoldCharDB`), same safety limits.

Every file starts with `local _, ns = ...`. Modules talk only through the functions below. State that is not
listed here stays `local` to its file. Files load in this order (`NextGold.toc`):

`Planner, State, Sources, Merchant, Auction, Craft, Mail, Core, UI`

A module may read another module's table only inside functions, never while loading, except `ns.On` and
`ns.Planner`, which are available to every file after `State`.

## State.lua: shared state, helpers, event dispatch
- `ns.db`, `ns.char`: saved variables, set and defaulted on `PLAYER_LOGIN`.
- `ns.at`: open windows, keys `ah`, `mail`, `merchant`, `craft`.
- `ns.On(event, fn)`: adds a handler. Several per event run in load order. Only `PLAYER_LOGIN` runs before `ns.db` exists.
- `ns.Opened(where, host)`, `ns.Closed(where)`: set `ns.at`, then `ns.UI.Dock(host)` or `ns.Refresh()`.
- `ns.Refresh()`: `ns.UI.Refresh()` when the UI exists.
- `ns.Watch(id, fn)`: after the next `BAG_UPDATE_DELAYED` events calls `fn(change)` for each non-zero change in the
  bag count of `id` since the last call. One watch at a time. `ns.Watch(nil)` clears it. Bag updates always refresh.
- `ns.Say(text)`, `ns.Name(id)`, `ns.Money(copper)`, `ns.Bags(id)`, `ns.Incoming(id)` (bags plus awaited mail).
- `ns.Lines()`: lines of the current plan, or an empty table.

## Sources.lua: `ns.Sources`, what we know about the world
- `Price(id)`, `VendorPrice(id)`, `Sales(id)`, `Sellable(id)`, `ScanAge()`
- `OpenProfession()`: name of the player's own open profession, or nil.
- `EachMerchantItem(fn)`: `fn(slot, id, unitPrice, stock)`.
- `Opportunities()`: list for `Planner.Plan`, from known recipes and seen vendor goods.
- Learns recipes on `TRADE_SKILL_LIST_UPDATE` and vendor goods on `MERCHANT_SHOW` / `MERCHANT_UPDATE`.

## Step modules
Each exposes `Step()`, returning nil or `{ phase, text, run = fn | nil, wait = true | nil }`, and owns the events of its window.
- `Merchant.lua`: `ns.Merchant.Step()`
- `Auction.lua`: `ns.Auction.Step()` (a pending purchase first, then posting, then buying), `ns.Auction.Reset()` (forget the current lookup).
  Lookup and purchase state are private to it.
- `Craft.lua`: `ns.Craft.Step()`, `ns.Craft.Craftable(line)`
- `Mail.lua`: `ns.Mail.Step()`, `ns.Mail.Collect()`. The only place that records sales and expiries.

## Core.lua: `ns.Core`, the plan and the next step
Public API used by `UI.lua` and the tests, unchanged:
`Name, Money, ScanAge, Budget, SetBudget, Lines, PlanInfo, MakePlan, Skip, NextStep, Run, Phases`.
Keeps `directions()`. Order of steps: mail, merchant, auction, craft, directions, "Make a plan".

## Rules
- Real gold is at stake. Never weaken a price limit, the two-click purchase, or the "never below cost" floor.
- Found a bug? Report it with a failing example. Do not fix it silently inside the refactor.
- No new libraries, no fallbacks for other clients, no speculative options.
- Lua 5.1 syntax only (the game). Local `lua` is newer, so avoid `goto`, `//` and integer-only operators.
- Do not write to `/Applications/World of Warcraft`.

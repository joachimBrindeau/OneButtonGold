# One Button Gold: module contract

One file per responsibility. Saved variables: `OneButtonGoldDB` (account) and `OneButtonGoldCharDB` (character).

Every file starts with `local _, ns = ...`. Modules talk only through the functions below. State that is not
listed here stays `local` to its file. `OneButtonGold.toc` has the order in which files load.

| Folder | What is in it |
|---|---|
| `src/Base/` | What every other folder uses, and no decisions: saved variables, events, open windows, long work, text, the log |
| `src/Addons/` | What another addon knows, one file for each |
| `src/Data/` | Facts about the world: `Exchanges/`, `Market/`, `Recipes/`, `Stock/` and `Travel/` |
| `src/Planner/` | Calculates a plan from what it is given. Never asks the game |
| `src/Plan/` | The current plan: what to do, the way there, the next step |
| `src/Stops/` | What happens in the window of each stop, and the ledger of sales and returns |
| `src/UI/` | What the player sees: the main window, its rows in `Plan/`, the log in `Log/`, what both use in `Shared/` |
| `tests/` | The same folders as `src/`, with the tests of each |
| `tests/Game/` | The simulated game, and setups for the tests. No tests |
| `tests/Rounds/` | Tests of the whole game: full rounds, recorded prices, a clean start |

A new file goes in the first folder of `src/` whose description fits. `tests/Base/Structure.lua` checks that only `Addons/` reads
another addon, that `Addons/` and `Data/` use nothing of `Plan/`, `Stops/` or `UI/`, that `Planner/` never asks the game, that outside `UI/` only `Base/Visits.lua` uses the window, that in `Plan/` only `Core.lua`, `Scans.lua` and `Steps.lua` use a stop, and that every file is in the load order.

Some modules are spread over several files, which share one table. The first line of each file says what it is for.
To change something, open the file of that job:

| Module | File | Its job |
|---|---|---|
| `ns` | `Base/State.lua` | Saved variables and events |
| | `Base/Form.lua` | What older versions saved, brought to the form of today once at login. To save something in another form, add a step there |
| | `Base/Log.lua` | What happened, and the results per product |
| | `Base/Visits.lua` | Which windows are open, and when to draw again |
| | `Base/Link.lua` | Asks the program beside the game, and takes its answers. The one file that knows how |
| | `Base/Items.lua` | Which items the game still loads, and which it does not have |
| | `Base/Text.lua` | Names, money and chat |
| | `Base/Keys.lua` | How recipes, bags and goods are named in plans |
| | `Plan/Current.lua` | The current plan and its lines, for every other file |
| | `Data/Stock/Inventory.lua` | Bags, bank and awaited mail: how many we have, and how many more fit |
| | `Data/Stock/Costs.lua` | What we paid for goods, and the gold at work |
| | `Plan/Clean.lua` | What a profile that cleans may use or sell, and why the rest stays |
| | `Plan/Usable.lua` | Which of our goods the plan may use as materials |
| | `Plan/Needs.lua` | What the plan still needs, where to get it, and what it leaves over |
| | `Base/Slices.lua` | Long work, spread over many frames and timed |
| | `Addons/Questie.lua` | Everything read from QuestieDB and Questie |
| | `Addons/AllTheThings.lua` | Where a recipe comes from, which trainers teach a recipe or a rank, and which books teach a rank, read from AllTheThings |
| | `Addons/ForeverDB.lua` | Drop chances, read from ForeverDB |
| | `Addons/TradeSkillMaster.lua` | How well goods sell in the region |
| | `Addons/TomTom.lua` | The arrow of TomTom |
| | `Addons/Missing.lua` | Which optional addons are not there, and what each would add |
| | `Addons/RoutePlanner.lua` | The route planner the player has: Polestar or Shortest Path Forever |
| | `Data/Travel/Places.lua` | Where things are, and which is nearest |
| | `Data/Market/Market.lua` | Which Auction House we are keeping records for |
| `ns.Published` | `Data/Published.lua` | What Blizzard's Game Data API says, as built at the release. Not kept in git |
| `ns.Sources` | `Data/Market/Prices.lua` | Prices, and how old they are |
| | `Data/Market/Vendors.lua` | What vendors sell and ask, as last seen |
| | `Data/Market/Catalogue.lua` | Goods of vendors not visited yet, at Blizzard's base price, and which are worth a first visit |
| | `Data/Market/History.lua` | The prices our scans found, per market and day |
| | `Data/Market/Sales.lua` | Demand: our own sales and the region's |
| | `Data/Recipes/Professions.lua` | The professions of the character, read from the spell book, and what it lacks of a required skill, level, specialization or standing |
| | `Data/Recipes/Known.lua` | Known recipes, their places, tools and cooldowns |
| | `Data/Recipes/Targets.lua` | The item an enchant can go on without harm |
| | `Data/Market/Opportunities.lua` | What could be sold |
| | `Data/Recipes/Lessons.lua` | Recipes worth learning for gold or skill, and the ways that count for that |
| | `Data/Recipes/Ways.lua` | Every way to get a recipe, with its costs and what it still needs |
| | `Data/Exchanges/Balances.lua` | What we hold of a currency, an item, a standing or gold, its name, and costs as text |
| `ns.Exchanges` | `Data/Exchanges/Store.lua` | Every known exchange, by what it takes and gives |
| | `Data/Exchanges/Known.lua` | Exchange facts that neither the game nor a supported addon gives |
| | `Data/Exchanges/Rewards.lua` | Reads what quests reward in copper and currency |
| | `Data/Exchanges/Facts.lua` | Fills the store from the sources that own each fact |
| | `Data/Exchanges/Quotes.lua` | Which exchanges are open, and what they cost today |
| `ns.Time` | `Data/Travel/Time.lua` | How long things take |
| | `Plan/TimeLeft.lua` | How long the rest of the plan takes, and its expected gold per hour |
| `ns.Planner` | `Planner/Prices.lua` | Prices to sell at, and how much to have on sale |
| | `Planner/Profiles.lua` | The profiles: all tuning, as plain numbers |
| | `Planner/Lines.lua` | What happens to a line of the plan. The only file that changes one |
| | `Planner/Planner.lua` | Which batches make the plan |
| | `Planner/Materials.lua` | What a plan still needs, and the most to pay for it |
| | `Planner/Route.lua` | The way to learn each recipe, and the order to go in |
| | `Planner/Earning.lua` | The gold and time it takes to earn a balance |
| `ns.Core` | `Plan/Core.lua` | Makes, changes and drops the plan |
| | `Plan/Sharing.lua` | Shares balances between the resale of a plan and the recipes worth learning |
| | `Plan/Budget.lua` | The limit on gold at work, and what a plan may spend |
| | `Plan/Scans.lua` | Scans the Auction House, and plans or prices again after it |
| | `Plan/Rounds.lua` | Notes that the work of a plan has begun |
| | `Plan/Profile.lua` | The profile the player chose, and what changes with it |
| | `Plan/Guide.lua` | The way on the map |
| | `Plan/Steps.lua` | The next step |
| | `Plan/Phases.lua` | The lists of the window |
| `ns.Collector` | `Plan/Collector.lua` | The route to every recipe of one profession: makes it, leads along it and lists it |
| `ns.Merchant` | `Stops/Merchant.lua` | Opens the vendor stop and buys what the plan or a lesson needs |
| | `Stops/Merchant/Offers.lua` | Reads and remembers vendor offers |
| | `Stops/Merchant/Sell.lua` | Sells leftover goods to a vendor |
| `ns.Banker` | `Stops/Banker.lua` | Takes from the open bank what the plan needs, whole stacks as a right-click does. By itself when the bank opens, all at once when all fits |
| `ns.Trainer` | `Stops/Trainer.lua` | Remembers what a trainer teaches and for how much, and learns from him |
| `ns.Deliveries` | `Plan/Deliveries.lua` | The chosen chain of exchanges: its progress, its crafts and purchases, and the goods kept aside for it |
| `ns.Worthwhile` | `Plan/Worthwhile.lua` | The list of recipes, ranks and bags worth getting |
| `ns.Lesson` | `Stops/Lesson.lua` | Leads to recipes worth learning, and learns them |
| `ns.Delivery` | `Stops/Delivery.lua` | Carries out the next exchange: a quest, or the use of an item |
| `ns.Auction` | `Stops/Auction/Lookup.lua` | Asks for current listings and keeps the answers |
| | `Stops/Auction/Post.lua` | Posts and works out the price to match, also for checks and repricing |
| | `Stops/Auction/Inventory.lua` | Counts our auctions and owns the last complete snapshot |
| | `Stops/Auction/Reprice.lua` | Takes back undercut auctions, to post them for less |
| | `Stops/Auction/Buy.lua` | Buys, and follows a purchase until it is answered. A failure does not say what it is about: once all quotes and payments are answered, their number and `COMMODITY_PURCHASED` tell |
| | `Stops/Auction/Checks.lua` | Checks the plan against live prices |
| | `Stops/Auction/Shopping.lua` | Shows the materials in Blizzard's list |
| | `Stops/Auction/Visit.lua` | Opens, closes, and picks which of these has the next step |
| `ns.Craft` | `Stops/Craft/Craft.lua` | Crafts, and counts what was made |
| | `Stops/Craft/Search.lua` | Finds a recipe in Blizzard's list |
| `ns.Mail` | `Stops/Mail/Mail.lua` | Collects |
| | `Stops/Mail/Inbox.lua` | What the inbox has, and what left it |
| `ns.Ledger` | `Stops/Ledger.lua` | What sales and returned goods earned, and what is still owed |
| `ns.UI` | `UI/Shared/Frames.lua` | Native window chrome, dragging, resizing and docking |
| | `UI/Shared/Buttons.lua` | Icons and secure buttons, with their tooltip |
| | `UI/Shared/Rows.lua`, `UI/Tooltips.lua` | The lists of both windows, their click actions, and what a row tells |
| | `UI/Settings.lua` | The settings window and the profile and profession dropdowns shared with the main window |
| | `UI/Window.lua` | The main window, its gear and immediate profile and profession shortcuts, and the minimap button |
| | `UI/GoldBar.lua` | The main window's gold bar, its tooltip, and the compact Earned label it shares with the log |
| | `UI/Plan/PlanRows.lua`, `UI/Plan/SetupRows.lua` | Its rows: the plan, or what to do before one |
| | `UI/Timing.lua` | How long clicks and work in the background take, and what the game measured |
| | `UI/StepButton.lua` | Its main button, the key for it, and the skip button beside it |
| | `UI/Log/LogWindow.lua`, `UI/Log/LogRows.lua` | The log, and its rows |

`Auction/Lookup.lua` owns the current lookup and price wait. `A.Lookup(phase, id)` returns the listing tiers and whether they are for a commodity, or nil tiers if the answer is not ready. `A.Settled(tiers)` tells when the tiers arrived or the wait ended, and `A.CheckingStep(phase, id, about, at, all)` is the step until then. `A.Known(phase, id)` reads a fresh answer without changing the current lookup. While the player waits, `A.Ahead()` asks for the prices needed next, as fast as the game allows: once per visit for each item, after the count of our auctions. Answers count for 30 seconds, even when a new plan runs its checks again. A new plan does not restart a pending buying check. Beginning or dropping an order clears only the current lookup, and buying an item forgets its price. A click waits until the game is ready (`A.WhenReady()`), and the button is drawn again when any request makes the game busy. Posts and cancels go in runs, one click each, "2 of 8" on the button. The prices of all are asked first, but what has a price is offered while the others are on their way. Requests go in one order: the click, what the next step needs, then the count of our auctions and prices for later. `A.Offers()` tells that a click is possible: the count then waits, at most `ns.ANSWER` seconds. Cancel prices share one `ns.ANSWER` deadline, and auctions without a live price stay listed. Between those clicks nothing is asked that can wait (`A.InRun()`): no prices ahead and no count of our auctions, until the last click or `ns.ANSWER` seconds without one. Prices that get too old during a run are asked again together, at its end. The button sends one cancel at a time because replies may not name the auction, but offers the next as soon as the answer comes. An expected success does not make us read our auctions again. When the checks take off less than a tenth of the expected profit, the plan goes on instead of being made again. Goods whose price does not come are not posted: `A.SilentPost()` tells which, and they are asked for again after all else. A purchase or a post stays `local` to its file.
`Core.lua` and `Scans.lua` share `C.waiting`, a plan asked for during a scan, and `C.arrived`, how far a visit to the Auction House is. `C.PlanningStep()` is the step while a plan is made: it tells what the planner looks at, and `rate`, the gold per hour of the best plan so far, which the gold bar shows meanwhile. `C.BATCH` is the most items the game takes in one search.
Windows only decide what to show: every item is a `UI.Item()`, everything else in a list a `UI.Line()`, every header with lines a `UI.Section()`, every icon a `UI.IconButton()`, and every product in the log one `logItem()`, in a day or in Items, so the same thing looks and works the same everywhere. `UI.OnRoute(learn)` tells whether a recipe is shown by the way to it instead of by what it earns, and `UI.Skill(points, prof)` words skill points. `UI.ActionOf(item)` returns what a left click on an item does and how the tooltip tells of it, so no tooltip promises a click that does nothing. `UI.CostOf(way, have)` words what a recipe, rank or bag costs, for the list and the tooltip. `UI.Describe(tooltip, title, about)` starts a tooltip. `UI.ShowRows()` keeps the drawn rows when nothing visible and no action changed, and only gives them the new items, so a click never acts on old data. They share `UI.frame`, `UI.log` and `UI.open`, the open sections.

`UI.NewWindow(name, title, sizeKey, options)` starts a named window hidden. It owns the native close button (`CloseButton`),
`Inset`, the resize `grip`, drag placement, Escape and sounds. Pass `list = true` to get a ScrollBox in `window.list`.
`UI.ScrollArea()` places what scrolls in a window, a list or a form, with its bar.
The optional inset distances `insetTop` and `insetBottom` default to the native 60 and the shared 66. Sizes live in `ns.db[sizeKey]`
(`size` for main and `logSize` for log). The main window defaults to the right of the screen.
Pass `main = UI.frame` to dock a side window, on the right when it fits and on the left otherwise. Docked windows account for
one another and match the main window's height until resized. Resizing keeps them docked. Dragging gives each its own place,
which the game restores by frame name. Closing the main window closes all side windows. Use `HookScript` for window-specific
show and hide behavior so the shared behavior still runs.

A module may read another module's table only inside functions, never while loading, except `ns.On` and
`ns.Planner`, which are available to every file after `State`, and `ns.Sources.WhenRead`, which `Plan/Profile.lua` calls once.

## `ns`: shared state, helpers, event dispatch
- `ns.db`, `ns.char`: saved variables, set and defaulted on `PLAYER_LOGIN`.
- `ns.market`: the ruleset and faction, like "PvP Horde". `Market.lua` sets it at login, and opens the saved prices and sales of that market.
- `ns.at`: open windows, keys `ah`, `mail`, `merchant`, `trainer`, `craft` and `bank`.
- `ns.On(events, fn)`: adds a handler to one or more events, with spaces between them. Several per event run in load order, each through the game's `securecallfunction`: an error is shown, and the others still run. So do bag watches and the looks of each second at the Auction House. Only `PLAYER_LOGIN` runs before `ns.db` exists.
- `ns.Once(fn)`: a function that runs `fn` on the next frame, once, however often it is called until then. `ns.DAY`: its seconds.
- `ns.Opened(where, host)`, `ns.Closed(where)`: set `ns.at`, then `ns.UI.Dock(host)` or `ns.Refresh()`. The game never sends `MAIL_CLOSED`: `PLAYER_INTERACTION_MANAGER_FRAME_HIDE` tells that the mailbox closed.
- `ns.Settle()` holds redraws and the next craft while goods and counts can disagree. `ns.Settled()` ends that once `Craft.lua` sees the cast and its goods both counted, else half a second does.
- `ns.StopHere()`: the name of the stop whose window is open, as `ns.Nearest` takes it.
- `ns.Refresh()`: draws the button and the lists on the next frame, once, however many events ask for it. `ns.RefreshStep()`: only the button, at once. A click uses both: the button changes in the same frame, and the lists follow without working out the step again.
- `ns.Watch(id, fn, kind)`: after the next `BAG_UPDATE_DELAYED` events calls `fn(change)` for each non-zero change in the
  bag count of `id` since the last call. One watch of each kind for each item: `post`, `sell`, `back` (bought back from a vendor) or `buy` (the default), told in that order. `fn` returns
  how much of the change was its own, and the next is told the rest. `ns.Watch(id, nil, kind)` ends one, `ns.Watch(nil)` ends all. Bag updates always refresh.
- `ns.Log(kind, e)`: adds what really happened to `ns.char.log`, never a click. The kinds and fields are listed above it.
  The same thing again on the same day adds to its entry, which moves to the end. Trimmed to 14 days at login. `ns.logged` tells `LogWindow.lua` to redraw.
- `ns.Unlog(kind, id)`: forgets entries that came to nothing, and a total of nothing. Only `Log.lua` writes the log and the totals.
- `ns.Total(id, sold, unsold, profit, gap)`: adds to the results of one product. `ns.char.totals` keeps them for good,
  `{ [itemID] = { sold, unsold, profit, gap } }`, for Items in the log window. `Ledger.lua` adds to it whenever it adds to Earned.
  `gap`: how much more its sales earned than the plan expected. Unsold goods are not in it. Goods that come back are expected to bring what a plan would (`Planner.Ask`), not their usual price.
- `ns.Changed(id, why)`: something a check took off the plan, for the main list and the log.
- `ns.Drop(line, why)`: takes what is left of a line off the plan, with `ns.Changed`.
- `ns.Say(text)`, `ns.Name(id)`, `ns.Money(copper)`, `ns.Bags(id)`. `ns.Many(n, what)`: "1 item", "2 items".
- `ns.Line(id)`: the line that sells an item, never the one that makes it as a part.
- `ns.Skipped()`: lines with goods to post that the player skipped this time. `ns.LinesToPost(id)`: the lines whose goods of an item wait to be posted, of the plan first and then the skipped ones.
- `ns.Planner.Inputs(line)`: what a craft that is not finished still uses. `ns.Planner.Resells(line)`: goods to resell must still be bought. What a record or a line holds tells what it is, and no field names its kind: `recipe` for a craft, `exchange` for goods that balances pay for, neither for goods a vendor sells for gold (`ns.Planner.FromVendor`).
- `ns.LineFor(old, unit)`: the line for goods bought or made for `old`. Adds a new one when the plan no longer has any.
- `ns.ReadyToPost(line)`: has goods to post that are not on hold. `ns.Core.Recheck()` looks at those on hold again, at each visit and after each scan.
- `ns.RecipeKey(id)`: how a recipe is named in plans and in `ns.db.never`. `ns.LessonKey(learn)`: the same for a recipe or a bag. `ns.SellKey(id)`: how goods are named that the player keeps instead of selling.
- `ns.BuyStep(phase, goods, price, run, about, skip)`: the click that buys, and `ns.Buying(phase, goods)` the wait for it, worded the same at every stop.
- `ns.SmallestBag()`: the smallest worn bag for all goods, its slots, and the slots of all of them. `ns.Unworn(id)`: how many of a bag we have besides those worn.
- `ns.ToPost(id)`: how many wait to be posted, those skipped this time too. They never count as materials.
- `ns.Posted(id, n)`: that many were posted, so they no longer wait. Those of the plan first, then skipped ones.
- `ns.Free(id)`: bags minus goods waiting to be posted. `ns.Bank(id)`: count in the bank.
- `ns.Room(id, making)`: how many more fit in the bags, one slot kept free unless `making`. Unlimited while the item is not loaded.
- `ns.FitAll(list)`: whether all of `{ id, qty }` fit together. When the mail does not, goods in the bags are posted first. Returned goods always wait for that.
- `ns.SlotsShort(id, count)`: how many slots the player must free before that many fit.
- `ns.FullStack(id)`: the most one stack holds, endless while the item is not loaded.
- `ns.Space(id)`: the empty slots a plan can fill with an item, one kept free, and how many fit in each.
- `ns.Rank(id)`: what to take first when not everything fits, lowest first. Used by `Mail/Mail.lua` and `Merchant.lua`.
- `ns.BuyLimit(s)`: the most to pay at the Auction House for one of a material of `ns.Shortages()`, in whole copper.
- `ns.Purchases(shortages)`: purchase rows for materials, resale, and deliveries, with stock, missing quantity, and price limit. The index by item ID puts delivery first, then resale, then materials. Pass shortages to limit which materials are included. The list and the waiting vendor button use `ns.ItemProgress(row)` for plan goods. While waiting for delivery goods, the button shows only the name because the list's count leaves out reserved stock.
- `ns.ToBuy(shortages)`: what the plan can buy now, from vendors and at the Auction House, then the first item we cannot pay for, whether the ceiling blocks it, and the first item with no current vendor price. Decides both where to go and whether a plan goes on.
- `ns.Incoming(id)`: `Free` plus awaited mail plus bank, so what need not be bought.
- `ns.Owned(id)`: bags, awaited purchases and bank, goods to post too. Not what is on sale, nor auctions returning in the mail.
- `ns.Postable(id)`: how many in the bags can be posted, not what is bound, and where the first of them lies.
- `ns.AtHand(id)`: those and the bank, so what can be posted without waiting for mail. `ns.Loose(id)`: those that do not wait to be posted, so what may be sold to a vendor.
- `ns.Count(where, id, change)`: changes how many goods are in `mail` (purchases), `listed`, `returning` (cancelled), or `expired`. `ns.CountAtMost(where, id, most)` only lowers it. `ns.Returning(id)` adds both kinds of returning stock, `ns.Unsold(id)` also what is listed.
- `ns.Pay(id, unit)`: records what one unit really cost, in `ns.char.paid[id]`. Crafted goods cost what was paid for their materials. The highest price counts, until a new plan
  finds none of the item left. It only ever raises a line's `unitCost`, and so the floor. The planner counts it too (`env.paid`), or the
  price check would refuse the same plan again and again. `ns.Unpay(id, unit, before)` takes the price of a refused purchase back. `ns.ForgetPaid(id)`: none of them is left.
- `ns.BoughtOwn(id, qty)`: goods the player bought for himself at the Auction House, more than the plan needs, in `ns.char.own[id]`. They are gold at work, but no profit of ours. `ns.TakeOwn(id, qty)`: how many of those that just left the bags were his. What we bought or made leaves first.
- `ns.Lines()`: lines of the current plan, or an empty table.

- `ns.Stored(id)`: bags and bank. `ns.Listed(id)`: in our auctions. `ns.Mailed(id)`: awaited purchases. `ns.Arriving(id)`: `Free` and those. `ns.PaidFor(id)`: a paid material that we have or wait for.
- `ns.Recent(at, seconds)`: whether that was less than so many seconds ago, `ns.ANSWER` unless told otherwise. False without a time. The only way to compare an age with a limit.
- `ns.NextLook(last)`: the seconds until the next look at what still loads, twice as long each time, up to `ns.PATIENCE`. Without `last`, the first wait.
- `ns.Asked(late, delay)`: the time of something just asked, for `ns.Recent`. When no answer can come any more it calls `late`, or else draws all again. The only way to do something when the game did not answer in time.
- `ns.EmptySlot(outside)`: the first empty slot for any goods, not in the bag `outside`.
- `ns.Duration(seconds, detail)`: a time in the words of the game, a minute at least. `"rough"`: only its largest unit. `"exact"`: seconds too when it is less than a minute. `ns.VendorKey(id)`: how goods to resell are named, as `ns.RecipeKey` for recipes.
- `ns.HasQuestie()`, `ns.HasAllTheThings()`, `ns.HasTomTom()`, `ns.HasTradeSkillMaster()`: whether that addon is there. `ns.PointArrow(near)` and `ns.ArrowAt()`: the arrow of TomTom.

## `ns.Sources`, what we know about the world
- `EachRecipe(visit)`: every recipe of our professions, known or not. `Open(learn)`: neither learned nor refused by the player.
- `Teacher(id, told)`: who teaches a recipe, what he said himself first. `TrainerWay(teacher)`: the way to learn from him.
- `Price(id)`, `VendorPrice(id)`, `Deposit(id)`, `Sales(name)`, `Sellable(id)`
- `VendorBlocked(id)`: why no vendor sells it to us, nil when one may. `VendorPays(id)`: what any vendor pays for one.
- `SoldOut(offer)`: whether a saved offer had none left, for a day, as vendors restock. An offer he no longer lists is `gone` until seen again. `StockLeft(id)`: how many he had, at least one once he may have restocked.
- `Recipe(id)`: what we saved of a recipe, known or not. `Places(id)`: where a known one must be made.
- `SameCosts(a, b)`: whether two lists of costs ask the same. What is unknown is never the same, as a purchase relies on it. `SplitCosts(costs)`: the gold in a list, and the other costs. `CostList(saved)`: the list of costs saved by key.
- `Gone(offer)`: marks an offer that its vendor no longer lists, for gold or not, and returns whether that is new.
- `CostOf(key)`: the letter and the ID of a special cost. `AddNeed(way, need)`: something more that a way needs before it is open. `MissingQuest(q)`: the first quest still to do before this one, for ways and exchanges.
- `Sales(name)` returns sold, expired, average price before the cut (or nil), and how many sales
  that price comes from. `AddSales(name, sold, expired, unit)` adds to it.
- `ns.RegionSaleRate(id)`: the part of what is listed that sells in the region, from TradeSkillMaster's public API. Nil without it.
- `SaleRate(id)`: that rate, or `UsualSales(listed)` without it: the part that usually sells of goods with so many listings, and how many a day, fitted to the region's figures. Nil only without a price.
- `SoldPerDay(id)`: how many sell a day in one Auction House of the region, on average, from the same API, or else from `UsualSales`. Or how many we sell a day here ourselves, when that is more: `since` in a record of `ns.db.sales` is when its first sale came in. Nil only without a price.
- `Seen(id, price, listed)` keeps a scanned price, `listed` without our own auctions and nothing at all when only we sell it, `History(id)` reads it: `{ now, day, listed, lows = { [day] = lowest } }` in `ns.db.prices[market]`, for 21 days. A price older than yesterday does not count.
- Prices come only from our own scans. A vendor price is what the player saw, or before the first visit Blizzard's base price (`ns.Published.prices`), which no vendor was seen to exceed. QuestieDB tells who sells it, but not how many he has (ForeverDB does, and is not read), so a plan counts on one until the player saw him: in replays, counting on more planned hundreds of goods that a vendor has three of. `Unvisited()` lists what is worth such a visit: the goods of the ten sellers that bring the most for their way, kept in `ns.char.unseen`. `Expected()` tells what we came to the open seller for, and `Merchant/Offers.lua` marks what he does not sell for gold as gone. Three sellers known to ask something else are left out by name.
- `Lacks(source, prof, ranks)`: what we lack for `{ skill, level, lacks }`, as a list of texts, empty when nothing. `LacksLevel(level)` and `LacksStanding(standing)`: one such text, or nil. Trainers, rank books, recipe items and quests all use these, and nothing else compares a requirement of a recipe or rank with ours. Exchanges share only the level, as they can also have a highest standing.
- `ns.ItemAsks(recipe, item)`: the skill, specialization and standing a recipe item asks for before it teaches, from AllTheThings. They count for every way to get the item. `SkillFor(item, ranks, asked)` reads the tooltip, which also shows what the product asks for: the known skill decides, else the highest one.
- `OpenProfession()`: name of the player's own open profession, or nil.
- `Opportunities()`: list for `Planner.Plan`, from known recipes and seen vendor goods, then the same ready recipes grouped by output for planning intermediate crafts.
- Enchants that make no item are recipes without `gives`, so `Planner.Product` is nil and their line has no `output`: that is the one sign that a line makes no goods. `ns.LineName(line)` and `ns.Crafts(line, n)` name any line. The planner weighs an enchant like every other recipe, with an income of 0, so it needs an accepted loss and a profile where skill counts. `Opportunities(earn, have, skill)` adds them only for such a profile, and only with an item to go on.
- `Targets.lua` chooses that item: bound already, and without an enchant, or with the one we put there (`ns.char.enchanted`, by GUID and recipe). `Target(r)` is asked when planning, before each step and again at the click. An empty list from the game while the profession is open means unknown: `Targetless(r)` gives it `ns.ANSWER` seconds, then the line goes. While the game lists nothing, the item it told when the profession was open (`r.target`) counts, after the same checks. `Craft.lua` casts one at a time, and while Blizzard asks whether to replace an enchant or bind an item, the button waits: only the player answers.
- What the materials of such an enchant cost is a loss at once: `ns.Ledger.Enchanted` takes it off `char.earned`, the same cost that the plan shows as its profit.
- When `readRecipe()` keeps something new, add a step to `Form.lua` that calls `ForgetRead` for every profession: each is then asked for once.
- `WhenRead(fn)`: what follows once a profession was read: `fn(prof, learned, recolored)`. The last two tell whether it has new recipes, or others that give other skill, since it was saved.
- `ns.FindRecipeItems(recipes)` sets `Sources.loading` and returns true while QuestieDB is still matching recipes to items.
- `Learnable(lineOf)`: the same for recipes not known yet, each with `learn`, kept in `ns.char.lessons` while a profession is open. `Questie.lua` finds their recipe items in QuestieDB by name in the client's language (`ns.FindRecipeItems`) and caches matches for that language. It accepts both ordinary and full-width colons between the item prefix and the spell name. The item's tooltip gives `learn.skill` when we do not have the skill yet. `ways()` in `Lessons.lua` takes them from `Sources.Ways`, the same list that leads a collector. It keeps ways with known terms and time that are open now or once the profession has the skill. A known exchange can make up a missing cost or standing. The price includes the gold and time to earn it, and the budget covers the most gold needed before rewards arrive. `Planner.Learn` tries what we have the skill for first, then what we can pay for, then a known price, then what costs the least, and keeps the first that repays. `learn.seconds` includes the work of the way and the trip from the Auction House and back. Gold-only vendor lessons use the open merchant's price (`LessonPrice`) or the last in-stock price from a merchant One Button Gold has seen and can locate (`LessonVendor`). For special costs and standing, a known price from AllTheThings can open a way for planning. A price seen at the same seller takes precedence. Unknown copper is not free. Sold-out or missing offers in a loaded, unfiltered list suspend that seller's way until observed in stock again. A merchant refresh scores lessons after setting aside the held balance allocated to the current resale, and a purchase always checks the live offer.
- When a quest, an unvisited vendor, an unknown drop chance, or a special cost or standing cannot be priced for a trip, one such way per recipe may have `learn.farm`. `Planner.Learn` looks at it after the other ways. `Phases()` shows it under Worth farming, with its needs but no claim on a balance or delivery. `Lesson.lua` ignores it until we have the item. A way without an item, such as a quest that teaches a recipe or a rank itself, is shown there too.
- Trainers: `Trainer.lua` keeps in `ns.char.taught` what each one the player visits teaches, by name, with his price, skill and level, or false when he refuses. Before a visit, `ns.TaughtBy(recipe)` tells from AllTheThings who teaches it and the skill, and QuestieDB where they stand. No addon we support knows the price, so `learn.ask` is true and the tooltip tells what it is worth instead.
- `Planner.Learn` is the one rule for what is worth learning, the same in every profile. It never asks which profile it is: it takes the terms that `Planner.Plan` returns with the plan, so what a second, a skill point and an accepted loss are worth is the same as in the plan. To make a profile learn differently, change its settings. It keeps recipes that bring more than their cost within `payback` plans, in `ns.char.learn`. `learn.seconds` is the trip to get it. It costs, once, what a second of the plan earns. For Leveler only that of a hunt does (`terms.pace`), as its kills have no end. `learn.worth` is what is left after that and the cost, `learn.gain` the gold and `learn.points` the skill each plan adds. Points end where the recipe turns grey or at the cap, so they count once, not in every plan. `Phases()` adds them as `learn`, or as `level` when they need more skill first, which a profile that levels does not show. `Lesson.lua` clears `learn.skill` once that skill is reached, so they open while the plan stays. They are never planned before they are learned. A change of profile drops them, except those whose item we have. The next rank of a profession is a lesson too (`learn.cap`, `learn.room`), found by `Sources.Ways` like a recipe, so from a trainer, a book (`ns.RankBooks`) or a quest. `ns.ItemAsks` tells the skill and level a book asks, and `ns.Quest` those of a quest. One the player has to get himself, such as a quest or a book from a vendor not visited yet, is one to farm, and tells the skill and level it still needs. A trainer's rank is listed once we have both: it is worth the skill points it makes possible, so nothing in a profile where those do not count.
- Bags are lessons too (`learn.slots`, how many more slots than the smallest one worn). `BagItems()` finds them among our recipes, seen vendor goods and QuestieDB (`ns.FindBags`, kept in `ns.db.bags`), and scans ask for their prices. Only the tooltip tells the size, as the game writes it with `CONTAINER_SLOTS`. `Planner.Learn` makes the same plan with that many more slots (`env.slots`), and lists only the best bag, once for each worn bag that one more of it should replace: `slots` and `total` of each count on those before it. Those we do not have or make are bought. One we have, or that the plan makes (`from = "craft"`), costs what selling it would bring. `Lesson.lua` equips it by a click in place of the smallest, and a new plan follows. Bags for one kind of goods and bank bags are left out.
- `Points()`: a function for the planner (`env.skill`) that tells what skill a recipe should give. The game tells only its color, so `Recipes/Known.lua` estimates yellow and green, and keeps `points` and `grey`, the skill where they end, with each recipe.
- `Knows(id)`: true once a recipe is learned. `NEW_RECIPE_LEARNED` moves it from the lessons to our recipes at once. Each plan also starts with `CatchUp()`, which asks the game about every saved lesson, and `Ways()` leaves out an item that says "Already known".
- `Known.lua` owns saved recipes. It reads them on `TRADE_SKILL_LIST_UPDATE`, over several frames, and keeps them once all are read. `RecordLearned(id)` removes a newly learned lesson, keeps it as a recipe when usable, and returns it for the log. `RefreshCooldown(id)` updates the saved cooldown after a craft, keeping the last known end when the game gives none. `Merchant/Offers.lua` learns vendor goods.

## `ns.Time`, how long things take
- `Left()` in `TimeLeft.lua`: seconds until everything of the plan is posted, for the window. Counted from what is left, so it shrinks with every step. Not the wait for buyers, nor a scan. Nor a trip the player skipped (`C.Passed`), with the crafts and posts that need it.
- Cast times come from the game, `PACE` has the usual seconds for the rest. Nothing is timed or saved, so what the player does in between changes nothing.
- Ways come from the public `Estimate` of the route planner the player has, Polestar or Shortest Path Forever: walking, known flights, boats and the Hearthstone. `ns.RoutePlanner()` is the one place that knows them. Without one: on foot. `ns.Time.Way(from, to)` is the one answer to how long a way takes, for every time we tell or charge. `Left()` follows the stops in the order of the steps, each way from the stop before it: the mailbox, the bank and the vendors as `ns.StopRun` orders them, for both. Goods in the bags are posted before returned ones are collected, and vendors with one name at different places are different stops. Answers are kept for five minutes. The planner answers "busy" once it has no time left in a frame. Long work (`ns.Sliced`) then waits for the answer, a frame at a time, and never goes on with a guess. Elsewhere the way is told on foot for now, `ns.Time.waits` counts it, and all is drawn again: `Left()` keeps its last full answer until then. Places are chosen by the straight line (`ns.Nearest`, and `ns.Stop` for the way there and on to the Auction House), as one source can have hundreds: the planner is asked only for the way to the chosen one. `ns.Time.Rough` gives the time of a straight line, to compare many at once.
- `ns.Learn(name)` keeps where each stop is, in `ns.char.spots`, whenever its window opens. So places are known without Questie.
- `Add(todo, kind, id)`: fills `{ [what] = seconds }`, so that a shared material counts once. `Return(from, to)`: the way there and back. `Trip(id)`: the vendor of an item, and what it adds to the way to the Auction House: there from where we stand and on to it, less the way straight to it. So a vendor we stand at costs nothing, and one on the way costs little.
- `Planner.Plan` aims for the most gold per hour: it adds the batch that gains the most, time paid, until nothing pays. It does so again with a second priced at what that plan earns with it (`plan.wage`), until gold per hour no longer rises. Nothing limits how long a plan takes. What it leaves out is for the next plan, which follows by itself (`C.Continue`) and prices time by what is left then, so a long session still gets to the slower goods. `TRIPS` stands for the trips every plan needs, or the best plan would be one tiny quick craft. The skill points of Leveler, a larger bag and a hunt for a recipe are priced by the same pace (`terms.pace`). When the plan uses nearly all of the gold, it plans again without each of its products and keeps what earns the most, as one large batch can keep out several better ones. It never lists a larger part of the market for that.
- Those runs repeat most of their work, and so does `Planner.Learn`. So `fitFor` remembers each fit in `env.fits`, with all that it read of the plan so far (`watched`) and the gold it needed or lacked. It is used again only while all of that is the same, so it never changes a plan. What `fitBest` and `try` ask of `stock` is noted by itself. Anything else that can change during a plan must be compared in `fitFor`.
- What is bought, or what is made if that is more, fills the bags a number of times (`env.fills`, `plan.loads`). The first load is part of `TRIPS`, and each more takes as long again, in parts. So goods that earn little for their room make place for others.
- For a profile where a skill point is worth something, `Planner.Plan` first makes that plan. Its gold per second prices the skill points of a second one, which is kept when it gives points (`plan.points`, by profession). With `plain` at 0, as for Leveler, every run of a product or of one of its parts must give skill, and without any the plan stays empty instead of being made for gold. The recipe that gives the most skill for one craft then comes first, and among equals the one that gains the most for each point, as they share the points that are left. With `typical`, crafts that give skill are planned at their usual price (`Planner.Ask`), not at the low end. The live check before buying and the price floor stay the same. Crafts that give less than `least` do not count for skill while a harder recipe of their profession could be made at some loss, so Leveler never fills a plan with green ones instead. `plan.needs` has the loss for a point that such a profession needs before it gives any, and the list shows it. Goods already made and paid materials left over are still posted. `C.Useless(line)` keeps an older plan to the same rule: such a line leaves the plan before anything is bought for it. `plan.seconds` stays the real time. A batch must still profit without them, except for `ns.char.loss`, the most the player accepts to lose for a point. That counts with materials at their highest price, and only for points of the product, not of its parts. `line.loss` is that loss for one of the goods: the live check, `Planner.Floor` and goods that come back (`ns.char.posted`) keep to it. A craft joins goods still to post only when it also pays by their limit (`Planner.Least`, `env.least`), or the live check would refuse every new plan again. An undercut auction is still only cancelled when posting it again pays its full cost. `plan.wage` is real gold, never below zero.
- `Planner.OnlyToday(opps, terms)` lists the crafts that pay at today's price but not at the one a plan counts on, with both prices and the cost. `plan.today` keeps them, and the list shows those the plan does not make, so that a craft that looks good is never left out without a word.
- `plan.time` is the first full answer of `Left()` for a plan. `PerHour(plan)` gives the log and the main window the expected gold per hour over that time, and the seconds still left. It gives no rate once the plan is done.
- The planner gets the same times through `env.errand`, and charges each product only what it adds to the plan. Trips to the Auction House and the mailbox are part of every plan, so there only vendors count.

## Profiles: how the player likes to make gold
`Profiles.lua` is the only file to tune. `P.BASE` has every setting, with its meaning and default. `P.PROFILES` lists the profiles: each has a `key`, a `label`, `about` for its tooltip, and only the settings that differ.
- The core reads settings and never asks which profile it is: no `if` on a key. The planner gets the profile as `env.profile`, other files ask `C.Profile()`. `C.PaysForSkill()` tells whether skill points count towards the value of the current plan, `Planner.GivesSkill(recipe, points)` whether a recipe still gives any, and `Planner.CountedPoints` which points count for the profile. `C.LossNeeded()` lists the professions that no craft can raise at the accepted loss, with the loss that would: the list and the button both tell it. Recipes that wait for more skill are listed for every profile. `C.SetLeveling(id)` stores the profession's spell ID in `ns.char.level`, nil for all. `Sources.Points` reads that choice directly. A changed choice returns true from `C.SetLeveling` when the current profile pays for skill, so the caller can refresh the plan after saving the other settings.
- To tune a profile, set a number there. To add one, add an entry: the menu and the tests pick it up. A new setting goes in `P.BASE` with a value that changes nothing, and gets a test in `tests/Planner/Profiles.lua`.
- No other file names a profile, which `tests/Base/Structure.lua` checks. Texts use `Planner.LabelWith(setting)`. `C.UsesPrices()` tells whether plans need prices of the Auction House.
- No profile posts for less than a vendor pays: `Planner.Floor(line, vendor)` is the one lowest price.
- The order of steps is the same in every profile: a recipe that changes a plan not yet begun, the plan, new auction mail, then other recipes. `Collector.Go` words the way to each of them.
- What keeps gold safe is not in a profile: `SLIPPAGE`, `MAX_SLIPPAGE`, `MIN_DAYS`, `PROVEN`, `SUPPLY_SHARE`, the checks and the cost floor.

## Selling what the character holds
- A profile with `clean` above 0, as Cleaner, sells all goods it may. `C.Cleans()` tells. It plans only crafts that use held goods, for no more runs than those go into, and no resales.
- `Plan/Clean.lua` alone decides what may go. `ns.PlanBags`, `ns.PlanBank`, `ns.PlanPostable` and `ns.PlanVendorable` count it. In other profiles they give the counts of the game. `ns.ForSale()` lists the items, `ns.Staying()` the rest with the reason and what it is kept for.
- `ns.char.banked` is how many of each item in the bank may go, read while it is open. Nil until then: `ns.BankUnread()`. `ns.char.brought` counts goods that came into the bags for the plan. With the bags off, only those may go, so whatever brings goods in must call `ns.Brought(id, qty)`.
- Goods nobody paid for have `unitCost` 0. What a vendor pays for one is never stored as cost. `ns.WhyNoSale()` is the one reason why there is nothing to sell, for the button and the window.
- `ns.ToVendor()` lists what a vendor should get. Only with `clean` is he worth a trip, or the bank a visit, for that.

## The route of a collector
- A profile with `collect` above 0, as Learner, makes no plan for gold. `C.Collects()` tells, `C.Collecting()` is the profession, kept in `ns.char.collect` by its skill line, as `ns.char.level` is. `ns.RankSpell(skillLine, rank)` gives the spell of a rank from AllTheThings: without it no rank is offered.
- `ns.char.lessons` has every recipe not known. One that cannot be planned for gold has no `inputs`, and the planner never sees it. `ns.char.known` counts the known ones by profession.
- `Sources.Ways(id, recipe, ranks, told)` lists every way, in one form: `from`, `title`, `stop`, `place`, `cost`, `costs`, `seconds`, `chance`, `needs`. A new source is added there. A way with `needs` is locked, and says why. What is not known is never guessed: a price nobody knows has `ask`, and shows as unknown. `about`: the special cost comes from AllTheThings, and we did not see it yet.
- What vendors sell for more than gold is in `ns.db.special`, apart from `ns.db.vendor`, so gold-only buying never uses it. A cost is `{ key, qty }`. `Sources.Have(key)` reads a currency (`c`), an item (`i`), absolute standing (`f`) or gold (`g`).
- `Planner.Route(recipes, env)` is pure: it picks a way for each recipe and orders the stops. What is sure and hunts with a known chance are ordered together by the way between them, so a hunt on the way is done on the way. What nobody can estimate comes last.
- `Collector.Refresh()` asks for a new route. Several changes within a second lead to one, made over several frames, and the old one stays until then. It is not saved. It chooses and orders by `ns.Time.Rough`. The time it tells asks the route planner for the first stops.
- `Collector.Phases()` gives the next three stops a section each, in the order the button leads to them, and the others one together. What is locked comes closest to open first.
- `Collector.List()` gives its ways to `Lesson.lua`, which leads to them, buys and learns as for any other profile. `Worthwhile.Skip(way, why)` closes a way that did not work until the next scan, for every profile (`Sources.Close`), and the next list of ways takes another. Without `why`, `Collector.Skip` puts the recipe last, until the next plan (`C.Pass`).

## Exchanges and deliveries

- `Data/Exchanges/Store.lua` indexes exchanges by what they take and give. `Facts.lua` joins AllTheThings, QuestieDB, local inputs and the game's reward answers. An amount that is not known stays unknown.
- `Planner/Earning.lua` prices missing balances on one projected stock, cheapest first. Earlier targets are reserved. `Data/Exchanges/Quotes.lua` supplies prices, limits, time and balances, and keeps each quote for the plan. `Planner/Route.lua` shares held balances by benefit per point. The Learner counts each recipe equally. Other profiles compare what each use brings after its other gold and time costs.
- `Planner/Earning.lua` uses `P.MakeQuote` to compare making whole casts with buying a delivery input. Cast-limited recipes are excluded. Cast time counts in the chain, and missing reagents add their quoted price and source to its purchases. Held reagents count in the comparison but do not require gold.
- `Plan/Deliveries.lua` saves one chain for the next lesson or resale and owns its progress and kept-aside goods. Quotes keep recipe IDs and flat input terms. Delivery crafts are saved as part lines outside the sale plan. The step update uses `P.Parts` to size them before reading reservations and `P.Shortages` to find missing reagents. If both plans need an Auction House reagent, held stock serves the delivery first and the combined purchase uses the lower limit. While one of our deliveries still lacks an item, the plan buys none of it for itself from any source (`ns.CanBuy`), so the delivery's copy always comes through its own approved purchase. A quest the player accepted himself has no purchase of its own: it keeps its goods aside and the plan buys on. The materials of its crafts stay aside until the chain ends, also while it is refused or its facts are missing.
- The normal craft stop uses `P.Made` to spend a cast from the saved allowance. A failed cast can be retried with another click. The chain keeps the required output and reagents out of posting and unrelated crafts. Ending the chain removes its crafts, but an accepted quest still keeps its inputs aside.
- `Stops/Delivery.lua` handles item use and quest windows. `Stops/Merchant.lua` checks the live offer against the chosen cost and waits for the item to arrive before advancing a vendor step.

## Step modules
Each exposes `Step()`, returning nil or `ns.Step(phase, text, run, about, skip)`, and owns the events of its window. Without `run` there is nothing to click. `about` is for the tooltip of the button, under its full text: what happens and why. The tooltip adds how far the stop is (`ns.Time.Away`), and that a spell waits for the end of a fight. What the player must know belongs in `text`.
A step that only waits is `ns.Waiting(phase, what, count, about, ours)`. It words every wait the same: what happens, on which item, and how far, as in "Checking price: Silk Cloth (3 of 8)". `ns.Of(done, all)` and `ns.Turn(at, all)` are the only ways to word a count, and `ns.Turn` gives none for the only one. A total that nobody knows is never guessed. Texts about our own work (`ours`) stay on the button for half a second, then the newest follows. What the game does shows at once. Such a step exists so that `UI/Timing.lua` knows the button is not free yet. `ours`: it waits for our own code, not for the game. `A.HeldUp()` tells when the throttle is the reason. Trips are not timed, nor clicks that did nothing. The times are kept until a `/reload`, and measuring asks the game nothing. Each finished click is announced as `OneButtonGold.Click` through Blizzard's `EventRegistry`, each run of `ns.Sliced` as `OneButtonGold.Run`, and each answer of the game to a request as `OneButtonGold.Answer`. `Timing.lua` hears them there, and so can a development addon.
- `ns.ToCollect()`: what waits in the mail, `{ id, qty, back }` each: the purchases that the plan needs, then returned goods (`back`). Other purchases are the player's own. Away from the mailbox it looks for leftovers only among paid goods that are all in the mail. `ns.ToWithdraw()`: the materials in the bank, and goods to post that the player put there.
- `ns.ToolNames()`: the names of all tools our recipes need, as a set.
- `ns.ToolsFor(line)`: the tools that what is left of a line still misses.
- `ns.Shortages(have)`: the materials still to get, each with `limit`, the most to pay for one. The one way window modules ask for them.
- `Places.lua` has `ns.Nearest(id)`: the nearest friendly vendor of an item, from QuestieDB, by his name when only another character met him, or the nearest "Mailbox", "Auctioneer" or "Banker", from the lists of Questie. Any other name is a place to craft at, such as "Anvil", found among the objects of QuestieDB. Tools are found by name the same way. Both also from the places the player has been to (`ns.Learn`), so it works without them. `ns.Overseas(id)` tells that this vendor is on another continent, so he is visited after posting. `ns.StopRun(list, from)` puts the stops that can come in any order, the mailbox, the bank and each vendor, in the order that takes the least time on the way to the Auction House (`Planner.Order` by `ns.Time.Way`), for the steps and for `Left()`. `C.Guide` in `Guide.lua` keeps the map arrow on the next stop, and TomTom's arrow with it, and `C.Arrive` scans and plans when the Auction House opens.
- `ns.SamePlace(a, b)`: whether two places are the same, within `ns.SAME` yards. `ns.SellerName(id, near)`: who sells an item.
- `ns.Vendors` uses QuestieDB for seller places. If QuestieDB gives no side, AllTheThings can confirm one through `GetRawField("npcID", id)` and `GetRelativeField`: the NPC must be listed under Vendors and open to the character. Unknown sellers stay off the map. Who serves inside a dungeon stands at each entrance QuestieDB knows of it (`place.inside` names the dungeon, from `C_Map.GetAreaInfo`), and the button says so. A creature or object to loot there has no place. This rule covers recipes, ranks, purchases and vendor deliveries. Auctioneers, bankers and direct drop and quest locations keep their own rules.
- `ns.NearestVendor(id, from)` is the purchase destination for steps and travel estimates. For limited stock it only looks for the vendor whose stock we saw.
- `Places.lua` also has `ns.InReach(near)`: whether the game's interact key would pick someone who serves at that place. Then `StepButton.lua` lends the next step key to the game's own interact binding, with the same override as for a spell. Without a next step key, or with the interact key off in the game's options, nothing changes.
- Until then, a click or the key on a step that leads to an NPC of QuestieDB (`near.unit`) also pings him: `StepButton.lua` puts the game's `/targetexact` and `/ping` (`SLASH_PING1`, as its name is translated) on the secure button, as addon code may do neither, and runs the step after it. The same click gives the player's target back. Too far away to target, nothing is pinged. Not in a fight, nor with pings off in the game's options. In a group, the others see the ping.
- `Merchant.lua`: `ns.Merchant.Step()`. Opening a vendor buys once per visit, when all goods are loaded and only for the plan the player came with: every step with `buys`, for materials, goods to resell and lessons. What costs more than gold has none. What is left takes a click.
  `Merchant.Go` marks a buying destination, including for recipes. On `GOSSIP_SHOW`, One Button Gold opens that NPC's only option if it is an available shop and no quests are shown. Shift keeps the next dialogue manual. The shortcut does not confirm purchases.
  Goods of the plan that the player buys in Blizzard's own window count like ours, once they reach the bags.
  `Merchant.Lesson(item, limit)` offers a lesson purchase through the same bag confirmation as plan purchases. What costs more than gold always takes a click.
  `Merchant/Offers.lua` supplies `EachOffer(fn, special)` and `OfferCosts(slot)`. `EachOffer` returns whether all goods are loaded, and whether the list is also unfiltered, so that it tells what the vendor does not sell. `ScanOffers()` records what the vendor lists and returns whether the list loaded and whether the offers changed. `ClearOffers()` forgets the live offers on close.
  `Merchant.SellStep()` offers one leftover stack at a time, never automatically. Only a decrease in the bags is counted as a sale.
  `DropBlocked()` takes goods off the plan that their vendor is known not to sell to us, or only for too much. It runs before every step, so the player is not sent there for nothing.
  What this vendor no longer lists, has sold out, refuses, or sells above our limit leaves the plan with its reason, or the next step would lead back to him for ever. A delivery ends with the resale it was for (`Deliveries.Adopted()`), unless it was refused, which it still tells, or paid.
- `Auction/Visit.lua`: `ns.Auction.Step()` (a pending purchase first, then posting, then a scan, then undercut auctions, then buying), `ns.Auction.First()` (only the first two, which also come before opening a profession). At the neutral Auction House `ns.at.ah` stays unset, so nothing is scanned, bought or posted.
- `Auction/Checks.lua`: `ns.Auction.Reset()` forgets the checks of the previous plan and drops any unconfirmed quote.
- Posting matches the lowest price of goods sold in bulk, as the newest should sell first. Gear asks 1 copper less than others, never less than our own auctions.
  Goods with a current price go first, without waiting for the others. Those that got no answer in time go last.
  The Auction House ticker retries when Blizzard cannot yet classify a bag item. That item is never offered for posting while unknown, does not block other posts, and after `ns.ANSWER` seconds no longer delays planning.
  Blizzard's posting warning has no timeout. The addon waits while it is visible. The button then asks the player to review it. Accepting it starts a fresh wait for the bag update.
  Goods of the plan that the player posts in Blizzard's own window count like ours, once they leave the bags.
- `Auction/Reprice.lua` has `ns.Auction.RepriceStep()`: offers to cancel an auction that others undercut, one click each. Only for goods we posted, when
  at least 5% of the listings are cheaper, and when the new price still pays their cost and the lost deposit, and when selling all of it brings more than the time to cancel, collect and post it is worth at the pace of the plan (`lessonTerms.pace`). `ns.char.returning` counts them
  until they leave the mailbox, and `ns.char.listed` no longer does. That goes for every confirmed cancel of goods we posted, also by hand, and for a recent request that was not refused when the Auction House closes. A timeout or a refusal stops the wait, but a late answer can still confirm the cancel.
  The game names the auction neither when it answers our own cancel (it says 0) nor when it refuses one: both count for the oldest that waits. So cancels of the player's own goods are followed too, but never counted as returning. Only `ItemNotFound`, `NotEnoughMoney` and `DatabaseError` refuse a cancel, one for each error, and our auctions are then counted again.
  Each auction is looked at once per visit, and again after a newer scan. `A.RepricesSoon()` gives the goods to ask prices of ahead. With `ns.db.keepUndercut` none is looked at or listed, but cancels made by hand are still followed.
  Collecting a cancelled mail retires a late answer only if it matches the full amount of the only pending cancel for that item, an owned count no longer shows the auction, and no other return is already counted. An empty inbox or a partial attachment collection does not retire it.
  An expiry notice with an ID from the last owned-auction list moves those goods to `ns.char.expired` once. The plan and gold at work still count them.
  Each look at an inbox with all mail in view reconciles both kinds separately, without waiting for the mailbox to close. A mail that still loads only holds back the goods its subject names. An auction that vanishes without an observed expiry is not assumed to be a return.
  `Ledger.lua` gives goods that come back, cancelled or expired, a line of their own when the plan has none, so that they are posted again. Those the plan did not know about replace goods it still has to buy from a vendor. `ns.Ledger.UnitCost(name)` is the most one of our unsold goods cost: returns and reposts never ask for less.
- When a check before the first purchase takes something off the plan, a new plan follows by itself within a second, unless materials are paid. `ns.Sources.live` keeps
  what the checks found until a scan reads the item again, `{ [id] = { price, supply } }`, and `Price(id)` includes it, so the new plan does not repeat the old one.
- A material whose prices do not come within `ns.ANSWER` seconds is never bought. Only the products that need it wait, and the others go on, with their own share
  of shared materials. Once nothing else can be bought, its prices are asked for again, until they come or the Auction House closes. Each visit starts with all of them.
  The first purchase marks products that wait as `late`. When they can go ahead, check their selling price again and check materials that no paid product needs. Buying an input for a planned part counts as paying for the product that needs the part.
  A product whose own selling price does not come waits in the same way: nothing is bought for it, nor for a part that only it needs. Buying its materials by hand ends that wait.
- `Auction/Shopping.lua` has `ns.Auction.Shop()`: shows all materials still to buy in Blizzard's own list.
- `Craft/Search.lua` has `ns.Craft.Find(line)`: puts the recipe's name in Blizzard's search box, now or when its profession opens. `Unfind(line)` empties the box once all are made. It never selects the recipe: doing that from addon code can block crafting until a /reload.
- `Craft/Craft.lua`: `ns.Craft.Step()`, `ns.Craft.Craftable(line)`. A recipe whose place the game calls not met, such as a fire or an anvil, waits and names it, and a click marks the nearest one when QuestieDB knows it. Each recipe keeps its `places`, so the step that opens the profession already names them and leads there. Others go first. Checked each second while a profession is open. An order whose first cast does not begin within 3 seconds is offered again, a batch that began after `ns.ANSWER / 2` seconds without a cast, or half a second after `UPDATE_TRADESKILL_CAST_STOPPED` when no cast runs. A successful cast from the addon's batch still counts for its original round after the plan changes. Its finished goods and their cost stay, but parts remain materials. The click that opens a profession first ends any talk with an NPC, except at the Auction House.
- `Worthwhile.lua` owns `ns.char.learn`: `Score()` uses the new plan's terms, `Refresh()` scores again without replacing that plan, and `Found()`, `All()`, `Owned(l)`, `Take(fits)`, `Skip(learn, why)`, `Forget()` and `Teaches(id)` serve its consumers. What the player skipped stays in `ns.char.learn`, so that its item is not sold, but `All()` leaves it out. `C.RefreshLessons()` selects the collector route or the lessons of the current plan.
- `Lesson.lua`: `ns.Lesson.Here()` is the step for a recipe that can be learned or bought where we stand, `ns.Lesson.Away(first)` the way to the best one. The same for every source and profile. Always a click, except to buy for gold from a vendor or to take from the bank. It never pays more than `cost + worth`, nor more than `C.Budget()`. Before a plan is begun (`C.Unbegun()`), a trainer or vendor comes before its materials, after goods in the bags are posted. At the Auction House, the plan's own purchases there go before a trip elsewhere. Once a plan is begun, recipes wait until it has no more to do. A recipe item is used by the secure main button (`step.item`), only while no window could sell or move it. On `NEW_RECIPE_LEARNED` the recipe becomes a known one, and `C.Replan()` plans again unless there is work in progress. A new rank is seen by its higher cap on `SKILL_LINES_CHANGED`: its profession is opened again for the skill its recipes give now, then the plan follows.
- `Mail/Mail.lua`: `ns.Mail.Step()`, `ns.Mail.Collect()`. Auction mail with unread attachments waits until their size is known.
  Collection checks at the same 0.15-second pace as Open All Mail and sends only one command at a time.
  If a refusal names an item and its mail remains, other mail can go ahead. Mail with that item waits for another run.
  When a take makes room in an overflowed inbox, collection can resume on the game's next batch without another click.
  The wait ends if the player leaves or the game's refresh does not come in time. Collection never asks for another batch itself.
  The subject groups mail of the same kind without assuming a stable inbox index. Already unread mail does not block other mail.
  If more mail of the same group becomes unread, keep the last readable count for this visit rather than guessing what was taken.
- `Ledger.lua`: `ns.Mail.Track()` tells the ledger about sales (`Paid`) and returned goods (`Returned`) when they leave the open mailbox, whoever takes them. `BACK` maps their mail kinds to the stock counts. `Vendored(id, qty, unit, cost)` records the proceeds of paid goods sold to a vendor, and `BoughtBack` undoes it when the player buys them back.
  - `ns.Ledger.CountSold(auctions)`: counts sales as soon as the Auction House shows them, about an hour before their mail.
    `ns.char.sold` remembers them, so their mail adds only what was not counted, and corrects the money when it tells another price. Sales by bid are left to the mail.
  Goods of a cancelled auction can be posted again and lose their deposit, like expired ones, but do not count as unsold.
  When goods come back, their recorded cost counts in gold at work again, even if a plan between expiry and collection had cleared it.
  - `ns.Ledger.Earned()`: real profit of what the addon planned for this character, in copper, nil when nothing is known yet. It can be negative. A sale adds
    its money, minus the returned deposit and what the goods cost us. Expired goods subtract their deposit, if known.
  - `ns.Ledger.Coming()`: money still to come, in the mailbox, from auctions if all sell, and from sales not delivered yet, by product, for the tooltip of the gold bar. As last seen: `ns.char.cash`, `ns.char.asked` and `ns.char.sold`. Money seen in the mailbox is matched to sales by the same rule as money taken (`salesPaid`), so a payout that comes early counts once.
  - `ns.Ledger.Posted(id, qty, unitCost, gain, loss, own)`: records what we post in `ns.char.posted`, `{ [name] = { id, qty, cost, most, gain, loss, own } }`. `own`: how many of them the player bought for himself. Their sales and returns are in the log as "Bought by you", never in Earned or Items. Posts by hand too, of goods to post or paid for. The cost is what `ns.Pay` recorded, not what the plan expected. Other goods
    never count.

## `ns.Core`: the plan and the next step
Used by the window files and the tests: `Budget, SetLimit, MakePlan, Stale, Skip, Never, NextStep, Run, Phases, Progress, Continue`.

`Spendable()` gives the gold in the purse and, when set, the room under the gold-at-work ceiling. Addon purchases at vendors and the Auction House use both, including the final quote. `ns.PurchaseCost` also accounts for the higher recorded value of supplies already owned when buying more at a higher price. Without a ceiling, the profile's gold share sizes a new plan but does not limit individual purchases.
`MakePlan()` works over many frames (`ns.Sliced(kind, run, done, stale)`), so the game never freezes. All such work shares 5 ms of a frame, or 15 ms while the player stands still out of a fight, first come first served. Work that `stale()` says was replaced stops at once, so asking again never adds up. `kind` names the work for `/gold times`, which splits its time into working, loading and waiting for a frame. Work started inside other work counts its first part in both. The planner tells its stages through the optional `env.tell`, which `Core.lua` puts in words. It decides nothing. Long loops call `ns.Pause()`, which goes on in the next frame once those are used. While the game still loads items it looks again up to 20 times, and looks do not count while our own search of QuestieDB runs (`ns.QuestieBusy()`). If the stock it counted changes between frames, it tries again before replacing the current plan. If stock keeps changing after two retries, the current plan stays.
The current plan stays until the new one is done, and `Planning()` is true meanwhile. A new plan is made once per visit to the Auction House, after posting and after a scan when prices are old, with or without a limit (`ns.char.limit`). No plan needs a click: `Fresh()` makes one when nothing is left to do, or at the Auction House when prices are newer (away from it, a plan with work left stays and is only priced again), `Continue()` when the window is open and there is none yet or every product is done, once per plan. Both need prices of today. What the player skipped waits for the next visit. As plans come by themselves, opening a vendor only buys by itself once the player began a plan (`plan.counted`). A purchase in this visit keeps the plan, one from an earlier visit does not. A plan that was begun and still leads to a vendor stays for up to a day (`GoesOn()`), unless it needs something from the Auction House, which needs new price checks. `ns.AtWork()` is what we paid for all goods and materials we can still find. The planner, the button, the title and the log share it. Another `MakePlan()` drops the one being made. What is worth learning follows the plan.
`Scan()` searches for everything with `C_AuctionHouse.SendBrowseQuery` and reads it page by page. `C_AuctionHouse.SearchForItemKeys` asks for chosen items only, but its answers left out about 70% of the wanted goods that were on sale, and called themselves complete. The scan keeps only the lowest price and the quantity of each item, and never waits for names. Only a complete scan tells which goods are no longer on sale (`Sources.Scanned`). One that finds less than half as many goods as the last asks once more, as it may have read a late answer to another search.
A search without an answer within `ns.ANSWER` seconds is asked again, a page too, three times at most. The game keeps the results of one search only, so a scan waits while goods in the bags can be posted, and while the player or another addon searches, also when that began first: until all pages are read, or for `ns.ANSWER` seconds after the last sign of it. `ns.char.scanned` is when a scan was completed.
`ns.char.scan` is the last scan, also one that was cut off: how long it took, how it ended, and how many goods it found. The prices it read count, but the next scan starts from the first page.
A visit scans when that scan was cut off or began 15 minutes ago. Meanwhile `Auction/Visit.lua` shows `ScanStep()` instead of buying, because the game answers one search at a time. Goods to post still go first, and a purchase in progress still finishes.
Browse requests also wait while a visible Blizzard Sell form has an item selected: throttle events make that form compare an unavailable deposit with the player's gold. The scan resumes when the item is cleared or the player switches tabs.
`plan.at` is when it was made, `plan.why` the two rows of an empty one: the main reason, and what to do. `Never(key, never)` adds a product to `ns.db.never` or allows it again, and `Phases()` lists those as `never`.
Materials we own count at what selling them would bring (`resale` in `Planner.lua`), never more than getting them costs. A craft with all materials paid is planned when it beats that and its price covers what they cost (`env.paid`). Otherwise they wait, and `plan.unused` says why. `ns.LeftOver()` lists paid materials no line uses, with `why`, `advice` and `act`, the step that deals with it. It reads the bags once for the whole list and keeps nothing for the next call. `post`: a new plan gives it a line marked `spare`, posted like all goods and never below cost. The next plan may use it as a material again (`ns.Spare(id)`). `vendor`: `Merchant/Sell.lua` sells it, a click for each stack, when a vendor pays more than both the price of today and the usual one. `collect`: from the mailbox. Without `act` it stays: tools, what waits for a better price, what is soulbound or refused, and what we neither craft with nor saw at a vendor, as the player may have bought it for himself.
`Began()` marks a plan once something is bought or crafted for it (`plan.counted`).
`SkipItem(item)` is the one way to skip something this time, for the skip button (`SkipStep(shown)`, with the `skip` of the step) and the menu of a row. `line`: a product, or a part with all that needs it. `goods`: goes on without getting more of an item (`ns.Without`, which also serves goods a vendor does not sell us). `learn`: a recipe, rank or bag. `pass`: a key for `Pass(key)`, for a trip (`mail`, `bank`, `ah`), an auction to cancel or goods to sell. A trip is passed over until the player is there anyway, and everything until the next plan. A step without `skip` only waits, or has no alternative: the button is then grey.
`plan.skipped` has the lines skipped this time that still had goods to post. The next plan brings back those goods that are still there.
`Phases()` lists only the steps that have something in them. Their items are `{ id, qty, line }`. Buying has two phases, `vendor` and `ah`, named like the source of a material. Their items also have `bags` and `mail`, what is already there. All sections work alike: a list function without side effects gives the items (`ns.Shortages`, `ns.ToCollect`, `ns.ToWithdraw`, `ns.ToCancel`, `ns.LeftOver`), the step that does the work has the key of its section as `phase`, `Steps.lua` leads there from anywhere, and `T.Left()` counts it. `ns.LeftOver()` is split by `act`: `sell` for a vendor, `keep` for what stays. Every item of `keep` tells what it is kept for in `kept`: `sale`, `craft`, `tool`, or `own` for what only the player can use, and nil while nobody knows. `advice()` in `Needs.lua` decides it for paid goods, `ns.Staying()` for what a cleaner leaves, and `Phases()` for goods on hold. `PlanRows.lua` shows it in the first column of that section only, the `lead` column of `UI.Item()` that the log uses for what happened, so the reason at the right no longer has to say "keep". No trip is made only to sell: any vendor visited will do. `cancel` lists `ns.ToCancel()`, one item for each auction to take back. Only current listings put one there (`ns.char.undercut`), never a scan. It stays in the list away from the Auction House, until the auction ends, some of these goods sell, or prices are too old to plan with. The button still checks the price again before it offers the cancel.
A material that is cheaper to make than to buy gets its own plan line with `part = true`: it has no `price`, is never
posted, and its craft item has no `line`. In `plan.lines` a part always comes before all that needs it: `Shortages` counts on that order to pass on what a product can pay. `Planner.Parts(lines, have)` recounts how many are still needed.
`Planner.Shrink(lines, id, available, have)` cuts the crafts that a shortage leaves without materials, including those that use a short part.
`available` is the total already owned and still available to buy for `id`; `have` counts owned or incoming stock for other materials.
A product is planned only if it also pays with its Auction House materials at their usual price, when that is higher. A craft that may lose gold for its skill is measured at today's price instead.
The selling price is the lower of today's price and the low days. After `PROVEN` own sales with a known price, their average
replaces the low days. `Planner.Profit(income, cost, share, lost)` is the one rule for expected profit, and `Planner.Net` the one for the cut.
`plan.profit` counts the cost that `Earned` will: what `ns.Pay` recorded, or today's price of what we never paid for. Choosing between plans
(`plan.gain`, `plan.wage`) counts materials we own at what selling them would bring instead. The gain in a post step is for when all sell, at the recorded cost.
Expected profit is multiplied by `Planner.Share`, the part of our goods that should sell. Where the daily sales are known (`SoldPerDay`), it falls
with the size of the batch: half of what sells in a whole day. What we sold or what expired before counts for `PAST` goods at most, against `PROVEN`,
or goods we sold before would always look better than new ones. `ShareOfMore` is that part for goods on top of those on sale.
Without daily sales it is the sale rate, then what we really sold and what expired.
The first batch is a part of what sells in `days` days, or of the listings when there is no sale rate. Only then our own sales raise it.
Goods that wait more than a day for a buyer count as losing `hold` of their cost for each day after it, when choosing only: `plan.profit` does not have it. With `skillTime` at 0 it does not count for runs that give skill and lose no gold.
Without the region's figures, `UsualSales` gives both from the number of listings: goods with few listings sell badly. Without any rate all goods should sell, until some expire.
`ns.db.deposit` is `{ [itemID] = deposit for one, from the last post, also by hand }`. Once some goods may expire, the expected profit loses
that deposit for the share that does not sell. Unknown counts as 0.
`ns.char.listed` is `{ [itemID] = units in our running auctions }`. A new plan counts them as goods we already have.
`A.Look()` in `Auction/Visit.lua` moves a visit on, on the frame after the event that it waited for. The look each second is only for events and answers that got lost.
The plan of a visit waits until they are counted and cancels are answered (`ns.Auction.Counted()`), at most `ns.ANSWER` seconds for each. Changes during an outstanding count call for one fresh count after its answer or timeout, without extending the wait for the plan. Unanswered or incomplete counts are retried while the house stays open. Mail of a sale or of expired goods lowers the count too.
`Auction/Inventory.lua` gives repricing a read-only list (`A.OwnedAuctions()`). `A.RemoveOwned(auctionID)` removes a cancelled or expired auction and keeps a stale count from putting it back during the visit. Each complete count tells `Reprice.lua` which pending cancels it still sees.
A step that opens a profession has `spell`, which `StepButton.lua` offers on a secure button. So has each craft in `Phases()`, which `Rows.lua` offers on its row.
A click on the main button then also runs the craft step: the profession is open as soon as the spell is cast, and the game accepts a craft only during a click.
A click or the key runs only the step that the button shows (`UI.RunStep()`): when the step has changed since, `Run(shown)` only draws the new one. The craft after a secure click is not compared, as its spell has just changed the step.
Keeps `directions()`, which sends the player to the mailbox and the bank before crafting, to save a second visit. It leads to the first stop of `ns.StopRun`: the mailbox, the bank and the vendors have no order of their own. Order of steps: auction, mail, merchant, craft, directions, new mail (`ns.Mail.News()`), "Nothing to do now".
`directions()` passes over what does not fit in the bags, and asks to free slots only when nothing else is left. Vendors come before posting while a full stack, or all we need of an item, still fits: fill the bags, then go to the Auction House once.
While a crafting profession was never opened, `NextStep()` only opens those, after posting at the Auction House, and `MakePlan()` does nothing. Without any scan, and without a plan, it leads to the first scan. With prices over a day old and nothing else to do, it leads to the Auction House, as `Outdated()` tells. There, asking for a plan scans first when prices are old, and the plan follows by itself. `Setup()` then gives the list of both, which `SetupRows.lua` shows instead of the plan. The optional addons of `ns.MissingAddons()` follow it, and stay under the plan as one closed section. They never lock planning.
`Progress()` counts the products of the plan that are done, and all of them, for the title of the window. `Replan(why)` uses the latest settings unless the plan was begun or there is work in progress: then `why` is kept as `plan.news`. `RecipesRead(opened, why)` follows each read of a profession: when the player just opened it, a plan with news is made again, also when it was begun, except during a craft, a delivery, an arrival or a scan, or with old prices. `Suggestion()` gives the reason to ask for a new plan, or nil: that news, or new prices that took more than a tenth of the expected profit (`plan.lost`, the same limit as the checks before buying). The window shows it as its first row, and a click on it or on the refresh icon calls `RefreshPlan()`. `RefreshPlan()` asks for a new plan even in place of one that was begun, keeping goods and paid materials. If prices are too old, it waits for the next Auction House visit. `SetProfile(key)` clears the plan with `ClearPlan()` and refreshes when the profile changes. Only goods to post stay, and a delivery that was begun goes on until the next plan. Until then `plan.cleared` keeps paid materials from being offered to a vendor. A profile (`ns.char.mode` has its key) never changes a price limit. Choosing one where `point` is above 0 asks to open again only the professions whose skill or cap changed since they were last open (`Sources.ForgetOldColors`), as their recipes can have other colors. The plan refreshes again after the last one is read. `line.held` is what one of the goods on hold would lose.

## Settings and profile shortcut

The main window gear opens and closes the settings window through `ns.UI.ToggleSettings()`, even during setup. It is a `ns.UI.NewWindow()` like the log. `UI/Settings.lua` uses Blizzard's `SettingsListSectionHeaderTemplate` for its four sections:

- General: profile, next-step key, minimap button (`ns.db.hideMinimap`), cancelling undercut auctions (`ns.db.keepUndercut` turns it off), and the gold-at-work limit (`ns.char.limit`, empty for the profile's share).
- Leveler: profession to level (or all professions) and accepted loss per skill point (`ns.char.loss`).
- Learner: profession whose recipes to collect (`ns.char.collect`).
- Cleaner: whether it may sell from the bags and the bank. Saved as what is off (`ns.char.keepBags`, `ns.char.keepBank`) by `C.SetCleaning`.

The window stages all edits together until Save. Cancel, Escape and closing it discard them. Refresh plan also saves them. The game refuses binding changes during combat. Save uses `C.Replan()` unless Refresh plan was pressed, the profile changed, or `C.SetLeveling(id)` reported a profession change while Leveler was active. Those cases use `C.RefreshPlan()`, via `C.SetProfile(key)` when switching profiles. `UI.ProfileMenu(parent, width, selected, pick)` builds both profile dropdowns. `UI.ProfessionMenu(parent, width, field, staged, pick)` builds the profession menus of both windows. The main window shows that of Leveler or Learner beside the profile, only while that profile is active. Its menus apply right away: `C.SetProfile(key)`, `C.SetLeveling(id)` with `C.RefreshPlan()`, and `C.SetCollecting(id)`.

## Rules
- One owner: only `Lines.lua` changes a line of the plan. Other files tell it what happened, such as `Bought`, `Made`, `Posted` or `Returned`.
- The game first. Before writing code, look for it in this order: Blizzard's API, events, templates, mixins and global strings
  (`wow-ui-source`), then our own helpers above, then the public API of an addon we already support. Write our own only when none does it.
- Use Blizzard's frames, fonts, colors, sounds and texts. No own widgets, no copies of what the game already keeps or translates.
- Agnostic: learn from the game what differs per item, profession, class, realm or language. No special cases. Keep an exchange ID or amount in the local data file only when neither the game nor a supported addon supplies that fact as structured data. Record what was checked, and remove the entry when a supported source supplies it.
- Canonical: one way to do each thing, the game's own when it has one, and every caller uses it. When a second case appears,
  move the first into a shared helper instead of copying it, and delete the old way in the same change.
- Smart means one general rule that replaces several cases, and a good default instead of a setting.
- Least code: extend or delete before adding. There is no limit of lines, but `luacheck` limits their length.
  Never save code by cutting safety, tests or clarity.
- Real gold is at stake. Never weaken a price limit, the two-click purchase, or the "never below cost" floor. Its one exception is the loss for a skill point that the player sets.
  The second click cannot go: tried in the real game, it ignores a payment without a click of its own and reports nothing (#13).
- Every bug fix comes with a test that fails without it.
- An improvement changes a decision, can be tested, and adds no setting. Replay a new pricing rule on recorded scans first,
  with early and late days compared separately.
- No fallbacks: when the one way cannot do something, leave it out instead of adding a second way.
- No new libraries, no code for other clients, no speculative options.
- Lua 5.1 syntax only (the game). Local `lua` is newer, so avoid `goto`, `//` and integer-only operators.
- Do not write to `/Applications/World of Warcraft`.

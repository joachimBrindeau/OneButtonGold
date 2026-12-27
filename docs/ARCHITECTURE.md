# Next Gold: module contract

One file per responsibility. Saved variables: `NextGoldDB` (account) and `NextGoldCharDB` (character).

Every file starts with `local _, ns = ...`. Modules talk only through the functions below. State that is not
listed here stays `local` to its file. `NextGold.toc` has the order in which files load.

| Folder | What is in it |
|---|---|
| `src/Data/` | What we know: shared state and events, prices and recipes, times, places |
| `src/Plan/` | What to do: the planner, the plan, the way there, the next step |
| `src/Stops/` | What happens at each stop: vendor, Auction House, profession, mailbox |
| `src/UI/` | What the player sees: the main window and the log |
| `tests/` | The simulated game and its tests, and the limit of lines |

Three modules are spread over several files, which share one table. To change something, open the file of that job:
- `ns.Auction`: `AuctionLookup.lua` asks for listings and works out the price to match, `AuctionPost.lua` posts and counts our auctions,
  `AuctionBuy.lua` checks the plan and buys, `Auction.lua` opens, closes and picks the next step.
  They share `A.live`, the current lookup, and `A.checkingSince`. A purchase or a post stays `local` to its file.
- `ns.Core`: `Core.lua` makes the plan and follows scans, `Guide.lua` leads the way on the map, `Steps.lua` decides the next step and
  gives the window its lists.
- `ns.UI`: `Components.lua` has what both windows are made of, `Window.lua` is the main window, `LogWindow.lua` the log. Windows only decide what to show: every item is a `UI.Item()`, everything else in a list a `UI.Line()`, every header with lines a `UI.Section()`, every icon a `UI.IconButton()`, so the same thing looks and works the same everywhere. They share `UI.open`, the open sections, `UI.log`, and `UI.NewWindow`, which makes both resizable and keeps their sizes in `ns.db.size` and `ns.db.logSize`.

A module may read another module's table only inside functions, never while loading, except `ns.On` and
`ns.Planner`, which are available to every file after `State`.

## State.lua: shared state, helpers, event dispatch
- `ns.db`, `ns.char`: saved variables, set and defaulted on `PLAYER_LOGIN`.
- `ns.market`: Auctionator's name for the ruleset and faction, like "PvP Horde". `ns.db.sales` and `ns.db.scans` are kept per market.
- `ns.at`: open windows, keys `ah`, `mail`, `merchant`, `craft` and `bank`.
- `ns.On(event, fn)`: adds a handler. Several per event run in load order. Only `PLAYER_LOGIN` runs before `ns.db` exists.
- `ns.Opened(where, host)`, `ns.Closed(where)`: set `ns.at`, then `ns.UI.Dock(host)` or `ns.Refresh()`.
- `ns.Refresh()`: `ns.UI.Refresh()` when the UI exists.
- `ns.Watch(id, fn)`: after the next `BAG_UPDATE_DELAYED` events calls `fn(change)` for each non-zero change in the
  bag count of `id` since the last call. One watch at a time. `ns.Watch(nil)` clears it. Bag updates always refresh.
- `ns.Log(kind, e)`: adds what really happened to `ns.char.log`, never a click. The kinds and fields are listed above it.
  The same thing again on the same day adds to its entry, which moves to the end. Trimmed to 14 days at login. `ns.logged` tells `Window.lua` to redraw.
- `ns.Total(id, sold, unsold, profit, gap)`: adds to the results of one product. `ns.char.totals` keeps them for good,
  `{ [itemID] = { sold, unsold, profit, gap } }`, for Items in the log window. `Mail.lua` adds to it whenever it adds to Earned.
  `gap`: how much more its sales earned than the plan expected. Unsold goods are not in it.
- `ns.Changed(id, why)`: something a check took off the plan, for the main list and the log.
- `ns.Say(text)`, `ns.Name(id)`, `ns.Money(copper)`, `ns.Bags(id)`.
- `ns.Line(id)`: the line that sells an item, never the one that makes it as a part.
- `ns.ReadyToPost(line)`: has goods to post that are not on hold.
- `ns.RecipeKey(id)`: how a recipe is named in plans and in `ns.db.never`.
- `ns.Free(id)`: bags minus goods waiting to be posted. `ns.Bank(id)`: count in the bank.
- `ns.Room(id, making)`: how many more fit in the bags, one slot kept free unless `making`. Unlimited while the item is not loaded.
- `ns.SlotsShort(id, count)`: how many slots the player must free before that many fit.
- `ns.Most(id)`: the most of one product to have, a third of the bag slots that take it.
- `ns.Rank(id)`: what to take first when not everything fits, lowest first. Used by `Mail.lua` and `Merchant.lua`.
- `ns.Incoming(id)`: `Free` plus awaited mail plus bank, so what need not be bought.
- `ns.Await(id, qty)`: changes how many purchased goods are awaited by mail.
- `ns.Pay(id, unit)`: records what one unit really cost, in `ns.char.paid[id]`. The highest price counts, until a new plan
  finds none of the item left. It only ever raises a line's `unitCost`, and so the floor.
- `ns.Lines()`: lines of the current plan, or an empty table.

## Sources.lua: `ns.Sources`, what we know about the world
- `Price(id)`, `VendorPrice(id)`, `Sales(name)`, `Sellable(id)`, `ScanAge()`
- `Sales(name)` returns sold, expired, average price before the cut (or nil), and how many sales
  that price comes from. `AddSales(name, sold, expired, unit)` adds to it.
- `SaleRate(id)`: the part of what is listed that sells in the region, from TradeSkillMaster's public API. Nil without it.
- `SoldPerDay(id)`: how many sell a day in one Auction House of the region, on average. From the same API.
- `changed`: true once Auctionator's price history could not be read. Then `MakePlan` keeps the current plan and says so.
- `OpenProfession()`: name of the player's own open profession, or nil.
- `Opportunities()`: list for `Planner.Plan`, from known recipes and seen vendor goods.
- `Learnable()`: the same for recipes not known yet, each with `learn`, kept in `ns.char.lessons` while a profession is open. `Vendors.lua` finds their recipe items in QuestieDB by name (`ns.FindRecipeItems`), the item's tooltip gives the skill it needs: `learn.skill` when we do not have it yet. Recipes taught by trainers have no such item and are left out. `Planner.Learn` keeps those that repay their cost within `PAYBACK` plans, in `ns.char.learn`. `Phases()` adds them as `learn`, or as `level` when they need more skill first. They are never planned before they are learned.
- `Knows(id)`: true once a recipe is learned.
- Learns recipes on `TRADE_SKILL_LIST_UPDATE`. `Merchant.lua` learns vendor goods.

## Time.lua: `ns.Time`, how long things take
- `Left()`: seconds until everything of the plan is posted, for the window. Counted from what is left, so it shrinks with every step. Not the wait for buyers, nor a scan.
- Cast times come from the game, `PACE` has the usual seconds for the rest. Nothing is timed or saved, so what the player does in between changes nothing.
- Ways come from the public `Estimate` of the route planner the player has, Polestar or Shortest Path Forever: walking, known flights, boats and the Hearthstone. `planner()` is the one place that knows them. Without one: on foot. `Left()` follows the stops in the order of the steps, each way from the stop before it. Answers are kept for five minutes. When the planner has no time left in a frame, `busy` is true and we ask again.
- `ns.Learn(name)` keeps where each stop is, in `ns.char.spots`, whenever its window opens. So places are known without Questie.
- `Add(todo, kind, id)`: fills `{ [what] = seconds }`, so that a shared material counts once. `Trip(id)`: the vendor of an item, and the way there from the Auction House and back.
- `Planner.Plan` adds the batch that gains the most, time paid, until nothing pays. It does so again with a second priced at what that plan earns with it (`plan.wage`), until gold per hour no longer rises. `TRIPS` stands for the trips every plan needs, or the best plan would be one tiny quick craft. `Planner.Learn` pays for time at the same rate.
- `plan.time` is the first full answer of `Left()` for a plan. Current plan in the log divides the expected profit by it: gold per hour.
- The planner gets the same times through `env.errand`, and charges each product only what it adds to the plan. Trips to the Auction House and the mailbox are part of every plan, so there only vendors count.

## Step modules
Each exposes `Step()`, returning nil or `ns.Step(phase, text, run, about)`, and owns the events of its window. Without `run` there is nothing to click. `about` is for the tooltip of the button: what happens and why. What the player must know belongs in `text`.
- `ns.ToCollect()`: the purchases in the mail that the plan needs, `{ id, qty }` each. Others are the player's own. `ns.ToWithdraw()`: the same for the bank.
- `ns.Shortages(have)`: the materials still to get, each with `limit`, the most to pay for one. The one way window modules ask for them.
- `Vendors.lua` has `ns.Nearest(id)`: the nearest friendly vendor of an item on this continent, from QuestieDB, or the nearest "Mailbox", "Auctioneer" or "Banker", from the lists of Questie. Any other name is a place to craft at, such as "Anvil", found among the objects of QuestieDB. Tools are found by name the same way. Both also from the places the player has been to (`ns.Learn`), so it works without them. `ns.TakeNearest(list, from)` puts the nearest vendor first, for the steps and for `Left()`. `C.Guide` in `Guide.lua` keeps the map arrow on the next stop, and TomTom's arrow with it, and `C.Arrive` scans and plans when the Auction House opens.
- `Vendors.lua` also has `ns.InReach(near)`: whether the game's interact key would pick someone who serves at that place. Then `Window.lua` lends the next step key to the game's own interact binding, with the same override as for a spell. Without a next step key, or with the interact key off in the game's options, nothing changes.
- `Merchant.lua`: `ns.Merchant.Step()`. Opening a vendor runs that step once per visit, when all goods are loaded and only for the plan the player came with. What is left takes a click.
- `Auction.lua`: `ns.Auction.Step()` (a pending purchase first, then posting, then buying), `ns.Auction.Reset()` (forget the
  current lookup and cancel a quote that is not confirmed).
  Lookup and purchase state are private to it. At the neutral Auction House `ns.at.ah` stays unset, so nothing is scanned, bought or posted.
- When a check before the first purchase takes something off the plan, the next step is "Make a new plan". `ns.Sources.live` keeps
  what the checks found until the next scan, `{ [id] = { price, supply } }`, and `Price(id)` includes it, so the new plan does not repeat the old one.
- `AuctionBuy.lua` also has `ns.Auction.Shop()`: shows all materials still to buy in Auctionator's Shopping tab, through its public API.
- `Craft.lua` also has `ns.Craft.Find(line)`: puts the recipe's name in Blizzard's search box, now or when its profession opens. It never selects the recipe: doing that from addon code can block crafting until a /reload.
- `Craft.lua`: `ns.Craft.Step()`, `ns.Craft.Craftable(line)`. A recipe whose place the game calls not met, such as a fire or an anvil, waits and names it, and a click marks the nearest one when QuestieDB knows it. Each recipe keeps its `places`, so the step that opens the profession already names them and leads there. Others go first. Checked each second while a profession is open. An order the game drops without a word is offered again after `ns.ANSWER / 2` seconds without a cast. The click that opens a profession first ends any talk with an NPC, except at the Auction House.
- `Mail.lua`: `ns.Mail.Step()`, `ns.Mail.Collect()`. The only place that records sales and expiries.
  They count when they leave the open mailbox, whoever takes them, in `countMails()`.
  - `ns.Mail.CountSold(auctions)`: counts sales as soon as the Auction House shows them, about an hour before their mail.
    `ns.char.sold` remembers them, so their mail adds only what was not counted. Sales by bid are left to the mail.
  Goods of a cancelled auction can be posted again and lose their deposit, like expired ones, but do not count as unsold.
  - `ns.Mail.Earned()`: real profit of this character in copper, nil when nothing is known yet. It can be negative. A sale adds
    its money, minus the returned deposit and what the goods cost us. Expired goods subtract their deposit, if known.
  - `ns.Mail.Posted(id, qty, unitCost, gain)`: records what we post in `ns.char.posted`, `{ [name] = { id, qty, cost, gain } }`. Other goods
    never count.

## Core.lua, Guide.lua, Steps.lua: `ns.Core`, the plan and the next step
Used by `Window.lua` and the tests: `Budget, SetBudget, MakePlan, Stale, Skip, Never, NextStep, Run, Phases, Progress, AskReset`.
`MakePlan()` works over many frames (`ns.Sliced`), so the game never freezes. Long loops call `ns.Pause()`, which goes on in the next frame after 5 ms.
The current plan stays until the new one is done, and `Planning()` is true meanwhile. `Reset()` or another `MakePlan()` drops the one being made. What is worth learning follows the plan.
`Scanning()` follows Auctionator's own scan events, for both kinds of scan and whoever started it. Meanwhile `Auction.lua` shows `ScanStep()` instead of posting or buying,
because our searches would make Auctionator drop the prices it has read so far. A purchase in progress still finishes.
`plan.at` is when it was made, `plan.why` the two rows of an empty one: the main reason, and what to do. `Never(key, never)` adds a product to `ns.db.never` or allows it again, and `Phases()` lists those as `never`.
`Phases()` lists only the steps that have something in them. Their items are `{ id, qty, line }`. Buying has two phases, `vendor` and `ah`, named like the source of a material. Their items also have `bags` and `mail`, what is already there.
A material that is cheaper to make than to buy gets its own plan line with `part = true`: it has no `price`, is never
posted, and its craft item has no `line`. `Planner.Parts(lines, have)` recounts how many are still needed.
A product is planned only if it also pays with its Auction House materials at their usual price, when that is higher.
The selling price is the lower of today's price and the low days. After `PROVEN` own sales with a known price, their average
replaces the low days. Expected profit is multiplied by `Planner.Share`, the part of our goods that should sell: the region's
sale rate, weighed as `PROVEN` goods of our own, then what we really sold and what expired. The first batch
is a part of `DAYS` days of the region's sales, or of the listings when those are unknown. Without a sale rate all goods should sell, until some expire.
`ns.db.deposit` is `{ [itemID] = deposit for one, from the last post }`. Once some goods may expire, the expected profit loses
that deposit for the share that does not sell. Unknown counts as 0.
`ns.char.listed` is `{ [itemID] = units in our running auctions }`. A new plan counts them as goods we already have.
A step that opens a profession has `spell`, which `Window.lua` offers on a secure button. So has each craft in `Phases()`, offered on its row.
A click on the main button then also runs the craft step: the profession is open as soon as the spell is cast, and the game accepts a craft only during a click.
Keeps `directions()`, which sends the player to the bank before crafting, to save a second visit. Order of steps: mail, merchant, auction, craft, directions, "Make a plan".
`directions()` passes over what does not fit in the bags, and asks to free slots only when nothing else is left.
While a crafting profession was never opened, `NextStep()` only opens those, and `MakePlan()` does nothing. Without any scan, and without a plan, it leads to the first scan. With prices over a day old and nothing else to do, it leads to the Auction House, as `Outdated()` tells. There, asking for a plan scans first when prices are old, and the plan follows by itself. `Setup()` then gives the list of both, which `Window.lua` shows instead of the plan.
`Progress()` counts the products of the plan that are done, and all of them. `AskReset()` asks before it drops a plan with paid materials left to use. `line.held` is what one of the goods on hold would lose.

## Rules
- The game first. Before writing code, look for it in this order: Blizzard's API, events, templates, mixins and global strings
  (`wow-ui-source`), then our own helpers above, then the public API of an addon we already support. Write our own only when none does it.
- Use Blizzard's frames, fonts, colors, sounds and texts. No own widgets, no copies of what the game already keeps or translates.
- Agnostic: learn from the game what differs per item, profession, class, realm or language. No lists of items or names, and no
  special case for one of them. An ID is allowed only when the game has no way to ask for it, with a comment that says so.
- Canonical: one way to do each thing, the game's own when it has one, and every caller uses it. When a second case appears,
  move the first into a shared helper instead of copying it, and delete the old way in the same change.
- Smart means one general rule that replaces several cases, and a good default instead of a setting.
- Least code: extend or delete before adding. `tests/size.lua` limits the lines of code, and `luacheck` their length.
  A feature that does not fit must first make room. Never make room by cutting safety, tests or clarity.
- Real gold is at stake. Never weaken a price limit, the two-click purchase, or the "never below cost" floor.
- Every bug fix comes with a test that fails without it.
- An improvement changes a decision, can be tested, and adds no setting. Replay a new pricing rule on recorded scans first,
  with early and late days compared separately.
- No fallbacks: when the one way cannot do something, leave it out instead of adding a second way.
- No new libraries, no code for other clients, no speculative options.
- Lua 5.1 syntax only (the game). Local `lua` is newer, so avoid `goto`, `//` and integer-only operators.
- Do not write to `/Applications/World of Warcraft`.

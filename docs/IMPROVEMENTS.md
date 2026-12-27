# Improvements: cost, return and reliability

Goal: the most gold per click, with the least risk, in very little code.
Every item must pass this test: it changes a decision, it can be tested, and it adds no setting.

Status: **done** (built and tested in simulation, not yet confirmed in the real game), **doing** (assigned), **next** (accepted, in this order), **test** (only if real data supports it), **no** (rejected, with the reason).

## Now

- **Installed, new:** hands-off steps and a more native look (89 to 101). `/reload` is enough.
- **Clicks that remain:** the game only accepts a real click to buy or post at the Auction House, to open a profession and to start a craft. One click does both of the last two (149). Paying also keeps its separate confirm click: without it the game does nothing and does not say so (166). A vendor needs none (152), except for what is left after the first try.
- **Installed:** recipes worth learning (77) use only the game, QuestieDB and Auctionator. Open each profession once more if the window asks for it.
- **Fixed, please check:** the minus sign of an open step did not show. It is now drawn at its own size, as Blizzard does.
- **Installed, new:** one main button (102 to 104) and missing tools (105, 106). Open each profession once, so that its tools are read.
- **Installed, please check:** the code was cleaned up without changing what it does (126). Look at dragging and resizing the window, the line above the main button, and the plus and minus signs.
- **Installed, new:** steps respect bag space (122) and take the most useful goods first (125). Slow crafts that earn little are left out (123), and no limit is a fixed amount of gold or items any more (124). Make a new plan to see it.
- **Installed, please check:** scanning should freeze the game less (121).
- **Installed, new:** a plan uses more of the amount you invest (120).
- **Installed, new:** clearer price checks for buying and selling (114 to 117), and a red circle to drop the plan (118).
- **Installed, new:** the window says when it is loading, plans appear sooner (112), and its tooltip tells why it can use less than your amount (113, 119).
- **Installed, new:** the main button shows how far Auctionator's scan is, and waits for it (110).
- **Installed, new:** the window can be resized by its bottom right corner (109).
- **Installed, new:** the amount to invest is asked only when making a plan (108).
- **Installed, new:** one click opens a profession and starts its first batch (149).
- **To check in the real game:** nothing else of this session has been seen there yet. Most important: the scan and plan at the Auction House (89), the arrow (92, 93), the mailbox (94), one click at a vendor (95), whether "Worth learning" shows recipes, and whether texts at the bottom overlap.

## Hands-off, and more native

Built and tested in simulation only.

| # | Improvement | Before | Status |
|---|---|---|---|
| 89 | Opening the Auction House scans when prices are older than Auctionator's own interval (15 minutes by default), plans, opens the window and checks prices | Three clicks: rescan, Plan, open the window | done |
| 90 | Opening the window, or closing the last unread profession, plans by itself when there is no plan, it is finished, or prices are newer | A click on Plan | done |
| 91 | Never replace work in progress: goods to post, or materials paid at the Auction House | Not needed while planning was by hand | done |
| 92 | The map arrow points to the vendor by itself and is removed on arrival. A mark the player made is only replaced by a click | A click marked the vendor | done |
| 93 | The same arrow to the nearest mailbox, auctioneer and banker, from Questie's lists | Only text: "Go to the Auction House" | done, needs Questie |
| 94 | The mailbox empties its auction mail by itself, once per visit | A click | done |
| 95 | One click at a vendor buys all stacks of everything the plan needs there. Every stack is checked against its price limit | One click per stack | done |
| 96 | Item names in their quality colour | All white | done |
| 97 | The bars and plus and minus signs of Blizzard's recipe list for the steps | Old quest log signs, no bars | done |
| 98 | Shift-click links an item in chat, Ctrl-click previews it, by the game's own function | Nothing | done |
| 99 | The game's window sounds and gold coin | Silent, the word "gold" | done |
| 100 | Open a profession through the game function instead of the hidden spell button | - | no: the client refuses it from addons (found by SkillUpForever) |
| 102 | One main button for everything: the separate Plan button is gone. "Make a plan" asks for the amount (108) | A second button at the top | done |
| 103 | A finished scan makes a new plan by itself, unless work is in progress | Plan lit up (84) and waited for a click | done, replaces 84 |
| 104 | Price age and rescan icon moved to the top, where Plan was | At the crowded bottom | done |
| 105 | Tools a recipe needs, such as Flint and Tinder, are bought from a vendor with the materials. Without a known vendor, the recipe is left out and a chat line says why | Only noticed when crafting failed | done, read when a profession is opened |
| 106 | The Craft button names a missing place, such as an anvil or a fire | Nothing said so | done |
| 107 | Open a profession and start its craft with one click | Two clicks | replaced by 149. First tried twice in the game on 26 December, with the tool and materials in the bags. A craft asked for without its own click never started, and no error was shown |
| 108 | The amount to invest is asked only when making a plan, in the game's own money popup, with the last amount filled in. Newer prices update an unfinished plan with the same amount, without asking. A click on the plan line at the bottom makes a new plan at any time | An Invest box that was always there | done, changes 89 and 90: a first plan, or one after a finished plan, waits for an amount |
| 109 | Drag the bottom right corner to resize the window. The size is remembered | A fixed size | done, with the game's own resize grip |
| 110 | The main button follows Auctionator's scan, whoever started it: "Scanning prices (42%)...". Our own price checks and posting wait for it, a purchase already waiting for your confirmation does not | Only waiting when a plan was asked for | done. Before, our searches could spoil a running scan |
| 111 | One way to do each thing: one scan state, one tooltip for all buttons, one way to mark the map, one right-click menu, one wording ("leave it out") | Separate copies | done for the window and the steps |
| 112 | Right after "Make a plan" the window says "Loading your items..." and the button "Making your plan...". The plan appears as soon as its items are loaded, checked four times a second instead of once. "Worth learning" follows on its own | An empty window | done. The wait was also for the recipes worth learning, which the plan does not need |
| 113 | The plan line shows how much of your amount it uses, and its tooltip says why it can be less | Forcing the whole amount into the plan | done. Each product is held to about 2% of what is listed until own sales prove demand. Replay with 10g, his recipes and empty bags: 5.17g spent, +4.21g. At 4% it would be 9.45g and +7.28g, at 10% 9.99g and +9.83g, if all of it sold, which nothing proves yet |
| 114 | Gear is looked up with the search that Blizzard's sell window uses | The search for other goods | done. On 26 December "I could not check the price" came up three times in his game: once for Murloc Scale Breastplate, which is gear, and twice for Enchanted Lute, which may not be. The cause for the lute is not established. Not seen in the game yet |
| 115 | One line above the main button says what it does and why: "Does it still sell for enough?", "Cheapest now: 5s. You earn 1s each", "90c each now, your limit is 1s" | Only an item name | done |
| 116 | What the price check changes is listed in the window under "Changed since planning", with the reason | Only in the chat | done |
| 117 | A check starts as soon as the game accepts the next request, and an empty answer is asked once more | Looking again once a second, and trusting an empty answer | done |
| 118 | A red barred circle drops the plan. Goods ready to post stay, and prices already paid are remembered | Only replacing it | done, one click |
| 119 | The plan line is short: "Spend 4g 1s, expect +3g". The amount you invest is in its tooltip | All in one line | done, changes 113 |
| 120 | Gold that would stay unused buys more of each product: from 2% of what is listed, step by step up to 5%, only while less than 90% of your amount is used and only when it gains more | Always 2% | done, changes 113. Replay with 10g, his recipes and his running auctions: 9.99g spent and +8.59g expected, instead of 6.01g and +4.67g. More goods to sell, so more can stay unsold. At 20g and above it stops at 12.44g |
| 121 | During a scan only the button is updated, not the whole window | Drawing the list again for each percent, and for each item the scan loads while a price check waited | done. May help with the freezes seen on 27 December, whose cause is not established: Auctionator's own work, and that of other addons, is still there |
| 122 | Steps respect bag space: vendor buying, mail, bank and crafting use only what fits, counting started stacks and special bags. One slot stays free for crafting. What does not fit waits while crafting and posting make room. Only when nothing else is left: "Free 2 bag slots", with the item it is for | Only a message after the mailbox stopped responding | done |
| 123 | Crafting time costs 10 silver a minute when choosing what to make, parts included. The profit shown stays real gold | Time was free, so 178 campfire kits for 61 silver looked good | done. Replay with 10g: 529 crafts, 73 minutes, +8.59g becomes 96 crafts, 18 minutes, +6.47g. Only two cast times in the replay are measured (10 and 12.5 seconds), the others are assumed. The addon asks the game for each |
| 124 | Limits follow the plan, not fixed amounts. A craft must earn at least half as much for its time as the average craft of the plan that ignores time. The most of one product is a third of the bag slots, like its third of the gold. The least profit of 1 silver is gone | 10 silver a minute (123), 200 items (22), 1 silver | done, changes 22 and 123. Replay with 10g: 162 crafts, about 26 minutes, +7.32g. It assumes stacks of 20 and mostly assumed cast times |
| 125 | When not everything fits, mail and vendors give first what needs no empty slot, then materials of the best craft, the scarcest first so that it can be made, then goods to sell in plan order | The last mail, or the vendor's first item | done |
| 126 | Each rule has one home: the price after the auction cut, goods ready to post, old prices, recipe keys, cooldown ends, materials to buy at the Auction House, bag space and loot order. The window uses Blizzard's own drag template | The same formulas and conditions in several files | done. Both test suites pass and the plans for his saved data are identical at six budgets |
| 127 | The window lists only steps with something in them, so every step can be expanded. With nothing at all it says "Nothing to do yet" | He saw steps that expand to nothing. Empty lines tell nothing, and the main button already names the next step | done, please check |
| 128 | Long functions split by job: the rows of the window, counting a craft, what goods cost without any stock. One waiting time for purchases and posts | Several jobs in one function, and the same number in two files | done, both test suites pass |
| 129 | TomTom's arrow leads to the next stop too, named after the place. Next Gold only replaces and removes its own point | TomTom does not follow the game's map mark. Other navigation addons can, so they need no code here | done, please check with TomTom enabled |
| 130 | What a vendor has sold out of leaves the plan when his window is open, with the reason. From afar the line above the button tells the stock we last saw. "Worth learning" offers no recipe from a vendor who had none left | The button stayed grey at the vendor: "Buy 1 Recipe: Great Rage Potion from Hagrus". The game tells the stock only while the window is open | done, please check |
| 131 | Goods to post wait at most ten seconds for a price (what happens then: 134). Throwing weapons are looked up as goods sold in bulk | "Checking Deadly Throwing Axe" blocked everything behind it. That the wrong search was the cause is possible, not proven | done, please check |
| 132 | "Spend, expect" follows the plan: skipped, sold out, shrunk, or a lower price at the check. A plan in progress also takes the prices of a new scan | The totals stayed as they were when the plan was made | done, please check |
| 133 | The window keeps the place the game gave it back after a `/reload`, and is placed last | An empty window with a round hole. The game's log shows why: "SetPoint would result in anchor family connection" stopped it halfway. That the restored place is the trigger is likely, not proven | done, please check |
| 134 | No answer about a price no longer puts goods on hold: they are posted at the price of the last scan, or the usual price without a recent one. The line above the button says so, and a late answer replaces it | On hold until the next visit. Only a price below your cost still holds goods | done, please check |
| 135 | Gear and other goods sold one by one are looked up sorted by buyout, as Blizzard and Auctionator do | Sorted by unit price, which they do not have. The game's log shows no answer for ten seconds, then the next item answered at once. That the sorting was the cause is likely, not proven | done, please check |
| 136 | With full bags you are no longer sent to the Auction House to buy. When what is needed fits only in part, goods to post go first, before the vendor, the bank or buying | Buying at the Auction House ignored bag space and came before posting | done, please check |
| 137 | Purchases count as collected as soon as they leave the mailbox, whoever takes them: Next Gold, you, "Open All" or another addon | It sent you back to a mailbox you had emptied. By hand was noticed only 90 seconds after the last purchase, and only with no other purchase in the mailbox | done, please check |
| 138 | Without the mail icon on the minimap, only purchases last seen inside the mailbox still count as waiting | It sent you to an empty mailbox for purchases collected earlier, until you opened it once more | done, please check |
| 139 | A purchase counts as on its way until the game says new mail came, or all of it shows in the mailbox, also after a `/reload` | Fixed waits of 90 seconds after a purchase and 10 seconds after a `/reload`, which were guesses | done, please check |
| 140 | The game's own events end a wait: a failed cast, a full bag or missing gold at a vendor, a refused post, a dropped price request, failed mail, a cooldown that started | Fixed times. Ten seconds stay only as a safety net when the game says nothing at all, for vendor purchases, posts and Auction House answers | done, please check |
| 141 | All money on one line at the top: Spend, Expect, Earned. Earned is the real profit of your sales so far. The age of the prices moved down, above the main button | Earned at the top, the plan at the bottom | done, changes 119, please check |
| 142 | Bulk goods are posted in several auctions instead of one large one: as large as what other sellers usually list (the median), at least one full stack. The button says "Post 20 of 182", one click per auction, one price lookup for all. Your history: 75 of 83 bulk sales were paid as the whole auction, so a large one seems to pay only once all of it is sold | One auction of 182 | no, replaced by 163 |
| 143 | Goods a vendor shows but does not let this character buy, such as Jagged Arrow (level 40) at level 39, leave the plan with the reason, and stay out of new plans until you gain a level and see them at a vendor again | "Buy 3800 Jagged Arrow from Asoran" while talking to Asoran | done, please check |
| 144 | A log window, opened by the log icon left of the reset icon: what was planned, bought, made, posted and sold, what came back, and what left the plan or is on hold and why. Newest first, by day, with what each day earned. Looks like Blizzard's Transfer Log, keeps 14 days per character | Messages that scroll away in the chat | done, please check |
| 145 | Sales and expired auctions also count when you or another addon collect them at the mailbox, in Earned and in the log | Only mail Next Gold collected | done, please check |
| 146 | With TradeSkillMaster and its app, products start from the region's sale rate: it lowers their expected profit and their first batch. It weighs as much as ten goods of our own, so own sales and expired auctions take over. Without it nothing changes | All goods were expected to sell until some expired | done, please check. His history, 90 items: 20% of units sold at rates under 0.3, 93% above 0.7. Replay with his recipes at 10g, no own sales, goods selling at the regional rate: 40% unsold instead of 66%, 1.38g instead of 3.81g in unsold goods, but +1.01g instead of +1.79g. Lowering only the expected profit gave +2.14g with 4.01g unsold. The replay uses the same rates it plans with, so it does not prove them |
| 147 | Goods shown in red, such as Jagged Arrow at level 39, stay in the plan and are tried. Only when the game refuses the purchase do they leave it, with the level they need, until you gain a level. Replaces 143 | The red color alone, which does not tell whether a purchase fails | done, please check |
| 148 | The days of the log open and close like the steps of the plan. Above them All time, closed at first: Earned, the cost of goods in auctions or mail, and for each product how many sold and the real profit, best first | Days that were always open, and Earned in the main window | done, changes 141, please check |
| 149 | One click opens a profession and starts its first batch. The button names the craft, and the line above it the profession it opens | Two clicks for each profession | done. In the game on 27 December one click started a craft. The full batch is tested in simulation only |
| 150 | Count the time of the whole plan: buying, mail, bank, vendors, crafting, posting and the way there. Show what is left, and charge each product only the time it adds | Only cast times counted, and nothing showed how long a plan takes. Replay with every recipe, assumed times (3 seconds a craft): at 10g 7 minutes and +82.27g become 6 minutes and +79.97g, at 50g 15 minutes and +121.41g become 13 minutes and +117.42g. With the known recipes the plans stay the same | done, please check. The starting times are assumed until the player's own replace them |
| 151 | Take travel times from the player's route planner, Polestar or Shortest Path Forever, stop by stop. Without one, the usual time of the player's own trips | A straight line on foot ignored flights, boats, the Hearthstone, walls and detours, and measured every stop from where the player stood | done, please check |
| 152 | Opening a vendor buys what the plan needs there, once per visit, with the same checks for every stack | One click per vendor | done, tested in simulation only |
| 153 | In reach of the vendor, auctioneer, banker or mailbox the plan leads to, the next step key is the game's own interact key | Finding and clicking the right one in a crowd | done, tested in simulation only. Which of the four work is still to check in the game |
| 154 | One "Set up" list: the professions, the first scan, and a row that opens the game's key bindings while the next step key is not set | Only professions, and tooltips for the rest | done, tested in simulation only |
| 155 | An empty plan gives its main reason and what to do, with the days of prices still needed | Four counts, also those of 0 | done, tested in simulation only |
| 156 | The title counts finished products, and Craft shows its time | Only what is left in each step | done, tested in simulation only |
| 157 | A gear under the mouse opens the menu of a row. One beside the other icons of the window asks for another amount, and the plan line is only text | Only tooltips said so, and a click on the plan line did it | done, please check how it looks |
| 158 | The red circle asks first when paid materials are left to use, and goods on hold show their loss in the list | One click dropped it, and "On hold" | done, changes 118, tested in simulation only |
| 159 | One chat message, once per account, says what missing optional addons add | Only the README named them | done, tested in simulation only |
| 160 | Learn where the stops are and how long the player's own trips between them take. A route planner only fills in the ways not gone yet | Without Questie no place was known, and without a planner every trip took the same time | done, tested in simulation only. 40 more lines of code |
| 161 | Do nothing at the neutral Auction House, and never point the arrow at its auctioneers | It takes 15% instead of 5%, and a scan there would mix its prices with those of the faction | done, tested in simulation only. How the game names the side of an auctioneer is still to check |
| 162 | Keep sales and the time of the last scan per ruleset and faction | Sales of a character on another market changed the plan, and a scan there made old prices look new | done, tested in simulation only |
| 163 | Post bulk goods in one auction again | 142 assumed that a large auction pays only once all of it is sold. One of 3800 arrows was paid for 870 while 2930 were still listed | done |
| 164 | Time nothing: ways from a route planner, else on foot, and usual times for the rest | Whatever the player did in between ended up in the learned times, and telling it apart needed ever more rules | done, tested in simulation only. Replaces the learned trip times above |
| 165 | A craft whose place is missing, such as a fire or an anvil, shows "Missing: Anvil" without a click, and is offered by itself once the game says the place is near. Crafts that need no place go first | 106 named the place, but still offered a click that the game refuses | done, changes 106, tested in simulation only |
| 101 | Blizzard's tree list, money input, refresh button, spinner and panel positioning | - | no: more code for the same result, or it would push Blizzard's windows aside |
| 166 | Confirm an Auction House purchase within the limit without a second click | Two clicks for each purchase | no, the game refuses it. In the game on 27 December a confirmation sent by a script as soon as the final price came did nothing: no purchase, no error, no answer, and the game's own window stayed open. Counting it as paid would be wrong, so the confirm click stays |
| 167 | Ask to collect only the purchases the plan needs, in the step, the list and the time left | It sent the player to a mailbox for goods he bought for himself | done, tested in simulation only |
| 168 | The place a craft needs, such as an anvil, is named before its profession is open, and the arrow leads to the nearest one. Tools and places are looked up by the same rule, by the name the game gives | Only named once the profession was open, and only tools were looked up | done, extends 165, tested in simulation only. Fewer lines than before. Open each profession once more, so that its places are read |

## Ten UX improvements

Built and tested in simulation. How they look and sound still has to be checked in the real game.

| # | Improvement | Before | Status |
|---|---|---|---|
| 79 | Open the current step's row by itself, and close it when done | Every row must be opened by hand | done |
| 80 | Show why a plan is empty inside the window | Only a chat line says it | done |
| 81 | Show what the plan costs beside what it should earn | Only the expected gain is shown, costs are split over two rows | done |
| 82 | A sound, and a flashing game icon when in the background, when a craft batch ends | The player has to watch the button | done |
| 83 | Mark goods on hold in red in the list | Only the tooltip says it | done |
| 84 | Highlight Plan when a newer scan exists than the plan used | A new scan changes nothing visible but the price age | done |
| 85 | Show the most we will pay for a material in its tooltip | The limit is hidden until Auctionator opens or a price is refused | done |
| 86 | A way to undo "Never suggest" | It is permanent | done |
| 87 | Right-click a recipe worth learning to dismiss it | Only planned products have that menu | done |
| 88 | Name the next-step key in the main button's tooltip, or say how to set one | The key exists, but nothing in the window mentions it | done |

## 1. Cost of making something

| # | Improvement | Why | Status |
|---|---|---|---|
| 1 | Count every vendor click once, wait for the goods | A fast second click orders and pays twice | done |
| 2 | Keep vendor goods that arrive after a new plan | Paid goods are not counted or posted | done |
| 3 | Require a profit at the material's usual price too | Replay: crafts still profitable at the next scan rose from 93.9% to 96.8% (early days) and 95.7% to 96.5% (late days). Only 8 of 21 scan days had enough history, listing prices only | done |
| 4 | Make a material when that is cheaper than buying it, across all professions | Finds profits a single recipe hides | done |
| 5 | Check all materials of a craft before buying the first one | One missing material strands the others already paid for | done |
| 6 | Respect limited vendor stock for materials | The planner treated vendor materials as unlimited, even when we saw a stock of 3 | done |
| 7 | Cost a batch on the real listings, not on the cheapest unit | The scan price may cover one unit. The 10% limit protects us, but the plan then shrinks | done by 5 and 37: the real listings are read for the whole quantity before the first purchase |
| 8 | Remember what was really paid per item | Cost and floor price used the planned price. Now the highest price paid counts while we have any of the item | done |
| 9 | Value owned materials at what they would sell for after the cut | Using your own cloth is not free, but it is not worth the full buying price either. Three more known recipes would pay, but no character owns the materials for even one craft. Look again if one holds a large stock | no, for now |
| 10 | Include the auction deposit | It is lost each time goods expire. Recorded from our own posts, unknown counts as 0 | done |
| 11 | Choose the best use when two crafts need the same scarce material | Today the higher total gain wins, not the higher gain per unit of the scarce material. Replay: never cut a plan short, and ranking this way gained less | no |
| 12 | Average yield for recipes with a variable output | We use the minimum, which is safe but may hide good crafts. The recorded data cannot answer, and little is at stake | no, for now |

## 2. Selling price

| # | Improvement | Why | Status |
|---|---|---|---|
| 13 | Use the lower of today's price and the 25th percentile, with 5+ days of history | Protects against price spikes | done |
| 14 | Never post below cost, ignore a few cheap units, cap lone absurd listings | Protects each post | done |
| 15 | Record the real sale price from the mail | Listings are hopes, sales are facts. The mail already holds the amount. Read as a total, like TradeSkillMaster does. Its records of 23 real stack sales confirm it: 1.01 times the price of single sales | done |
| 16 | Plan on our own sale prices once there are enough | Replaces the estimate with proof, after 10 sales with a known price (a chosen number, not measured) | done |
| 17 | Sell to a vendor when that pays more than the auction after cut and deposit | A guaranteed floor that also limits losses. Replay: of 468 planned goods 24 would have been held, and a vendor paid more for none of them. Same for all 8 plans at today's prices | no |
| 18 | Offer a way out for goods on hold | Held goods lock gold: wait, or sell at the smallest loss, the player decides | done: the message gives the price and the loss, goods sold by hand are no longer waited for |
| 19 | Skip a listing wall just above our cost | Hundreds of units at a thin margin will not sell soon. Scans do not record how many sit at each price | no, for now |
| 20 | Weekday price patterns | Needs months of data, we have 21 scan days | no, for now |

## 3. Quantity and speed of sale

| # | Improvement | Why | Status |
|---|---|---|---|
| 21 | Subtract our own running auctions from the target | Only bags are counted, so a second plan can make the same goods again | done |
| 22 | Cap the target built from past sales, and let old sales fade | It was twice all sales ever, with no limit. Now at most 200, minus what expired, and halved every 14 days (a chosen period, not measured) | done |
| 23 | Use the share that sold (sold against expired) in the expected profit | A 100% margin that sells one time in five is a bad craft | done |
| 24 | Rank by gain per day once sale times are known | Gold that returns tomorrow can be used again. A sale mail gives only a name, so a sale cannot be tied to a post for certain | no, for now |
| 25 | Start small on unproven products, grow after sales | The first batch buys information cheaply | done (2% of listings) |
| 26 | Raise the share of listings above 2% | Looks better in the replay, but listings do not prove demand | no |

## 4. Budget and risk

| # | Improvement | Why | Status |
|---|---|---|---|
| 27 | At most 34% of the budget in one product, 12 products | Limits one bad guess | done |
| 28 | Count gold locked in auctions and mail against exposure to one product | The 34% limit starts again with each new plan | done for bags and auctions. Materials in the mail are left out, since they can serve several products |
| 29 | Group products that share one main material | Five crafts from one cloth are one bet. Replay: matters only with every recipe at 500g | no, until budgets grow |
| 30 | Stop suggesting a product after repeated losses | The skip list is manual today. Replay: when nothing sells, 1 of 10 products is still planned after 2 expired units and none after 5 (50g and 500g), at 2g none after 10 | done by 10, 22 and 23 |
| 31 | Filters on price swings, minimum listings, or quantity divided by swing | Replay: no steady gain in both periods | no |

## 5. Trustworthy data

| # | Improvement | Why | Status |
|---|---|---|---|
| 32 | Count purchases made by hand at the Auction House | Otherwise we suggest buying them again | done |
| 33 | Count every attachment of a purchase mail | Goods could stay "on their way" for ever | done |
| 34 | Ignore a late price answer that belongs to an older request | The game event does not name the item | done |
| 35 | Use materials that are in the bank | Stops needless purchases | done |
| 36 | Ask for a new scan before planning when prices are old | The plan is only as good as the scan. Said when old prices leave the plan empty | done |
| 37 | Re-check the selling price just before buying materials | The market can fall between the scan and the purchase | done |
| 38 | Key sales by item, not by name | Two items can share a name. The mail of a sale gives only the name, so an ID would be a guess with the same mix-up | no |
| 39 | Say so when Auctionator's data has changed shape | A clear message instead of a Lua error, and the current plan is kept | done |

## 6. Finding more profit

| # | Improvement | Why | Status |
|---|---|---|---|
| 40 | Read every profession from the main button | Recipes we never saw cannot be planned | done |
| 41 | Vendor to auction flips | Already planned beside crafts | done |
| 42 | Auction to vendor flips: listings below the vendor's buying price | No market risk, but little to gain: at most 43g on the last scan, 0.12g if only one unit is listed at each price. It also needs a second way to buy | no |
| 43 | Disenchant when the materials sell for more | Auctionator already has a value for it. Results are random. Replay: most gain came from single items of about 50g, and selling the item often paid more | no, for now |
| 44 | Resell underpriced auctions | Ties up gold on a guess about the price. Replay: 21% to 25% of cases lost more than 10% | no |
| 45 | Profitable recipes you could still learn | Shows the payback time of a recipe. Replay: the recipes chosen did not pay back | no |
| 46 | Recipes known by your other characters | Needs mail between characters. Leafborn knows nothing Cloudwing does not | no |

## 7. Smooth use

| # | Improvement | Why | Status |
|---|---|---|---|
| 47 | Progress per material: in bags, in mail, to buy | Shows that every purchase is counted | done |
| 48 | Order the steps to save trips | Materials in the bank are fetched before crafting. Simulated on 240 plans with random stock: 98 had needless visits, now none. Vendors before crafting saved no visit | done |
| 49 | Real profit so far, beside the expected profit | The only number that proves the addon works | done |
| 50 | One line on why a product was chosen, in its tooltip | Trust needs a reason | done |

## 8. Added later

| # | Improvement | Why | Status |
|---|---|---|---|
| 51 | Cancel undercut auctions and post them again | It loses the deposit, and nothing recorded shows that a repost sells more. In 67 replayed cases that still cleared our cost, none beat waiting when both sell equally often. Scans show no sales, so look again once our own do | no, for now |
| 52 | Drop a purchase price the server no longer holds | Confirm could stay on screen after its price had expired | done |
| 53 | Name the nearest vendor and pin him on the map, from QuestieDB | Saves looking him up, also for vendors never visited | done |
| 54 | Keep every profession's recipes when the player switches between them | 105 recipes were lost that way in a real save | done |
| 55 | Leave a recipe on cooldown out of the plan until it is ready | Its materials were bought too early. No recipe of ours has a cooldown today | done |
| 56 | Craft gear to disenchant it | Replay: no craft passed our 20% margin, and any positive average gave 1.7g in total over 11 crafts | no, for now |
| 57 | Buy gear to disenchant it | Replay: lost 2.3g over 272 early deals, gained 10.6g over 262 late ones, and 108 of those lost money | no |
| 58 | Use the prices or the sales history of TradeSkillMaster | Its history changed none of six plans, and it records the same sales as our mail | no |
| 59 | Cap the first batch by TradeSkillMaster's regional sales per day | Shrinks two batches, but lowers the expected profit at 50g and 500g. Compare with our own sales first | no, replaced by the sale rate (146) |
| 60 | Try steadier parts when a craft fails at the usual price | Replay over 17 days: changed one day for Cloudwing, for +0.3g at 50g and -0.3g at 2g | no |
| 61 | Plan on a vendor with few left when the Auction House is dearer | Works in an example, but nothing recorded shows how often it happens. We already buy there when it is cheaper | no, for now |
| 62 | Count finished goods in the bank as stock | Replay: same plans at 2g, 50g and 500g | no, for now |
| 63 | Turn lesser essences into greater ones, or back | Replay over 21 days: no extra craft passed our margin | no |
| 64 | Plan after Auctionator's scan, not during it | It calls the prices fresh as soon as the scan starts | done |
| 65 | Warn when a purchase by hand is above our limit | In Auctionator the limit only filters the search | done |
| 66 | Clear the recipe search once the craft is made | It hid the other recipes | done |
| 67 | One place each for steps, shortages, price limit and vendor places. Keep the planner's retries and second plan | Replay over 17 days with every recipe: without retries 12% less planned profit at 500g, without the second plan 4% less at 50g | done |
| 68 | One lookup for the line that sells an item (`ns.Line`) | Returned goods that are also a part were counted twice, so materials were kept aside. Shown by a failing test | done |
| 69 | Lock the window until every profession was open once, and list them | The player could type and plan, and only a chat line said why nothing happened | done |
| 70 | One row to buy from vendors, one for the Auction House, each with its cost | They are two different trips | done |
| 71 | Let a material cost up to twice its planned price when every product that needs it still earns enough | Minor Mana Potion was planned at 11c with a limit of 12c, and cost 19c in the next scan, so Auctionator showed none | done |
| 72 | Ask for item names that are not loaded, and redraw when they arrive | "item 123456" stayed in the window, and could be searched for in Auctionator | done |
| 73 | Every wait says what it is for and how far it is, and rows show how many of how many | "Crafting..." did not say what, nor how many were left | done |
| 74 | Redraw half a second after a craft or a mail changes the bags | The craft and the bags arrive in separate events, and the list of things to buy was wrong in between | done |
| 75 | Rescan from the window, and say to go to the Auction House when away | The age of the prices was shown without a way to renew them | done |
| 76 | The least a product must earn grows with the budget: 0.5%, at most 5% of the best product | It stopped at 10 silver. Replay over 17 days: Cloudwing gains 10% at 50g and more, every recipe about the same. At 10% of the best, 50g planned less than 10g. Without the second limit big budgets had empty plans | done |
| 77 | List recipes worth learning: skill high enough, and the next plan repays the cost. Data from the game, QuestieDB and Auctionator only | Cloudwing today: Barbaric Bracers, about 0.20g from a vendor, adds 0.70g to the plan. Six cheap ones are sold to the Alliance only, and do not repay their Auction House price | done |
| 78 | More than 12 products in a plan | Today's prices: 16 products add 0.28g at 10g and 0.09g at 50g, for up to four more products to craft and post | no |

## How we know it works

1. Replay every pricing rule on recorded scans, with early and late days compared separately.
2. One failing test before each fix.
3. Compare planned profit with real profit from the mail. Until that exists, every profit shown is an estimate.

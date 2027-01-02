# One Button Gold Forever

[![CI](https://github.com/joachimBrindeau/OneButtonGold/actions/workflows/ci.yml/badge.svg)](https://github.com/joachimBrindeau/OneButtonGold/actions/workflows/ci.yml)

**A gold-making addon for WoW Forever that plans your crafting professions and Auction House trades.**

Say how much gold you want to invest, and One Button Gold plans what to buy, craft and sell. Then one button takes you through it,
step by step.

[Install](#install-the-addon) | [Your first plan](#your-first-plan) | [Questions](https://github.com/joachimBrindeau/OneButtonGold/discussions) | [Report a bug](https://github.com/joachimBrindeau/OneButtonGold/issues/new/choose)

![The One Button Gold window: what to buy, craft and post, with the next step on the button at the bottom](docs/window.jpg)

The button always shows the next step. A plan could go like this:

```text
Go to the Auction House to buy
Buy 40 Linen Cloth, 1g 20s
Confirm 40 Linen Cloth, 1g 20s
Collect your purchases at a mailbox
Craft 20 Bolt of Linen Cloth
Go to the Auction House to post
Post 20 Bolt of Linen Cloth at 9s 50c
```

> [!NOTE]
> There is no release yet. The addon is tested in a simulated game, and
> [the checks in the real one](https://github.com/joachimBrindeau/OneButtonGold/issues/14) are still open. Start with a low limit.

## Install the addon

1. [Download One Button Gold](https://github.com/joachimBrindeau/OneButtonGold/archive/refs/heads/main.zip) and unzip it.
2. Rename the folder `OneButtonGold-main` to `OneButtonGold`, and move it to `World of Warcraft/_forever_/Interface/AddOns`.
3. Restart the game.

## Your first plan

1. Click the coin at the minimap, or type `/gold`, to open the window. Drag the coin to move it.
2. Follow the "Set up" list: open each of your crafting professions once, then scan prices at the Auction House. It also names the optional addons you miss and what each adds. You can plan without them, and they stay listed under "Set up more addons".
3. The first plan follows by itself, and so does every next one. At the Auction House, nothing is spent before you click. Profits are invested again. The gear is always available, even before your first plan, if you want to limit the gold at work.
4. Choose a profile at the top left of the window to switch right away: the old plan is cleared and a new one follows. Goods waiting to be posted stay. With Leveler or Learner, choose the profession in the menu beside it. You can also choose it in the gear's settings and save it with your other changes:
   - Earner: the most gold per hour, for as long as you play. A plan can take minutes or hours.
   - Crafter: more AFK. Crafting time does not count, so it plans long crafts that run while you are away from the keyboard.
   - Leveler: only levels your professions, all of them or the one you choose beside the profile or in settings. Every craft it plans gives skill, the hardest recipes first. It adds green recipes only when the plan then gives more skill, or as much skill and more gold. It loses no gold for a point until you set an allowed loss there. When a profession needs a higher loss to level, the list tells how much. How often a yellow or green recipe gives a point is an estimate. The button also leads to the next rank when that allows more skill.
   - Learner: leads to every recipe of the profession you choose beside the profile or in settings. It makes no new plans for gold and does not raise your skill. See "Every recipe of a profession".
   - Cleaner: sells what is in your bags and bank for the most gold. It crafts your goods first when that pays more, and buys missing materials for it, then uses the Auction House or a vendor, whichever brings more. Quest items, equipment sets, crafting tools, soulbound goods that are not grey, and goods without a known price stay. Right-click a row and choose "Never suggest" for what you want to keep, such as potions.
5. Keep clicking the button. You can also set a key for it: click the gear, or use the game's options, under Keybindings, AddOns.
   When the next stop is someone close enough to target, the click also targets and pings them (needs Questie, and pings on in the game's options). Your group sees the ping too.

A product needs five days of prices before it can join a plan, so visit the Auction House once a day until then.

## Settings

Click the gear in the main window to open settings, whichever profile you use.

- **General:** Choose a profile, set the key for the next step (the mouse wheel works too, such as Ctrl and scroll down), show or hide the minimap button, choose whether to offer to cancel undercut auctions that are worth your time, and set the most gold to have at work. Leave the limit empty for automatic budgeting. "Never suggested" lists what you refused for good: untick what you want to be suggested again.
- **Leveler:** Choose one profession or all of them, and set the most gold to lose for a skill point.
- **Learner:** Choose the profession whose recipes you want to collect.
- **Cleaner:** Choose whether it may sell from your bags, your bank or both.

Changes in the settings window take effect together when you click **Save**. **Cancel**, Escape or closing the window discards them. **Refresh plan** in that window also saves them and asks for a new plan even if you have already begun one. Changing the profile, or changing the profession while using Leveler, also refreshes the plan. If prices are too old, the new plan waits for your next Auction House visit.

The refresh icon beside the gear makes a new plan at any time. Away from the Auction House, a plan you have begun is not replaced by itself while it has work left. When something important changes, such as a recipe you learned or much lower prices, the first row of the window says so, and a click on it refreshes the plan.

## How it picks crafts and Auction House trades

- It picks what earns the most gold per hour, without a limit on how long a plan takes, and only products that still profit when their materials cost 10% more. Leveler only plans crafts that give skill, also within the loss you accept.
- Without a limit, a plan spends up to half of the gold you carry. With Leveler it can spend most of a small purse, up to 1 gold. With a limit, it spends at most what your materials and unsold goods leave of it.
- It puts about a third of what a plan may spend into one product at most.
- It checks prices again before the first purchase, and drops or shrinks what no longer pays.
- Every material has a price limit. At the Auction House, you click to buy and click again to confirm the final price.
- It does not post goods below what they cost you, less the loss you accept for skill. They wait, and the window says how much you would lose.
- It finishes crafts you paid the materials for, unless selling the materials brings more or the price no longer covers their cost. What is left over is posted when it sells for more than it cost, or sold at the next vendor you visit when he pays more than the Auction House. The rest is listed under "Keep", with what it is kept for (a future sale, a future craft, a tool, or your own use) and the reason.
- The more of a product it offers at once, the smaller the part it expects to sell. What sold well before gets no larger batch than something new, so it spreads over more products.

These are estimates from listings and from your own sales, so goods can still stay unsold.

Some things happen without a click:

- Opening the Auction House scans prices when they are old, then makes a new plan once your goods are posted. A plan you began stays while only vendor goods are left to buy.
- When a plan is done, or prices or stock changed before the first purchase, a new plan is made.
- Opening a vendor buys what your plan needs there, and the recipes and bags it led you to him for, within the price limits. What costs more than gold waits for your click.
- Opening your bank takes out what your plan needs, in whole stacks, and recipes and bags worth getting.
- Opening a mailbox collects your auction mail.

## Every recipe of a profession

The Learner profile compares every known way to get each recipe you miss: vendors, trainers, the Auction House, quests and creatures. It takes the cheapest way, then the quickest, and joins them into one route.

- Recipes you can surely get come first, then hunts with a known drop chance, then those nobody can estimate. A chance counted on fewer than 20 looted bodies is shown, but not trusted.
- Held currency goes first to the recipes that bring the most value per point. When a known delivery can make up the difference, the route counts its gold and time.
- "Not yet" lists what a recipe still needs, the closest first: skill, level, standing, a quest, an event, currency or gold. It joins the route once you have it.
- "No known source" lists the rest, with the game's own text when there is one.
- Recipes at a vendor are bought when you open him, at the real price. At a trainer, at the Auction House or for a special currency, each takes a click. So does learning one from your bags.

It is a good route, not a proven shortest one. Times are estimates, and it leads to the quest giver or creature, not through a dungeon.

## Currency, standing and deliveries

With AllTheThings and QuestieDB available, the addon can find known deliveries that earn the currency or standing a recipe needs. It can also plan a tradable vendor good when selling it pays after the cost and time of earning its currency. Held currency goes first to what brings the most per point. Purchases for currency always take their own click, and the merchant's current offer must match the planned price.

When a known recipe is cheaper than buying a delivery item, the main button guides you to get the reagents and craft it, one cast per click. The addon keeps the required goods aside for the delivery and remembers what you already crafted if you reload.

## Your plan, your choice

- The arrow beside the main button skips the step it shows and goes on with the next one. What you skip can come back with the next plan.
- Hover over a product and click its gear to skip it this time, or to never suggest it again. The settings list what you refused, to allow it again.
- The main button's tooltip tells the best plan found so far while a plan is being made.
- The log shows what was bought, crafted, posted and sold, and on top what the plan costs, should earn and should earn an hour, or the skill it should give with Leveler. The bar under it shows what you really earned and the gold at work. Its tooltip tells the gold in your bags, your mailbox and your auctions, and what sold but is not delivered yet. The log also says what a plan left out, and what it lacked: "No tool" or, for an enchant, "No item".
- The first column of a section says what each line is: who sells what you buy, what you fetch it for (a craft, a delivery, to post), what you keep it for, or where a recipe comes from (a vendor, a trainer, the Auction House, a quest, a drop), also on the Learner's route.
- "Buy" lists all there is to buy: who sells it, how many are left to buy, and what they cost together at the end of the line, in gold or in the currency the vendor takes. Hover over a line for what you already have.
- "Worth getting" lists recipes from vendors, the Auction House, trainers and creatures with a known drop chance that should pay for themselves within ten plans, and a larger bag when the trips it saves do. Leveler counts the skill they give too. "Worth more skill" lists those you could learn at a higher skill, except for Leveler and Learner. A recipe can still be worth getting if a known delivery can earn its currency or standing. At its end, "Worth getting" also lists those to farm, which the plan cannot price for a trip, such as a quest, an unknown drop chance, or an unvisited vendor. The next rank of a profession is there too when only a quest teaches it, or a book from a vendor you did not visit yet. A trainer inside a dungeon is marked at its entrance. It tells what each needs, without the time that takes, and the main button never leads there. Where a recipe item is sold or drops needs Questie or AllTheThings, unless it is at the Auction House or you saw its vendor. Trainers are known once you visited them, or before that with Questie and AllTheThings. Only a visit tells their price. The main button leads you to those worth the trip, before the rest of your plan when one is worth more than all of it, and buys or learns each, with a click where one is needed. Your next plan uses them.

## Works with Questie, AllTheThings, ForeverDB, TomTom and TradeSkillMaster

All of these are optional:

| Addon | What it adds |
|---|---|
| [Questie](https://github.com/Questie/Questie) | The way to vendors, mailboxes and auctioneers, and recipes worth learning |
| [AllTheThings](https://github.com/ATTWoWAddon/AllTheThings) | Which trainers teach a recipe, before you visit them, and the next rank of each profession. For Learner also vendors, quests, creatures and special costs |
| [ForeverDB](https://www.curseforge.com/wow/addons/forever-db) | Drop chances, so that a recipe from a creature counts with the time its kills take, and how many a vendor has, so that a plan can buy more than one of his goods before your first visit. It loads when a plan is made, and takes about 100 MB of memory |
| TomTom | An arrow to the next stop |
| [TradeSkillMaster](https://tradeskillmaster.com) with its desktop app | How well goods sell in your region |
| Polestar or Shortest Path Forever | Better travel times, so far trips are only planned when they pay. It also leads you to the next stop by its own route. With both, Shortest Path Forever does |

## Good to know

- It is not a bot. You do the walking, and every Auction House purchase, batch of crafts, post and cancelled auction starts with your click.
- It does nothing at the neutral Auction House, which has its own prices and a bigger cut.
- Plans, the log and earnings are kept for each character.

## Help and development

- Questions: ask in [Discussions](https://github.com/joachimBrindeau/OneButtonGold/discussions).
- Bugs and ideas: [open an issue](https://github.com/joachimBrindeau/OneButtonGold/issues/new/choose). For an error, add the text that
  BugSack shows.
- New versions: click Watch, Custom, Releases at the top of this page.

To work on the code, start with [CONTRIBUTING.md](.github/CONTRIBUTING.md).

## License

All rights reserved. You may install and use the addon, but not reuse its code. See [LICENSE](LICENSE).

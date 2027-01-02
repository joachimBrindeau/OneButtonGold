---
status: accepted
---

# Every profile plans with the same exchanges

Planning has one idea in four forms: what can be made or resold (`Opportunities`), what can be learned (`Lessons`, `Ways`), what a route visits (`Route`), and what a delivery takes and gives (`Exchanges`, #20). Each has its own fields, its own way to find the cheapest source, and its own path to the button. So each new feature is built several times, and a profile can miss what another one knows. We decided that everything a character can do is an **exchange**, in the record form of #20, and that a profile only says what has **worth** and what is a **goal**. The words are in `GLOSSARY.md`.

## What follows

- **One record.** Crafting, resale, learning, ranks, bags, hunts and deliveries have the same fields: takes, gives, place, time, gates, limits. A new kind of activity adds records, not a branch.
- **One cost to earn.** The cheapest way to a material, to a currency and to a recipe is the same question, with one answer inside a plan.
- **One rule for lessons.** A lasting balance is worth what the plan gains with it, less the plan without it. Recipes, ranks and bags stop being three cases.
- **One set of commitments.** A balance used by a craft, a delivery or a lesson is taken once, from the same place.
- **No question about the profile** outside its settings. Learner stops being a separate path: it has goals where the others have worth.
- **What protects gold is in no profile and in no record**: price limits, the budget, the cost floor and the clicks stay where they are.

## Considered options

- **One solver for everything.** Refused. Making the most of gold and reaching a goal at the least cost are different questions: a recipe that never repays must still be on Learner's route. Both read the same exchanges and the same costs, and only the choice differs.
- **A finite worth for each recipe in Learner**, so that it needs no goals. Refused: any number would drop the dearest recipes.
- **Keep the forms and share helpers.** Refused: that is today's state, and each feature still has to be joined to each form.

## Order

Each step could be released alone. Steps 1 to 4 are in use, and so are the shared commitments of step 5. Its one search for the cost to earn is left out until a material has an offer that needs it: see there. Steps 1, 2 and 4 had to give the same plans as before on recorded scans. Steps 3 and 5 change decisions on purpose, so they are replayed and compared first. `tests/Rounds/Decisions.lua` prints what to compare.

0. #20 is merged. It owns the record form, and changes the same planner files.
1. Crafts and resales become exchange records. `kind` is no longer asked. #20 adds a third one, `exchange`, with its own cost, time and limit of one inside the planner: these go into the record too.
2. Recipes and bags go through the one rule for lessons.
3. Ranks do too, but not by today's plan alone. A trial on a recorded scan, at and just below each cap, did that: 16 ranks were offered instead of 144, and none at a cap without an accepted loss, so Leveler would stop there. A rank also opens recipes that are not known yet. So it keeps counting for the points it makes possible until a lesson can count what it opens. A second trial valued a rank by the best recipe it opens, less what learning that recipe takes. It offered 43, and none for a profession that was read at its cap: the saved recipes of such a profession have no skill points, also those that turn grey far above the cap. A third trial counts a recipe without saved points as giving one point when it turns grey above the cap. It offered 94, at least one in each of the 36 cases, and the same with the newer Leveler rule. Most ranks it leaves out are at an accepted loss of 0. The Enchanting rank above 225 is left out at a loss of 10 silver a point and offered at 50 silver, except with only 2 gold: below that no recipe the planner is offered gives a point there. That is the rule in use. Recipes the player has to farm do not count for it, as nobody knows what they take. When a rank is left out only for the accepted loss, the plan list tells the loss that would open it.
4. Learner becomes a goal: each way on its route says so, and what handles a lesson asks the lesson, not the profile. The questions that stay are the choice itself: a plan for gold or a route, whether it needs prices, and the order of the steps. Learner looks at new mail before its lessons and the others after, so one order for all would change decisions.
5. Materials, currencies and recipes share one cost to earn, and one set of commitments. The planner's search for a material does not ask what a balance could pay for it, and that waits for a case. Of the 387 materials in the recipes and lessons of two characters, AllTheThings' data for this game sells none for a currency or for other items, and none comes out of an item that is used. Item rewards of quests are not read, so they were not counted. Joining the two searches today would cost time in each plan and change none. Do it when a material has such an offer. The commitments do not depend on this. One double use was found and closed: a craft could take the goods that a resale in the same plan needs to earn its price. The planner now takes them out of the stock, and a resale chosen after the craft pays for them again. Then `ns.KeptAside` holds them from the plan on, not only once the delivery starts. Currencies are still shared out by `ShareBalances`.

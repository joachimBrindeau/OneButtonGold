# Spec: the log window

Status: approved and built on 27 December 2026, items 144 and 145. Tested in the simulated game only.

## Problem Statement

Next Gold buys, crafts, posts and collects for me, but I cannot look back at what it did. Messages scroll away in the
chat, "Changed since planning" disappears with the next plan, and Earned is one number without the sales behind it.

## Solution

A small log icon next to the button that drops the plan. A click opens a native window beside Next Gold with one short row
per thing that really happened, newest first: the time, what happened, and the money it moved. Another click closes it.

## User Stories

1. As a player, I want a log icon next to the reset icon, so that I find the log where I manage the plan.
2. As a player, I want the icon there without a plan too, so that I can look back after dropping one.
3. As a player, I want a tooltip on the icon, so that I know what it opens.
4. As a player, I want the same icon to close the log, so that I need no other control.
5. As a player, I want the log beside the main window, so that I can read both.
6. As a player, I want the log to move and close with the main window, so that it never floats alone.
7. As a player, I want the newest row on top, so that I see at once what just happened.
8. As a player, I want one row per fact, so that each line can be read by itself.
9. As a player, I want rows grouped under their day, so that I can find yesterday's sales.
10. As a player, I want times in the 12 or 24 hour style of my game clock, so that it looks native.
11. As a player, I want each vendor purchase with quantity and cost, so that I know where the gold went.
12. As a player, I want each Auction House purchase with quantity and cost, so that I can check the price.
13. As a player, I want a purchase that failed to be logged, so that I know no goods are coming.
14. As a player, I want a hundred crafts in a row to be one row with the total, so that the log stays short.
15. As a player, I want each auction posted with quantity and price for one, so that I can follow what is on sale.
16. As a player, I want each sale with quantity and the money received, so that I see what Earned is made of.
17. As a player, I want expired and cancelled auctions logged, so that I know what came back.
18. As a player, I want each new plan with its spend and expected profit, so that I can compare it with the result.
19. As a player, I want goods taken off the plan logged with the reason, so that a smaller plan is never a mystery.
20. As a player, I want goods on hold logged with the reason, so that I know why they are not posted.
21. As a player, I want item icons and quality colors, so that rows look like the rest of the window.
22. As a player, I want the item tooltip on a row, so that I can check what it is.
23. As a player, I want to link the item in chat with the usual modified click, so that it works as elsewhere.
24. As a player, I want the log to survive a /reload and a logout, so that history is not lost.
25. As a player, I want each character to have its own log, so that it matches that character's plan and Earned.
26. As a player, I want old rows to go by themselves, so that I never have to clean up.
27. As a player, I want an empty log to say "Nothing happened yet", so that it is never an empty window.
28. As a player, I want the log to update while open without losing my scroll position, so that I can keep reading.
29. As a player, I want the log to cost nothing while closed, so that the addon stays light.
30. As a player, I want no clicks, price checks or map marks in the log, so that only real events are there.

## Implementation Decisions

### Decided by the user
- A separate log window, opened by a log icon next to the button that drops the plan. Very native, atomic, clean, concrete.

### Verified in the code
- The reset icon sits at the right end of the money line and is hidden when the plan has no lines.
- Chat messages all go through one function. Plan changes go through another, which also stores them in the plan, so a new
  plan loses them.
- Vendor purchases, posts and crafts are each confirmed in one place, by goods entering or leaving the bags or by a
  successful cast. Collected sales, expired and cancelled auctions are all applied in one place, once the mail is taken.
- An Auction House quote holds its total only until it is confirmed: the confirmation replaces it without the total.
- A sale mail gives the item name, not its ID.
- The game's clock formatter follows the player's 12 or 24 hour setting, and the client has a short date formatter.

### Agreed in the interview
- **Rows:** real events and decisions about Next Gold's own goods only. Not logged: clicks, price checks, skipped items,
  dropped plans. Repeats add up in one row until something else happens. Posts at another price stay separate.
- **Sales** show the money received, the tooltip shows the profit. Each day's header shows what that day earned.
- **Mail** collected by hand or by another addon counts too, in the log and in Earned, when it leaves the open mailbox.
- **Chat** keeps only what needs the player right away or answers a click. The rest goes to the log.
- **Purchases** are logged when confirmed. One that fails gets its own row. By hand too, without an amount when unknown.
- **Window:** a child of the main one, at its right and as high, or at its left when the screen ends there. It moves and
  closes with it, and always starts closed. A row shows the item tooltip and can be linked in chat, nothing more.
- **Sections:** each day opens and closes like the steps of the main window, and starts open. Above them All time, closed at
  first, has Earned (no longer in the main window), the cost of goods in auctions or mail, and for each product how many sold
  and the real profit, best first. These totals are kept for good.
- **How long:** 14 days per character, trimmed at login, no clear button.
- **Look:** the background of Blizzard's Transfer Log and its centered message when empty. The icon is a
  flat gold note, like the icons beside it. Day names,
  short dates and the 12 or 24 hour clock come from the game.

## Testing Decisions

- One seam: the existing simulated game. Tests drive the addon through game events and the main button, then read the rows of
  the log window. They do not read the stored list, except to check trimming.
- Prior art: the step tests for buying, posting, mail and reloads, and the window tests for icons, tooltips and rows.
- Cases: each kind once, with quantity and amount. A post the game refuses adds no row. A purchase that fails after
  confirmation. A purchase whose answer is lost. A mail that is not taken adds no row. Crafts in a row merge, and another item
  between them starts a new row. A sale of an unknown item. A new day. A /reload. Trimming. An empty log. Icon shown without a
  plan. Log closed with the main window. No list built while the log is closed.
- Every existing check must stay green, and plans must stay the same.
- In the real game: icon, position on both sides, smallest window size, scrolling, and clock style.

## Out of Scope

- Filters, search, export, statistics, charts, and a button to clear the log.
- An account-wide log, or one for goods that are not Next Gold's.
- Technical errors and debug output.
- Undoing or repeating an action from the log.
- Filling the log with what happened before it exists.

## Further Notes

- The main window once stayed empty because a refused `SetPoint` stopped its setup. The log must be created after the main
  window is complete, and only ever attached to it, never the other way round.
- No open work by others: the working tree was clean when this was written.

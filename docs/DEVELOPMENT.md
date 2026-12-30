# Development

Folders, modules and rules are in [ARCHITECTURE.md](ARCHITECTURE.md).

## Set up

```sh
brew install luacheck lefthook
lefthook install
ln -s "$PWD" "/Applications/World of Warcraft/_forever_/Interface/AddOns/OneButtonGold"
```

The game runs Lua 5.1. Homebrew no longer has it: build it from [lua.org](https://www.lua.org/ftp/lua-5.1.5.tar.gz) and put it on
your path as `lua5.1`.

## Check

```sh
lua5.1 tests/run.lua  # the tests, against a simulated game
luacheck .            # lint
```

Both run before each commit and in CI.

- `ONEBUTTONGOLD_RUNS=4000 lua5.1 tests/run.lua` plays more random rounds than the usual 150. Do so after changing how goods or gold are counted.
- `/reload` in game loads your changes. Restart the game after adding or moving a file.
- `/gold times` tells how long clicks took until the next step could be clicked, for each kind of step: the typical one and the slowest,
  split into our own code, the game's answer and the Auction House throttle. `/reload` starts again. Compare a round before and after a change.
  It tells the same for work in the background, such as making a plan: working, loading (waiting for the game's data) and waiting for
  the next frame, with the longest part in one frame. Then how long the game took to answer each kind of request (price, quote,
  purchase, post, cancel, count, vendor), also those made by hand, how many were on their way at once, and what got no answer. Last come the time per frame, slow frames and memory, as the game measured them.
- BugSack and BugGrabber show the errors.
- A new game function must be added to `.luacheckrc`.

### Replay Auction House visits

Run `lua5.1 tests/run.lua FOLDER` with `ctx.tsv` and `history.tsv` in that folder. This takes eight
visits at the same recorded prices. To compare early and late visits, use `scans.tsv` in place of
`history.tsv`: one row per item per scan, with day, item ID, low price in copper and listed quantity,
separated by tabs and sorted by day. Price history for a visit uses only scans up to that visit.
The order of prices in `history.tsv` is not used as a date order. The old planner is read from git
commit `93fe585` into a temporary folder. No replay runs without a folder.

Both runs start with 100g and empty bags, use known recipes, finish half of each remaining batch
(rounded up) between visits and assume half of posted stock sells at its posted price between visits.
The sales are expected receipts, not observed sales. The replay has no daily sales data, so it uses
listing counts, not the five-day or two-day sales rule. It does not measure sale speed or gold per hour.
It also compares both runs with the same 15g limit. A separate 50g limit check assumes nothing sells.
Gold at work and stock left are counted at the price paid. Trips, deposits, and live price checks
are not simulated.

### Compare the decisions of two versions

A change that should keep every plan must print the same decisions as before. `tests/Rounds/Decisions.lua`
prints the plan, the recipes to learn, the route and the first step from your own saved variables, for each
profile at several budgets and skills. One run takes 4 to 9 minutes.

```sh
lua5.1 tests/Rounds/Decisions.lua ACCOUNT_FILE CHARACTER_FILE
```

`ACCOUNT_FILE` and `CHARACTER_FILE` are the two `OneButtonGold.lua` files under `WTF/Account`. Set
`ONEBUTTONGOLD_DIR` to the folder of the other version, run it again and compare both outputs with `diff`.
The skill a recipe item needs is not saved, so the script derives one from the recipe. Do not read its
output as advice.

## Release

```sh
git tag -a v0.1.0 -m v0.1.0 && git push origin v0.1.0
```

This tests, packages and publishes a GitHub release. For CurseForge and Wago, add `X-Curse-Project-ID` and `X-Wago-ID` to
`OneButtonGold.toc`, and the secrets `CF_API_TOKEN` and `WAGO_API_TOKEN` to the repository.

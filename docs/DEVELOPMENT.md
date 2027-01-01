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

To use Blizzard's recorded listings instead of either TSV price file, keep `ctx.tsv` in `FOLDER` and run:

```sh
lua5.1 tests/run.lua FOLDER ~/.local/share/onebuttongold/snapshots/eu/113
```

The folder must contain one Auction House. Each complete pair of auction and commodity files is a visit.
It gives the lowest unit price and total offered quantity, excluding bid-only listings. A replay rule can
ask `price:listedUpTo(copper)` for the quantity at or below a unit price. Neither TSV input has that detail.
The planner's history counts the lowest price so far on each observed UTC day, up to 21 days, not one day
per hour. The replay compares early and late days separately. It reports incomplete or missed hours and
starts a fresh comparison after each gap instead of simulating purchases or sales through it. A single day
can check the input but cannot meet the planner's five-day history requirement.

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

### Record Auction House snapshots

Blizzard publishes every listing of each Auction House once an hour, and only the newest hour. `tools/snapshots.py` saves them,
for replays and for figures of what sells (#46).

```sh
python3 tools/snapshots.py match eu ACCOUNT_FILE "PvP Horde"  # which house is this market: the one whose prices fit our own scan
python3 tools/snapshots.py record eu 113                      # saves the newest snapshot, once
python3 tools/snapshots.py list eu 113                        # what is saved, and which hours were missed
python3 -m unittest discover -s tools                         # its tests
```

- It needs a client of [Blizzard's API](https://develop.battle.net). Put `BNET_CLIENT_ID=...` and `BNET_CLIENT_SECRET=...` in
  `~/.config/battlenet/onebuttongold.env`, readable only by you. Never in this folder.
- Snapshots go to `~/.local/share/onebuttongold/snapshots/REGION/HOUSE/`: one gzipped file for item auctions and one for commodities,
  named by the time Blizzard published them. That is about 3.5 MB an hour for one house. Those older than 30 days are deleted at each run,
  as Blizzard's terms ask. Never copy them into this folder or pass them on.
- Start `record` twice an hour from your scheduler, such as launchd or cron. A run that finds nothing new downloads nothing.
  An hour that no run caught is lost, and `list` shows it.

### Check what snapshots can tell about sales

Snapshots have no sales: a listing that is gone was sold, cancelled or ran out. `tools/sales.py` tries simple rules that tell
these apart on our own auctions, and prints how often each is wrong, with exact 95% limits (#48). No rule held up so far, so
nothing uses one. Run it again when more days are saved.

```sh
python3 tools/sales.py AUCTIONS_FILE eu 113
```

- `AUCTIONS_FILE` is a Lua file that sets `LiveBugAuctions`, written by a development addon that is not in this folder:
  `{ [auctionID] = { id = itemID, seen = T, sold = T, cancel = T, expired = T } }`. `seen` is when our own list last had the auction,
  `cancel` when a cancel was asked for, and the others when that end was noticed. All but `id` and `seen` can be missing.
- Goods in bulk can leave the snapshots while they are still on sale, most often after a part was sold. The check counts those as `on sale`.
- Our cancels are made by this addon, which takes back only what was undercut. Errors on them say little about how other sellers cancel.

### Bring the prices of the hour into the running game

`tools/link.py` answers the addon while the game runs ([ADR 0002](adr/0002-a-program-beside-the-game-answers-without-a-reload.md)).
Its first answer is the newest saved snapshot: the addon then has prices at most an hour old without a visit to the Auction House,
and plans with them. Each new hour follows by itself. Purchases still check the live price.

```sh
python3 tools/link.py install       # once, while the game is closed: 200 small addons that load on demand
python3 tools/link.py serve eu 113 "PvP Horde"  # while you play: your region and house, and its market as `match` found it
```

- Without the program, or before `install`, the addon asks nothing and works as before. The program may start before or after the game.
- To have it always there, let your scheduler keep `serve` running, such as a launchd agent with `KeepAlive`.
- One answer uses one slot until the next `/reload`. The game's log grows by about 136 KB for each question until the game restarts.
- Measured on macOS only.

### Build the data file

`src/Data/Published.lua` holds what Blizzard's Game Data API says: IDs and numbers only, as the game gives the names itself. Each release
builds it, and it is not kept in git, because Blizzard's terms allow no data older than 30 days. Build it once by hand to run the addon
from this folder, and again after a game patch:

```sh
python3 tools/data.py eu  # writes src/Data/Published.lua, with the same client as the snapshots
```

The tests do not need it. They load `tests/Game/Published.lua`, which `tools/test_data.py` builds again from saved answers and compares.
When a table is added to the file, add its saved answers there and copy what the build prints into `tests/Game/Published.lua`.

## Release

```sh
git tag -a v0.1.0 -m v0.1.0 && git push origin v0.1.0
```

This tests, builds the data file, packages and publishes a GitHub release. The data file needs the repository secrets `BNET_CLIENT_ID`
and `BNET_CLIENT_SECRET`: without them, or when a call to Blizzard fails, the release stops.

The same workflow runs each day. When the data of the newest release is four weeks old, or from another build of the game, it builds
that release again with new data: the same code, under a tag with the day added, such as `v0.1.0-20270129`. Only a tag of yours
releases new code. If that run fails after it pushed its tag, delete the tag and start the workflow by hand.

For CurseForge and Wago, add `X-Curse-Project-ID` and `X-Wago-ID` to
`OneButtonGold.toc`, and the secrets `CF_API_TOKEN` and `WAGO_API_TOKEN` to the repository.

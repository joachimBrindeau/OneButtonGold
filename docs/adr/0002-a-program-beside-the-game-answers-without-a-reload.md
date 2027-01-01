---
status: accepted
---

# A program beside the game answers the addon without a reload

An addon cannot ask the web, read a file or talk to another program. Until now the only exchange we counted on was the saved variables, written and read at a login or a `/reload`. So a program beside the game (#52) could bring figures that are as old as the session, and it could never answer a question about the bags, the gold or the skills as they are now: that takes one reload to tell it and a second one to hear the answer. We decided to try a link that needs neither, made only of documented calls, and to build on it only once it is measured on this client.

## The link

- **The game asks through its log.** `C_Log.LogMessage` writes a line to `Logs/General.log`, and the program reads that file. This is measured here: the development addon that reports errors has worked this way since December. The game keeps its last lines in memory, so a message is followed by about 136 KB of filler to reach the disk.
- **The program answers through a load-on-demand addon.** It rewrites the one Lua file of a small addon marked `LoadOnDemand`, and our addon calls `C_AddOns.LoadAddOn` on it. The game reads the file from disk at that call, not at login. Measured on this client on macOS on 1 January 2027: six slots, each rewritten after the game started and loaded 1, 2, 3, 5 and 8 seconds after the question, all gave the new content.
- **A sound file tells that the answer is ready.** `PlaySoundFile` returns whether a file would play, so the addon can ask about a file without loading anything. Measured on macOS the same day: all six were lowered when the session began, and each was heard 0.1 to 0.2 seconds after the question. A slot loaded on its signal gave the new content after 0.2 seconds.

## What it is bound by

- **A slot answers once.** A load-on-demand addon loads once in a session (measured: a second load in the same session says it loaded and reads nothing), so the program keeps a bank of them, and a `/reload` gives them all back. The reported bank is 200.
- **Only what was on disk when the game started exists.** The slots and the sound files are created while the game is closed. The addon package cannot bring them: the program installs them.
- **A load that comes too early is lost**, so the addon loads a slot only on its signal. A signal can be used again: measured on macOS, six signals that were heard read as lowered once their files were moved away, and were heard again when put back. On Windows it is reported that a signal stays heard until the game restarts.
- **The log grows** by the filler of each message until the game restarts.
- **Blizzard has not said that this is allowed.** It reads no memory, injects nothing and presses no key, and each call is documented. That is not a permission.

## What it is for

The planner files never ask the game (`tests/Base/Structure.lua` checks it), so the program can run the same files. There is still one logic, run in two places.

- **With the link**, the addon tells what it holds and the program answers with what is too slow for a frame: the worth of every recipe and product, and the time between places by a route finder that is not limited to 5 ms of a frame. Choosing places by that time inside the game took a plan from 8 to 17 seconds to 213.
- **Without the link**, the game plans as it does today. The rules allow no second way to the same answer, so what only the program can tell counts as unknown, as #52 proposes for market figures.
- **What protects gold stays in the game**: live price checks, the price limits, the cost floor and the two clicks of a purchase. The program never buys and never presses a key.

## Considered options

- **Two reloads.** It works today and needs nothing new. Refused as the only way: a plan changes after each purchase and sale, and two loading screens for each is worse than planning in the game.
- **The clipboard**, pasted into a hidden box. Refused: the program must press the paste key, which is automated input.
- **A strip of pixels that the program reads from the screen.** It works on this client, but it needs the right to record the screen and a strip that stays visible. The log tells the same with neither.
- **Bytes in the widths of a font's letters.** It works on this client, at about 476 bytes every five seconds. Too slow for a plan.

## What a third run measured

After a `/reload`, on the same client on macOS, the same day:

- **A slot loads again after a `/reload`**: all six gave the new content, and all six signals were lowered and heard again.
- **A large answer loads fast**: 100 KB in 0.6 ms, 500 KB in 1.8 ms, 1 MB in 3.4 ms and 2 MB in 8.1 ms.
- **The log takes a large question at once**: 100 lines of 800 bytes were written in 1.2 ms, and all 100 reached the program.

## Order

1. **Measure the link on this client.** A development addon and a script, outside this repository, ask and answer six times with waits from 1 to 8 seconds, and once on the signal. It tells for each whether the game read the new file, and whether the signal was heard. Nothing in the addon changes.
2. **Decide from that.** If the game reads the new file: the size of the bank, how long to wait, and whether the signal can be used on macOS. If it does not: this record is refused, and the program of #52 stays limited to what a login reads.
3. **One question and one answer in the addon**, in a file of `src/Base/` that alone knows the link, as `Addons/` alone knows another addon. The first use is the one measured to earn the most.
4. **The program runs the planner files** on what the addon told it, and #52's installer creates the bank.

## Decided

The three runs answered every question of step 1, so the record is accepted.

- **The bank has 200 slots.** `tools/link.py install` creates them, each with its own sound file.
- **The addon loads a slot only on its sound**, and looks once a second. At a login the program takes every sound file away when it hears the addon, so one of an earlier session tells nothing.
- **`src/Base/Link.lua` alone knows the link.** Without the slots it tells nothing, and nothing in the addon waits for an answer.
- **The first answer is the prices of the hour**, from the snapshots of `tools/snapshots.py`: they go through the same two calls as our own scan, so nothing else changes. They let a plan start at login instead of after a visit and a scan. What they earn is for #51 to measure.
- **The program can start late, or again.** It puts every sound file back when it starts. The addon then finds an answer that is not for its session, and says hello again with the slot that is next.
- **The whole plan stays in the game.** Refused: what a plan takes is mostly the game's own answers, such as cast times, deposits, vendor prices and what the bags hold, and a program cannot ask for them. The calculation alone took 1 to 5 seconds, spread over frames.
- **So do travel times.** Refused: the route planners only run in the game. Places are chosen by the straight line and each way is asked once, which keeps a plan within seconds.

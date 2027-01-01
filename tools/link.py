#!/usr/bin/env python3
"""Answers the addon while the game runs, with the prices of the newest saved snapshot. See docs/DEVELOPMENT.md."""
import argparse
import re
import subprocess
import time
from pathlib import Path

import snapshots

GAME = Path("/Applications/World of Warcraft/_forever_")
SLOTS = 200  # answers between two reloads: each slot loads once
APART = 600  # seconds: Blizzard publishes the two kinds of one hour some seconds apart
WAIT = 4  # seconds a game that runs already gets to say hello, when the program starts
MARK = b"[Lua] OBG "
EMPTY = "OneButtonGoldAnswer = nil\n"  # the game warns about a file with nothing in it
TOC = "## Interface: 16001\n## Title: One Button Gold link %d\n## Notes: An answer of the program beside the game.\n## LoadOnDemand: 1\n\nAnswer.lua\n"


def slot(addons, n):
    return addons / ("OneButtonGoldLink%d" % n)


def signal(addons, n, ready):
    """Puts the sound file of a slot back, or takes it away. The addon asks the game whether it is there."""
    here, there = slot(addons, n) / "ready.wav", slot(addons, n) / "ready.off"
    if not ready:
        here, there = there, here
    if there.exists():
        there.replace(here)


def install(addons):
    """Creates the slots. While the game is closed: it only knows the files it starts with."""
    for n in range(1, SLOTS + 1):
        slot(addons, n).mkdir(exist_ok=True)
        (slot(addons, n) / ("OneButtonGoldLink%d.toc" % n)).write_text(TOC % n)
        (slot(addons, n) / "Answer.lua").write_text(EMPTY)
        if not (slot(addons, n) / "ready.off").exists():
            (slot(addons, n) / "ready.wav").touch()


def figures(listings):
    """The lowest price of one of each item, and how many are listed. Those that only take bids are no offer."""
    found = {}
    for listing in listings:
        price = listing.get("unit_price") or listing.get("buyout")
        if price:
            figure = found.setdefault(listing["item"]["id"], [price, 0])
            figure[0], figure[1] = min(figure[0], price), figure[1] + listing.get("quantity", 1)
    return found


def newest(folder):
    """When each kind of the newest snapshot that has both was published. Nothing without one."""
    auctions, commodities = (snapshots.times(folder, kind)[-2:] if folder.is_dir() else [] for kind in snapshots.KINDS)
    return max(((a, c) for a in auctions for c in commodities if abs(a - c) < APART), default=None)


def read(folder, both):
    """The figures of the snapshot whose kinds were published then."""
    packed = [(folder / ("%s-%s.json.gz" % (time.strftime(snapshots.STAMP, time.gmtime(at)), kind))).read_bytes()
              for kind, at in zip(snapshots.KINDS, both)]
    return figures(listing for part in packed for listing in snapshots.listings(part))


class Link:
    def __init__(self, addons, folder, serves):
        self.addons, self.folder, self.serves = addons, folder, serves  # serves: the one market these snapshots are of
        self.session = self.market = None
        self.next, self.sent = 1, 0

    def answer(self, kind, body):
        """Replaces the file of the next slot in one step, so the game never reads half of it, then tells it is ready."""
        if self.next > SLOTS:
            return
        path = slot(self.addons, self.next) / "Answer.lua"
        path.with_suffix(".new").write_text('OneButtonGoldAnswer = { session = "%s", kind = "%s", %s }\n' % (self.session, kind, body))
        path.with_suffix(".new").replace(path)
        signal(self.addons, self.next, True)
        self.next += 1

    def prices(self):
        """Answers with the newest snapshot, when the addon asked and does not have it yet."""
        both = self.market and newest(self.folder)
        at = min(both) if both else 0
        if at > self.sent:
            self.sent, rows = at, "".join("[%d]={%d,%d}," % (item, low, listed) for item, (low, listed) in sorted(read(self.folder, both).items()))
            self.answer("prices", 'market = "%s", at = %d, prices = {%s}' % (self.market, at, rows))
            say("prices of %s for %s in slot %d" % (snapshots.when(at), self.market, self.next - 1))

    def ready(self, ready):
        self.raised = ready
        for n in range(1, SLOTS + 1):
            signal(self.addons, n, ready)

    def heard(self, text):
        """One line of the addon: its session, the slot its next answer comes in, then what it tells."""
        told = re.fullmatch(r"(\d+-\d+) (\d+) (hello|bye|prices)(?: ([\w ]+))?", text)
        if not told:
            return
        session, slot, word, more = told.groups()
        say("the game says %s" % text)
        if word == "bye":  # all back for the next start of the game
            self.session = None
            return self.ready(True)
        if session != self.session or word == "hello":
            self.session, self.market, self.next, self.sent = session, None, int(slot), 0
        if word == "hello":  # no sound file tells of before
            self.ready(False)
        elif more == self.serves:  # a character of another market must never plan with these prices
            self.market = more
            self.prices()


def running():
    return subprocess.run(["pgrep", "-qf", "MacOS/World of Warcraft"]).returncode == 0


def say(text):
    print(time.strftime("%Y-%m-%d %H:%M:%S"), text, flush=True)


def serve(link, log, running=running):
    """Answers for ever. A game that runs already and waits for an answer finds every sound file back, and says hello again.
    One that still waits to be heard says nothing: for it they are taken away a moment later, and it asks."""
    link.ready(True)
    position, rest, looked, began = log.stat().st_size if log.exists() else 0, b"", time.time(), time.time()
    say("reading %s, %s. The game %s" % (log, "%d bytes so far" % position if log.exists() else "which is not there", "runs" if running() else "does not run"))
    while True:
        if time.time() - looked > 5:  # a game that ended without a bye must find every sound file at its next start
            looked = time.time()
            if not link.raised and not running():
                say("the game ended")
                link.session = None
                link.ready(True)
        if began and time.time() - began > WAIT:
            began = None
            if not link.session and running():
                link.ready(False)
        size = log.stat().st_size if log.exists() else 0
        if size < position:  # the game started a new log
            position, rest = 0, b""
        if size > position:
            with log.open("rb") as lines:
                lines.seek(position)
                data = lines.read()
            position += len(data)
            *whole, rest = (rest + data).split(b"\n")
            for line in whole:
                if MARK in line:
                    link.heard(line.split(MARK, 1)[1].decode("utf-8", "replace").strip())
        link.prices()  # a new hour was saved meanwhile
        time.sleep(0.2)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--game", type=Path, default=GAME, help="the folder of the game version (%(default)s)")
    parser.add_argument("--data", type=Path, default=snapshots.DATA, help="where snapshots are kept (%(default)s)")
    commands = parser.add_subparsers(dest="command", required=True)
    commands.add_parser("install", help="create the slots, while the game is closed")
    command = commands.add_parser("serve", help="answer the running game")
    command.add_argument("region")
    command.add_argument("house")
    command.add_argument("market", help='the market of that house as the addon names it, such as "PvP Horde": others get no answer')
    args = parser.parse_args()
    addons = args.game / "Interface/AddOns"
    if args.command == "install":
        return install(addons)
    serve(Link(addons, args.data / args.region / args.house, args.market), args.game / "Logs/General.log")


if __name__ == "__main__":
    main()

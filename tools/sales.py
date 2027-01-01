#!/usr/bin/env python3
"""Checks rules that tell sales from cancels in hourly snapshots against our own auctions. See docs/DEVELOPMENT.md."""
import argparse
import subprocess
from collections import Counter
from math import comb
from pathlib import Path

import snapshots

FIELDS = "id", "seen", "sold", "cancel", "expired"
OWN = "dofile(arg[1]) for id, a in pairs(LiveBugAuctions) do print(id, a.id, a.seen, a.sold or 0, a.cancel or 0, a.expired or 0) end"
ANSWER = 5  # seconds in which a cancelled auction can still be in our list
ENOUGH, DAYS, LIMIT = 30, 7, 0.2  # cases of each end, days they come from, and the most either error may be
# Each rule calls a listing that is gone sold, unless a listing of the same item tells otherwise.
RULES = {
    "all are sales": lambda twins, price, cheaper: True,
    "no new one of the same amount": lambda twins, price, cheaper: not twins,
    "no new one as cheap": lambda twins, price, cheaper: min(twins, default=price + 1) > price,
    "no cheaper one stayed": lambda twins, price, cheaper: not cheaper,
    "neither of the last two": lambda twins, price, cheaper: min(twins, default=price + 1) > price and not cheaper,
}


def ours(saved):
    out = subprocess.run(["lua5.1", "-", saved], input=OWN, capture_output=True, text=True, check=True).stdout
    rows = ([int(value) for value in line.split()] for line in out.splitlines())
    return {row[0]: dict(zip(FIELDS, row[1:])) for row in rows}


def end(auction, gone, counts, bulk):
    """What became of an auction that a snapshot no longer has. counts: when our own list was read."""
    if auction["seen"] > gone:
        return "on sale"
    # Goods in bulk can leave the snapshots while they are still on sale: only a list read before this one proves their end.
    if not any(auction["seen"] + ANSWER < at and (at <= gone or not bulk) for at in counts):
        return "unknown"
    if auction["expired"]:
        return "ran out"
    if auction["cancel"]:
        refused = auction["sold"] >= auction["cancel"] or auction["seen"] > auction["cancel"] + ANSWER
        return "unknown" if refused or auction["cancel"] > gone else "cancelled"
    return "sold" if auction["sold"] else "unknown"


def cases(folder, own):
    """Each own auction that left between two snapshots in a row: kind, end, item, hour and what each rule calls it."""
    feeds = snapshots.files(folder)
    counts = {auction["seen"] for auction in own.values()}
    found, before, since = [], {}, None
    for at, pair in snapshots.hours(feeds):
        now = {} if None in pair else {row["id"]: row for row in snapshots.read(feeds, pair)}
        if before and now and not snapshots.gaps([since, at]):
            for number in own.keys() & before.keys() - now.keys():
                row, item = before[number], before[number]["item"]["id"]
                if not snapshots.offer(row):
                    continue
                price, amount = snapshots.offer(row)
                new, stayed = [], []
                for other, listing in now.items():
                    if listing["item"]["id"] == item and snapshots.offer(listing):
                        (stayed if other in before else new).append(snapshots.offer(listing))
                twins = [asked for asked, quantity in new if quantity == amount]
                cheaper = any(asked < price for asked, _ in stayed)
                called = [rule(twins, price, cheaper) for rule in RULES.values()]
                bulk = "unit_price" in row
                found.append(("goods in bulk" if bulk else "single items", end(own[number], at, counts, bulk), item, at, called))
        before, since = now, at
    return found


def interval(wrong, n):
    """The exact 95% limits of a share, as there are few cases."""
    def edge(k, chance):
        low, high = 0.0, 1.0
        for _ in range(40):
            p = (low + high) / 2
            if sum(comb(n, i) * p ** i * (1 - p) ** (n - i) for i in range(k + 1)) > chance:
                low = p
            else:
                high = p
        return low
    return edge(wrong - 1, 0.975) if wrong else 0.0, edge(wrong, 0.025) if wrong < n else 1.0


def report(found, emit=print):
    """Those of one item that left in one hour with the same end count once: one buyer or one visit of ours ends them together."""
    for kind in sorted({case[0] for case in found}):
        of = [case for case in found if case[0] == kind]
        emit("%s: %s" % (kind, ", ".join("%d %s" % (n, what) for what, n in sorted(Counter(case[1] for case in of).items()))))
        days = len({at // 86400 for _, what, _, at, _ in of if what in ("sold", "cancelled")})
        for i, rule in enumerate(RULES):
            errors, good = [], days >= DAYS
            for what, wrong in (("sold", False), ("cancelled", True), ("on sale", True)):
                called = [says for _, _, says in {(item, at, called[i]) for _, became, item, at, called in of if became == what}]
                low, high = interval(called.count(wrong), len(called))
                errors.append("%s called %s %d of %d (%.0f to %.0f%%)" % (
                    what, "sold" if wrong else "cancelled", called.count(wrong), len(called), 100 * low, 100 * high))
                good = good and (what == "on sale" and not called.count(wrong) or len(called) >= ENOUGH and high < LIMIT)
            emit("  %s: %s%s" % (rule, "; ".join(errors), ". HOLDS UP" if good else ""))
        emit("  %d days. A rule holds up with %d cases of each end, %d days, and all errors surely below %.0f%%" % (days, ENOUGH, DAYS, 100 * LIMIT))


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--data", type=Path, default=snapshots.DATA, help="where snapshots are kept (%(default)s)")
    parser.add_argument("auctions", help="a Lua file with LiveBugAuctions: what became of each of our auctions")
    parser.add_argument("region")
    parser.add_argument("house")
    args = parser.parse_args()
    report(cases(args.data / args.region / args.house, ours(args.auctions)))


if __name__ == "__main__":
    main()

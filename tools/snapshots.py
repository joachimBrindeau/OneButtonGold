#!/usr/bin/env python3
"""Saves the Auction House snapshots that Blizzard publishes each hour. See docs/DEVELOPMENT.md."""
import argparse
import base64
import calendar
import email.utils
import gzip
import json
import signal
import subprocess
import time
import urllib.error
import urllib.request
from pathlib import Path

KEEP = 30 * 86400  # Blizzard's terms allow no data older than 30 days
LATE = 90 * 60  # a snapshot comes each hour, so a longer wait means that one was missed
APART = 600  # the two kinds of one hour can be published some seconds apart
STAMP = "%Y%m%dT%H%M%SZ"
KINDS = {"auctions": "", "commodities": "/commodities"}
DATA = Path.home() / ".local/share/onebuttongold/snapshots"
SECRET = Path.home() / ".config/battlenet/onebuttongold.env"
API = "https://%s.api.blizzard.com/data/wow/ruleset/1/auctions/%s?namespace=dynamic-forever-%s"
# Prints what the addon's own scan found in one market: item and lowest price.
SCANNED = "dofile(arg[1]) for item, price in pairs(OneButtonGoldDB.prices[arg[2]] or {}) do print(item, price.now) end"


def published(path):
    """When Blizzard published the snapshot in this file."""
    return calendar.timegm(time.strptime(path.name.split("-")[0], STAMP))


def times(folder, kind):
    """When each saved snapshot of this kind was published, oldest first."""
    return sorted(published(path) for path in folder.glob("*-%s.json.gz" % kind))


def files(folder):
    """The two feeds for one house, including files from the first recorder."""
    feeds = {kind: {} for kind in KINDS}
    house = None
    for kind, by_time in feeds.items():
        for path in folder.glob("*-%s.json.gz" % kind):
            parts = path.name.split("-")
            if len(parts) == 3 and parts[0].isdigit() and parts[1].isdigit():
                if house is not None and parts[0] != house:
                    raise ValueError("snapshot folder contains more than one house")
                house, at = parts[0], int(parts[1])
            else:
                at = published(path)
            if at in by_time:
                raise ValueError("duplicate %s snapshot at %s" % (kind, when(at)))
            by_time[at] = path
    return feeds


def hours(feeds):
    """Match each publish to at most one publish of the other kind, showing incomplete hours too."""
    left, right = (iter(sorted(feeds[kind])) for kind in KINDS)
    a, c = next(left, None), next(right, None)
    while a is not None or c is not None:
        if a is not None and c is not None and abs(a - c) < APART:
            yield min(a, c), (a, c)
            a, c = next(left, None), next(right, None)
        elif c is None or (a is not None and a < c):
            yield a, (a, None)
            a = next(left, None)
        else:
            yield c, (None, c)
            c = next(right, None)


def read(feeds, pair):
    for kind, at in zip(KINDS, pair):
        yield from listings(feeds[kind][at].read_bytes())


def offer(listing):
    """Like an instant purchase, not a bid: price per item and quantity."""
    quantity = listing.get("quantity", 1)
    price = listing.get("unit_price") or listing.get("buyout", 0)
    if price > 0 and quantity > 0:
        return price, quantity


def depth(rows, items=None):
    """Quantity offered at each price, for the items the replay can use."""
    found = {}
    for row in rows:
        item = row["item"]["id"]
        quoted = (items is None or item in items) and offer(row)
        if quoted:
            price, quantity = quoted
            tiers = found.setdefault(item, {})
            tiers[price] = tiers.get(price, 0) + quantity
    return found


def replay(folder, items, emit=print):
    """One header for each observed hour or gap, then cumulative price tiers for each item."""
    feeds = files(folder)
    previous, complete = None, False
    for at, pair in hours(feeds):
        if previous is not None and gaps([previous, at]):
            emit("gap\tSnapshots missed between %s and %s" % (when(previous), when(at)))
        previous = at
        if None in pair:
            missing = next(kind for kind, moment in zip(KINDS, pair) if moment is None)
            emit("gap\tMissing %s snapshot at %s" % (missing, when(at)))
            continue
        complete = True
        emit("hour\t%d" % at)
        for item, tiers in sorted(depth(read(feeds, pair), items).items()):
            listed, prices = 0, []
            for price, quantity in sorted(tiers.items()):
                listed += quantity
                prices.append("%d:%d" % (price, listed))
            emit("%d\t%s" % (item, " ".join(prices)))
    if not complete:
        raise ValueError("no complete Auction House snapshots in %s" % folder)
    emit("end")


def gaps(moments):
    """Each pair of snapshots that follow each other with at least one missed between them."""
    return [(before, after) for before, after in zip(moments, moments[1:]) if after - before > LATE]


def listings(packed):
    """The listings of a snapshot. An empty house has none at all. A cut or broken answer fails here."""
    return json.loads(gzip.decompress(packed)).get("auctions", [])


def record(folder, get, now):
    """Saves what is new of each kind, deletes what is too old, and returns what it saved.

    get(kind, since) returns nothing when there is no snapshot newer than since, or when it was published and its gzipped text.
    """
    folder.mkdir(parents=True, exist_ok=True)
    new = []
    for kind in KINDS:
        seen = times(folder, kind)
        answer = get(kind, seen[-1] if seen else None)
        if answer and answer[0] not in seen:
            at, packed = answer
            count = len(listings(packed))  # a cut or broken answer fails here, and is not kept
            path = folder / ("%s-%s.json.gz" % (time.strftime(STAMP, time.gmtime(at)), kind))
            part = path.with_suffix(".part")
            part.write_bytes(packed)
            part.replace(path)
            new.append((kind, at, count, seen[-1] if seen else None))
    for path in folder.iterdir():
        if now - published(path) > KEEP:
            path.unlink()
    return new


def lows(listings):
    """The lowest price of one of each item."""
    low = {}
    for listing in listings:
        quoted = offer(listing)
        if quoted:
            price, _ = quoted
            item = listing["item"]["id"]
            low[item] = min(price, low.get(item, price))
    return low


def same(ours, theirs):
    """How many items both know, and how many of those have the same lowest price."""
    both = [item for item in ours if item in theirs]
    return len(both), sum(ours[item] == theirs[item] for item in both)


def ask(url, headers, data=None):
    """The status, headers and body of one call. Status 304 means nothing new."""
    try:
        with urllib.request.urlopen(urllib.request.Request(url, data, headers), timeout=60) as answer:
            return answer.status, answer.headers, answer.read()
    except urllib.error.HTTPError as error:
        if error.code != 304:
            raise
        return 304, error.headers, b""


def token(secret):
    keys = dict(line.strip().split("=", 1) for line in secret.read_text().splitlines() if "=" in line)
    basic = base64.b64encode(("%s:%s" % (keys["BNET_CLIENT_ID"], keys["BNET_CLIENT_SECRET"])).encode()).decode()
    return json.loads(ask("https://oauth.battle.net/token", {"Authorization": "Basic " + basic}, b"grant_type=client_credentials")[2])["access_token"]


def getter(region, house, bearer):
    """The get of record(), for one house of Blizzard's API."""
    def get(kind, since):
        headers = {"Authorization": "Bearer " + bearer, "Accept-Encoding": "gzip"}
        if since:
            headers["If-Modified-Since"] = email.utils.formatdate(since, usegmt=True)
        status, answered, body = ask(API % (region, "%s%s" % (house, KINDS[kind]), region), headers)
        if status == 304:
            return None
        at = calendar.timegm(email.utils.parsedate(answered["Last-Modified"]))
        return at, body if answered.get("Content-Encoding") == "gzip" else gzip.compress(body)
    return get


def when(at):
    return time.strftime("%Y-%m-%d %H:%M GMT", time.gmtime(at))


def match(region, saved, market, bearer):
    """Prints, for each house of a region, how well its prices fit the addon's own scan of a market."""
    out = subprocess.run(["lua5.1", "-", saved, market], input=SCANNED, capture_output=True, text=True, check=True).stdout
    ours = {int(item): int(float(price)) for item, price in (line.split() for line in out.splitlines()) if price != "nil"}
    print("%d items scanned in %s" % (len(ours), market))
    for house in sorted(listings(getter(region, "", bearer)("auctions", None)[1]), key=lambda house: house["id"]):
        get = getter(region, house["id"], bearer)
        theirs = lows(listing for kind in KINDS for listing in listings(get(kind, None)[1]))
        both, equal = same(ours, theirs)
        print("%s %-40s %5d items in both, %5d at the same price (%d%%)" % (
            house["id"], house["name"]["en_US"], both, equal, 100 * equal // max(both, 1)))


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--data", type=Path, default=DATA, help="where snapshots are kept (%(default)s)")
    parser.add_argument("--secret", type=Path, default=SECRET, help="the file with BNET_CLIENT_ID and BNET_CLIENT_SECRET (%(default)s)")
    commands = parser.add_subparsers(dest="command", required=True)
    for name, about in (("record", "save the newest snapshot of a house"), ("list", "what is saved of a house, and what was missed")):
        command = commands.add_parser(name, help=about)
        command.add_argument("region")
        command.add_argument("house")
    command = commands.add_parser("match", help="find the house of a market by the addon's own scan")
    command.add_argument("region")
    command.add_argument("saved", help="the account's SavedVariables/OneButtonGold.lua")
    command.add_argument("market", help='as the addon names it, such as "PvP Horde"')
    command = commands.add_parser("replay", help="read a folder of recorded snapshots without contacting Blizzard")
    command.add_argument("folder", type=Path)
    command.add_argument("items", type=int, nargs="*", help="only emit depth for these item IDs")
    args = parser.parse_args()

    if args.command == "replay":
        return replay(args.folder, set(args.items) if args.items else None)

    signal.alarm(600)  # a call that hangs, as when the computer sleeps, must not block the next hour
    if args.command == "match":
        return match(args.region, args.saved, args.market, token(args.secret))
    folder = args.data / args.region / args.house
    if args.command == "record":
        for kind, at, count, before in record(folder, getter(args.region, args.house, token(args.secret)), time.time()):
            missed = before and at - before > LATE
            print("%s  %-11s %7d listings saved%s" % (when(at), kind, count, missed and ", missed since " + when(before) or ""))
    else:
        for kind in KINDS:
            moments = times(folder, kind) if folder.is_dir() else []
            print("%-11s %d snapshots%s" % (kind, len(moments), moments and ", %s to %s" % (when(moments[0]), when(moments[-1])) or ""))
            for before, after in gaps(moments):
                print("  missed between %s and %s" % (when(before), when(after)))


if __name__ == "__main__":
    main()

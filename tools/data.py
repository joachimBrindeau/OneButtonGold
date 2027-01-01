#!/usr/bin/env python3
"""Builds the data file that ships with the addon, from Blizzard's Game Data API. See docs/DEVELOPMENT.md."""
import argparse
import json
import re
import textwrap
import time
import urllib.error
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

from snapshots import SECRET, ask, token

FILE = Path(__file__).resolve().parent.parent / "src/Data/Published.lua"
HEAD = "-- Built by tools/data.py from Blizzard's Game Data API. Do not edit.\nlocal _, ns = ...\n"
PAGE = 1000  # the most items that one search answers
RECIPE = 9  # the item class of what teaches a recipe
TRIES = 5  # of one call: about one in 2,000 answers with an error of the server
TOGETHER = 8  # calls at once: single items take about a minute this way
REFRESH = 28 * 86400  # a release is built again after four weeks: Blizzard's terms allow no data older than 30 days


def game(get):
    """The version and the build of the game that Blizzard's static data comes from."""
    namespace, _ = get("/data/wow/profession/index")
    return re.fullmatch(r"static-([\d.]+)_(\d+)-forever-\w+", namespace).groups()


def search(get, only=""):
    """Every item that a search finds, in order of ID. only: what else the search asks."""
    start = 1
    while True:
        _, answer = get("/data/wow/search/item?orderby=id&_pageSize=%d%s&id=[%d,]" % (PAGE, only, start))
        items = [result["data"] for result in answer["results"]]
        yield from items
        if len(items) < PAGE:
            return
        start = items[-1]["id"] + 1


def prices(get):
    """The base price of one of every item that has one: what a vendor asks who sells it, before any discount for standing."""
    return {i["id"]: i["purchase_price"] / i["purchase_quantity"] for i in search(get) if i["purchase_price"]}


def recipes(get):
    """What each recipe item teaches and asks: the item it makes, the spell it teaches, the skill line, the skill, the faction and the
    standing with it, from 0 for hated. 0 for what Blizzard does not state. Items that name neither a product nor a spell are left out."""
    def facts(item):
        shown = get("/data/wow/item/%d" % item)[1]["preview_item"]
        asks = shown.get("requirements", {})
        skill, standing = asks.get("skill", {}), asks.get("reputation", {})
        makes = shown.get("recipe", {}).get("item", {}).get("item", {}).get("id", 0)
        teaches = shown["spells"][0]["spell"]["id"] if shown.get("spells") else 0
        return item, (makes, teaches, skill.get("profession", {}).get("id", 0), skill.get("level", 0),
                      standing.get("faction", {}).get("id", 0), standing.get("min_reputation_level", 0))
    with ThreadPoolExecutor(TOGETHER) as pool:
        found = list(pool.map(facts, [i["id"] for i in search(get, "&item_class.id=%d" % RECIPE)]))
    return {item: known for item, known in found if known[0] or known[1]}


def table(rows):
    return textwrap.fill(", ".join(rows), 160)


def build(get, now):
    """The text of the data file. get(path) returns the namespace that answered one call for static data, and its answer.

    Anything missing or unexpected fails here, so that a file with missing tables is never written.
    """
    base = table("[%d]=%.10g" % item for item in sorted(prices(get).items()))
    taught = table("[%d]={%s}" % (item, ",".join(map(str, known))) for item, known in sorted(recipes(get).items()))
    return HEAD + ('ns.Published = { version = "%s", build = %s, built = %d,\n  prices = {\n%s },\n'
                   '  -- item = { makes, teaches, skill line, skill, faction, standing }\n  recipes = {\n%s } }\n') % (*game(get), now, base, taught)


def due(text, get, now):
    """Why a data file that a release shipped is to be built again. Nothing when it is still good."""
    number, built = (int(found) for found in re.search(r"build = (\d+), built = (\d+)", text).groups())
    version, current = game(get)
    if int(current) != number:
        return "The game is now %s, build %s." % (version, current)
    if now - built >= REFRESH:
        return "The data is %d days old." % ((now - built) // 86400)


def patient(call, wait=time.sleep):
    """What call() returns, asked again after an error of the server or too many calls. The last error, or any other, is raised."""
    for tried in range(1, TRIES + 1):
        try:
            return call()
        except urllib.error.HTTPError as error:
            if tried == TRIES or error.code < 500 and error.code != 429:
                raise
            wait(2 ** tried)


def getter(region, bearer):
    """The get of build(), for Blizzard's API."""
    def get(path):
        url = "https://%s.api.blizzard.com%s%snamespace=static-forever-%s" % (region, path, "&" if "?" in path else "?", region)
        _, answered, body = patient(lambda: ask(url, {"Authorization": "Bearer " + bearer}))
        return answered["Battlenet-Namespace"], json.loads(body)
    return get


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("region")
    parser.add_argument("--secret", type=Path, default=SECRET, help="the file with BNET_CLIENT_ID and BNET_CLIENT_SECRET (%(default)s)")
    parser.add_argument("--out", type=Path, default=FILE, help="the file to write (%(default)s)")
    parser.add_argument("--due", type=Path, help="only say why this data file is to be built again, and nothing when it is still good")
    args = parser.parse_args()
    get = getter(args.region, token(args.secret))
    if args.due:
        return print(due(args.due.read_text(), get, time.time()) or "", end="")
    text = build(get, time.time())
    part = args.out.with_suffix(".part")
    part.write_text(text)
    part.replace(args.out)
    print("%s: %d bytes" % (args.out, len(text)))
    print(text.splitlines()[2])


if __name__ == "__main__":
    main()

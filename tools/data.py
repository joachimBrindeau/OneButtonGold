#!/usr/bin/env python3
"""Builds the data file that ships with the addon, from Blizzard's Game Data API. See docs/DEVELOPMENT.md."""
import argparse
import json
import re
import time
from pathlib import Path

from snapshots import SECRET, ask, token

FILE = Path(__file__).resolve().parent.parent / "src/Data/Published.lua"
HEAD = "-- Built by tools/data.py from Blizzard's Game Data API. Do not edit.\nlocal _, ns = ...\n"
REFRESH = 28 * 86400  # a release is built again after four weeks: Blizzard's terms allow no data older than 30 days


def game(get):
    """The version and the build of the game that Blizzard's static data comes from."""
    namespace, _ = get("/data/wow/profession/index")
    return re.fullmatch(r"static-([\d.]+)_(\d+)-forever-\w+", namespace).groups()


def build(get, now):
    """The text of the data file. get(path) returns the namespace that answered one call for static data, and its answer.

    Anything missing or unexpected fails here, so that a file with missing tables is never written.
    """
    return HEAD + 'ns.Published = { version = "%s", build = %s, built = %d }\n' % (*game(get), now)


def due(text, get, now):
    """Why a data file that a release shipped is to be built again. Nothing when it is still good."""
    number, built = (int(found) for found in re.search(r"build = (\d+), built = (\d+)", text).groups())
    version, current = game(get)
    if int(current) != number:
        return "The game is now %s, build %s." % (version, current)
    if now - built >= REFRESH:
        return "The data is %d days old." % ((now - built) // 86400)


def getter(region, bearer):
    """The get of build(), for Blizzard's API."""
    def get(path):
        url = "https://%s.api.blizzard.com%s?namespace=static-forever-%s" % (region, path, region)
        _, answered, body = ask(url, {"Authorization": "Bearer " + bearer})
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
    print(text.splitlines()[-1])


if __name__ == "__main__":
    main()

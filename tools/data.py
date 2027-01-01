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


def build(get, now):
    """The text of the data file. get(path) returns the namespace that answered one call for static data, and its answer.

    Anything missing or unexpected fails here, so that a file with missing tables is never written.
    """
    namespace, _ = get("/data/wow/profession/index")
    version, number = re.fullmatch(r"static-([\d.]+)_(\d+)-forever-\w+", namespace).groups()
    return HEAD + 'ns.Published = { version = "%s", build = %s, built = %d }\n' % (version, number, now)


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
    args = parser.parse_args()
    text = build(getter(args.region, token(args.secret)), time.time())
    part = args.out.with_suffix(".part")
    part.write_text(text)
    part.replace(args.out)
    print("%s: %d bytes" % (args.out, len(text)))
    print(text.splitlines()[-1])


if __name__ == "__main__":
    main()

import gzip
import json
import tempfile
import time
import unittest
from pathlib import Path

import snapshots

HOUR = 3600
START = 1_800_000_000


def packed(listings):
    return gzip.compress(json.dumps({"auctions": listings}).encode())


def save(folder, at, kind, listings):
    name = "%s-%s.json.gz" % (time.strftime(snapshots.STAMP, time.gmtime(at)), kind)
    (folder / name).write_bytes(packed(listings))


class Snapshots(unittest.TestCase):
    def test_a_missed_hour_shows_and_old_snapshots_go(self):
        with tempfile.TemporaryDirectory() as folder:
            folder = Path(folder)
            for hour in (0, 1, 3):  # the snapshot of hour 2 was never asked for
                at = START + hour * HOUR
                saved = snapshots.record(folder, lambda kind, since, at=at: (at, packed([{}, {}])), at + 300)
                self.assertEqual([(kind, when, count) for kind, when, count, _ in saved], [("auctions", at, 2), ("commodities", at, 2)])
            last = START + 3 * HOUR
            self.assertEqual(snapshots.gaps(snapshots.times(folder, "auctions")), [(START + HOUR, last)])

            # The same snapshot offered again is kept once, and a cut answer is not kept.
            self.assertEqual(snapshots.record(folder, lambda kind, since: (last, packed([])), last + 600), [])
            with self.assertRaises(Exception):
                snapshots.record(folder, lambda kind, since: (last + HOUR, packed([{}])[:20]), last + HOUR)
            self.assertEqual(snapshots.times(folder, "commodities"), [START, START + HOUR, last])

            # Nothing new, 30 days after the second snapshot: only the third is young enough.
            self.assertEqual(snapshots.record(folder, lambda kind, since: None, START + HOUR + snapshots.KEEP + 1), [])
            self.assertEqual(snapshots.times(folder, "auctions"), [last])
            self.assertEqual(len(list(folder.iterdir())), 2)

    def test_hourly_replay_keeps_quantities_and_reports_missing_feeds_and_hours(self):
        def listing(item, quantity, **prices):
            return {"item": {"id": item}, "quantity": quantity, **prices}

        with tempfile.TemporaryDirectory() as folder:
            folder = Path(folder)
            for hour, kind, late, rows in (
                (0, "auctions", 0, [listing(1, 1, buyout=50), listing(2, 1, bid=8)]),
                (0, "commodities", 1, [listing(1, 6, unit_price=10), listing(1, 3, unit_price=10), listing(1, 4, unit_price=90)]),
                (1, "commodities", 0, [listing(1, 50, unit_price=5)]),  # no auction feed
                (3, "auctions", 0, []),
                (3, "commodities", 0, [listing(1, 2, unit_price=25), listing(3, 5, unit_price=15)]),
            ):
                at = START + hour * HOUR + late
                if hour == 0:
                    (folder / ("113-%d-%s.json.gz" % (at, kind))).write_bytes(packed(rows))
                else:
                    save(folder, at, kind, rows)
            output = []
            snapshots.replay(folder, {1, 2}, output.append)
            self.assertEqual(output, [
                "hour\t%d" % START, "1\t10:9 50:10 90:14",
                "gap\tMissing auctions snapshot at " + snapshots.when(START + HOUR),
                "gap\tSnapshots missed between %s and %s" % (snapshots.when(START + HOUR), snapshots.when(START + 3 * HOUR)),
                "hour\t%d" % (START + 3 * HOUR), "1\t25:2", "end",
            ])

    def test_the_house_with_the_same_lowest_prices_fits(self):
        theirs = snapshots.lows([
            {"item": {"id": 1}, "buyout": 500, "quantity": 1}, {"item": {"id": 1}, "buyout": 300, "quantity": 1},
            {"item": {"id": 2}, "unit_price": 40, "quantity": 9}, {"item": {"id": 3}, "bid": 7, "quantity": 1},
        ])
        self.assertEqual(theirs, {1: 300, 2: 40})
        self.assertEqual(snapshots.same({1: 300, 2: 41, 4: 9}, theirs), (2, 1))
        self.assertEqual(snapshots.listings(gzip.compress(b'{"id": 112}')), [])  # an empty house has no list at all


if __name__ == "__main__":
    unittest.main()

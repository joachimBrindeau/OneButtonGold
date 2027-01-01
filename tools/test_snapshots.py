import gzip
import json
import tempfile
import unittest
from pathlib import Path

import snapshots

HOUR = 3600
START = 1_800_000_000


def packed(listings):
    return gzip.compress(json.dumps({"auctions": listings}).encode())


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

import tempfile
import time
import unittest
from pathlib import Path

import sales
import snapshots
from test_snapshots import HOUR, START, packed


def listing(number, item, price, quantity=None):
    row = {"id": number, "item": {"id": item}, "time_left": "LONG"}
    return {**row, "buyout": price, "quantity": 1} if quantity is None else {**row, "unit_price": price, "quantity": quantity}


def auction(item, seen, **ends):
    return {"id": item, "seen": seen, "sold": 0, "cancel": 0, "expired": 0, **ends}


class Sales(unittest.TestCase):
    def found(self, own, hours):
        with tempfile.TemporaryDirectory() as folder:
            for hour, rows in hours.items():
                for kind in snapshots.KINDS:
                    name = "%s-%s.json.gz" % (time.strftime(snapshots.STAMP, time.gmtime(START + hour * HOUR)), kind)
                    (Path(folder) / name).write_bytes(packed([row for row in rows if ("unit_price" in row) == (kind == "commodities")]))
            return {case[2]: case[1:2] + tuple(case[4]) for case in sales.cases(Path(folder), own)}

    def test_each_rule_on_what_became_of_our_auctions(self):
        during, later = START + 600, START + 1200
        own = {
            1: auction(10, during, sold=during),  # the same again, dearer
            2: auction(20, during, cancel=during),  # ours again for less, as another was cheaper
            3: auction(30, during + 60, cancel=during, sold=0),  # the game refused the cancel
            4: auction(40, START + 2 * HOUR),  # left the snapshot, still on sale
            5: auction(50, during, sold=during),  # in bulk, and our list was read again before the snapshot
            9: auction(90, later),
        }
        before = [listing(1, 10, 100), listing(2, 20, 100), listing(6, 20, 90), listing(3, 30, 5),
                  listing(4, 40, 7, 8), listing(5, 50, 7, 8), listing(9, 90, 1)]
        after = [listing(7, 10, 120), listing(6, 20, 90), listing(8, 20, 89), listing(9, 90, 1)]
        found = self.found(own, {0: before, 1: after})
        self.assertEqual(found, {
            10: ("sold", True, False, True, True, True),
            20: ("cancelled", True, False, False, False, False),
            30: ("unknown", True, True, True, True, True),
            40: ("on sale", True, True, True, True, True),
            50: ("sold", True, True, True, True, True),
        })
        self.assertEqual(self.found(own, {0: before, 2: after}), {})  # a missed hour tells nothing

    def test_bulk_goods_sold_after_they_left_the_snapshot_are_unknown(self):
        sold = auction(1, START, sold=START + 2 * HOUR)
        self.assertEqual(sales.end(sold, START + HOUR, {START, START + 2 * HOUR}, True), "unknown")
        self.assertEqual(sales.end(sold, START + HOUR, {START, START + 2 * HOUR}, False), "sold")

    def test_a_rule_holds_up_only_with_enough_cases_and_days(self):
        def holds(days, each, wrong=0):
            right = [("single items", what, item, START + item % days * 86400, [what == "sold"] * len(sales.RULES))
                     for what in ("sold", "cancelled") for item in range(each)]
            out = []
            sales.report(right + [("single items", "cancelled", 1000 + i, START, [True] * len(sales.RULES)) for i in range(wrong)], out.append)
            return "HOLDS UP" in out[1]
        self.assertTrue(holds(7, 30))
        self.assertFalse(holds(6, 30))
        self.assertFalse(holds(7, 29))
        self.assertFalse(holds(7, 30, 4))

    def test_the_limits_are_exact(self):
        self.assertEqual([round(x, 3) for x in sales.interval(0, 9)], [0, 0.336])
        self.assertEqual([round(x, 3) for x in sales.interval(5, 9)], [0.212, 0.863])
        self.assertEqual([round(x, 3) for x in sales.interval(0, 0)], [0, 1])


if __name__ == "__main__":
    unittest.main()

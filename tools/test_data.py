import unittest
from pathlib import Path

import data

# What one call for static data answered on 2027-01-01, cut down to what the build reads.
SAVED = {
    "/data/wow/profession/index": ("static-1.60.1_70399-forever-eu", {}),
    "/data/wow/search/item?orderby=id&_pageSize=1000&id=[1,]": ("static-1.60.1_70399-forever-eu", {"results": [
        {"data": {"id": 159, "purchase_price": 25, "purchase_quantity": 5}},
        {"data": {"id": 2589, "purchase_price": 0, "purchase_quantity": 1}},
    ]}),
}
BUILT = Path(__file__).resolve().parent.parent / "tests/Game/Published.lua"


class Data(unittest.TestCase):
    def test_the_saved_answers_build_the_file_that_the_tests_of_the_addon_load(self):
        self.assertEqual(data.build(SAVED.__getitem__, 1798824877), BUILT.read_text())

    def test_an_answer_without_a_game_version_builds_nothing(self):
        with self.assertRaises(Exception):
            data.build(lambda path: ("static-forever-eu", {}), 0)
        with self.assertRaises(Exception):
            data.build({}.__getitem__, 0)

    def test_a_shipped_file_is_built_again_after_four_weeks_or_a_game_patch(self):
        shipped, day = BUILT.read_text(), 86400
        self.assertIsNone(data.due(shipped, SAVED.__getitem__, 1798824877 + 28 * day - 1))
        self.assertEqual(data.due(shipped, SAVED.__getitem__, 1798824877 + 28 * day), "The data is 28 days old.")
        patched = lambda path: ("static-1.60.2_70512-forever-eu", {})
        self.assertEqual(data.due(shipped, patched, 1798824877), "The game is now 1.60.2, build 70512.")


if __name__ == "__main__":
    unittest.main()

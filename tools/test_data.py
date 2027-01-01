import unittest
import urllib.error
from pathlib import Path

import data

# What one call for static data answered on 2027-01-01, cut down to what the build reads.
SAVED = {
    "/data/wow/profession/index": ("static-1.60.1_70399-forever-eu", {}),
    "/data/wow/search/item?orderby=id&_pageSize=1000&id=[1,]": ("static-1.60.1_70399-forever-eu", {"results": [
        {"data": {"id": 159, "purchase_price": 25, "purchase_quantity": 5}},
        {"data": {"id": 2589, "purchase_price": 0, "purchase_quantity": 1}},
    ]}),
    "/data/wow/search/item?orderby=id&_pageSize=1000&item_class.id=9&id=[1,]": ("static-1.60.1_70399-forever-eu", {"results": [
        {"data": {"id": 4300}}, {"data": {"id": 22772}}, {"data": {"id": 217264}}, {"data": {"id": 276986}},
    ]}),
    "/data/wow/item/4300": ("static-1.60.1_70399-forever-eu", {"preview_item": {
        "requirements": {"skill": {"profession": {"id": 165}, "level": 170}},
        "recipe": {"item": {"item": {"id": 4260}}}}}),
    "/data/wow/item/22772": ("static-1.60.1_70399-forever-eu", {"preview_item": {
        "requirements": {"skill": {"profession": {"id": 197}, "level": 300}, "reputation": {"faction": {"id": 609}, "min_reputation_level": 4}},
        "recipe": {"item": {"item": {"id": 22758}}}}}),
    "/data/wow/item/217264": ("static-1.60.1_70399-forever-eu", {"preview_item": {
        "requirements": {"skill": {"profession": {"id": 165}, "level": 195}},
        "recipe": {"item": {"item": {"id": 217263}}}}}),
    "/data/wow/item/276986": ("static-1.60.1_70399-forever-eu", {"preview_item": {
        "requirements": {"skill": {"profession": {"id": 165}, "level": 175}, "reputation": {"faction": {"id": 2740}, "min_reputation_level": 4}},
        "recipe": {"item": {"item": {"id": 277050}}}}}),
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

    def test_an_error_of_the_server_is_asked_again_but_not_for_ever(self):
        def failing(times, code):
            left = [times]
            def call():
                if left[0]:
                    left[0] -= 1
                    raise urllib.error.HTTPError("", code, "", {}, None)
                return "answer"
            return call
        waits = []
        self.assertEqual(data.patient(failing(2, 500), waits.append), "answer")
        self.assertEqual(waits, [2, 4])
        self.assertEqual(data.patient(failing(1, 429), waits.append), "answer")
        for times, code in ((data.TRIES, 503), (1, 404)):
            with self.assertRaises(urllib.error.HTTPError):
                data.patient(failing(times, code), waits.append)

    def test_a_shipped_file_is_built_again_after_four_weeks_or_a_game_patch(self):
        shipped, day = BUILT.read_text(), 86400
        self.assertIsNone(data.due(shipped, SAVED.__getitem__, 1798824877 + 28 * day - 1))
        self.assertEqual(data.due(shipped, SAVED.__getitem__, 1798824877 + 28 * day), "The data is 28 days old.")
        patched = lambda path: ("static-1.60.2_70512-forever-eu", {})
        self.assertEqual(data.due(shipped, patched, 1798824877), "The game is now 1.60.2, build 70512.")


if __name__ == "__main__":
    unittest.main()

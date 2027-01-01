import unittest
from pathlib import Path

import data

# What one call for static data answered on 2027-01-01, cut down to what the build reads.
SAVED = {"/data/wow/profession/index": ("static-1.60.1_70399-forever-eu", {})}
BUILT = Path(__file__).resolve().parent.parent / "tests/Game/Published.lua"


class Data(unittest.TestCase):
    def test_the_saved_answers_build_the_file_that_the_tests_of_the_addon_load(self):
        self.assertEqual(data.build(SAVED.__getitem__, 1798824877), BUILT.read_text())

    def test_an_answer_without_a_game_version_builds_nothing(self):
        with self.assertRaises(Exception):
            data.build(lambda path: ("static-forever-eu", {}), 0)
        with self.assertRaises(Exception):
            data.build({}.__getitem__, 0)


if __name__ == "__main__":
    unittest.main()

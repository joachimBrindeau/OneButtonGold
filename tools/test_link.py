import gzip
import json
import tempfile
import time
import unittest
from pathlib import Path

import link
import snapshots


def save(folder, at, kind, listings):
    name = "%s-%s.json.gz" % (time.strftime(snapshots.STAMP, time.gmtime(at)), kind)
    (folder / name).write_bytes(gzip.compress(json.dumps({"auctions": listings}).encode()))


class LinkTest(unittest.TestCase):
    def test_it_answers_each_session_with_the_newest_prices_once(self):
        with tempfile.TemporaryDirectory() as root:
            addons, folder = Path(root) / "AddOns", Path(root) / "113"
            addons.mkdir()
            folder.mkdir()
            link.install(addons)
            one = link.slot(addons, 1)
            self.assertTrue((one / "ready.wav").exists(), "ready when the game starts, so that it knows the file")
            self.assertIn("LoadOnDemand: 1", (one / "OneButtonGoldLink1.toc").read_text())

            at = 1_800_000_000
            save(folder, at, "auctions", [{"item": {"id": 5}, "buyout": 900, "quantity": 1}, {"item": {"id": 5}, "buyout": 700, "quantity": 1},
                                          {"item": {"id": 6}, "bid": 10, "quantity": 1}])
            save(folder, at, "commodities", [{"item": {"id": 7}, "unit_price": 3, "quantity": 40}])
            save(folder, at + 3600, "auctions", [])  # half of the next hour: not used yet

            served = link.Link(addons, folder)
            served.heard("1-2 prices PvP Horde")
            self.assertFalse((one / "Answer.lua").read_text(), "nobody said hello")
            served.heard("1-2 hello 1")
            self.assertFalse((one / "ready.wav").exists(), "taken away, so that putting it back tells")
            served.heard('1-2 prices x" } os.exit() --')
            served.heard("9-9 prices PvP Horde")
            self.assertFalse((one / "Answer.lua").read_text(), "neither odd text nor another session is answered")

            served.heard("1-2 prices PvP Horde")
            self.assertEqual((one / "Answer.lua").read_text(), 'OneButtonGoldAnswer = { session = "1-2", kind = "prices", '
                             'market = "PvP Horde", at = %d, prices = {[5]={700,2},[7]={3,40},} }\n' % at)
            self.assertTrue((one / "ready.wav").exists())
            served.prices()
            self.assertFalse((link.slot(addons, 2) / "ready.wav").exists(), "the same hour is told once")

            save(folder, at + 3600, "commodities", [{"item": {"id": 7}, "unit_price": 4, "quantity": 1}])
            served.prices()
            self.assertIn("prices = {[7]={4,1},}", (link.slot(addons, 2) / "Answer.lua").read_text(), "the next hour goes to the next slot")

            served.heard("3-4 hello 1")
            served.heard("3-4 prices PvP Horde")
            self.assertIn('session = "3-4"', (one / "Answer.lua").read_text(), "after a reload the first slot answers again")
            served.heard("3-4 bye")
            self.assertTrue((link.slot(addons, link.SLOTS) / "ready.wav").exists(), "all back for the next start")

            # Started while the game runs: the addon says hello again, with the slot that is next.
            late = link.Link(addons, folder)
            late.heard("3-4 hello 5")
            late.heard("3-4 prices PvP Horde")
            self.assertIn('session = "3-4"', (link.slot(addons, 5) / "Answer.lua").read_text(), "it answers in the slot the game loads next")
            self.assertTrue((link.slot(addons, 5) / "ready.wav").exists())
            self.assertFalse((link.slot(addons, 6) / "ready.wav").exists())


if __name__ == "__main__":
    unittest.main()

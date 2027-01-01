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

            served = link.Link(addons, folder, "PvP Horde")
            served.heard("1-2 1 hello")
            self.assertFalse((one / "ready.wav").exists(), "taken away, so that putting it back tells")
            served.heard('1-2 1 prices x" } os.exit() --')
            served.heard("9-9 x prices PvP Horde")
            self.assertEqual((one / "Answer.lua").read_text(), link.EMPTY, "neither odd text nor another session is answered")

            served.heard("1-2 1 prices PvE Alliance")
            self.assertEqual((one / "Answer.lua").read_text(), link.EMPTY, "a character of another market gets no prices of this one")

            served.heard("1-2 1 prices PvP Horde")
            self.assertEqual((one / "Answer.lua").read_text(), 'OneButtonGoldAnswer = { session = "1-2", kind = "prices", '
                             'market = "PvP Horde", at = %d, prices = {[5]={700,2},[7]={3,40},} }\n' % at)
            self.assertTrue((one / "ready.wav").exists())
            served.prices()
            self.assertFalse((link.slot(addons, 2) / "ready.wav").exists(), "the same hour is told once")

            save(folder, at + 3601, "commodities", [{"item": {"id": 7}, "unit_price": 4, "quantity": 1}])  # a second later, as Blizzard does
            served.prices()
            self.assertIn("prices = {[7]={4,1},}", (link.slot(addons, 2) / "Answer.lua").read_text(), "the next hour goes to the next slot")

            served.heard("3-4 1 hello")
            served.heard("3-4 1 prices PvP Horde")
            self.assertIn('session = "3-4"', (one / "Answer.lua").read_text(), "after a reload the first slot answers again")
            served.heard("3-4 3 bye")
            self.assertTrue((link.slot(addons, link.SLOTS) / "ready.wav").exists(), "all back for the next start")

            # Started while the game runs and waits to be heard: it asks once the sound files are gone, and tells its slot.
            late = link.Link(addons, folder, "PvP Horde")
            late.heard("3-4 5 prices PvP Horde")
            self.assertIn('session = "3-4"', (link.slot(addons, 5) / "Answer.lua").read_text(), "it answers in the slot the game loads next")
            self.assertTrue((link.slot(addons, 5) / "ready.wav").exists())

if __name__ == "__main__":
    unittest.main()

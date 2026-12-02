"""Run pages as challenges: the board's best lines, the duel a run answered, who took its challenge, and the links that
carry the challenge into the app. Built from made-up API answers (no network).

Run: .venv/bin/python -m unittest discover -s tests
"""
import shutil
import tempfile
import unittest
from pathlib import Path

from thweb.config import ROOT, Config
from thweb.model import load_site
from thweb.site import Builder

from test_versions import STAMPS, STRESS, FakeApi, detail, text


def _ref(d):
    return {"id": d["id"], "deviceModel": d["deviceModel"], "os": d["os"], "totalScore": d["totalScore"],
            "createdAt": d["createdAt"]}


CHALLENGER = detail(20, "Samsung", "Samsung Galaxy A55", 5, "2026-12-01T10:00:00Z", cpu=5000, mem=6000, gpu=5000, ux=6000, ai=6001)
ANSWER = detail(21, "Google", "Pixel 9", 5, "2026-12-02T10:00:00Z", cpu=6000, mem=6000, gpu=7000, ux=6000, ai=6245, soc="Tensor G4")
CHALLENGER["highlights"] = [{"text": "Faster than the Samsung Galaxy A15 5G", "inline": "faster than the Samsung Galaxy A15 5G", "kind": "giant"}]
CHALLENGER["answers"] = [{"answer": _ref(ANSWER), "challenge": _ref(CHALLENGER), "challengerWon": False,
                          "text": "The Pixel 9 took your challenge and won: 31,245 to your 28,001. Rematch?"}]
ANSWER["highlights"] = [{"text": "The fastest phone tested", "inline": "the fastest phone tested", "kind": "board"},
                        {"text": "The fastest Pixel 9 tested", "inline": "the fastest Pixel 9 tested", "kind": "model"}]
ANSWER["challenge"] = {
    "opponent": _ref(CHALLENGER), "won": True, "margin": 0.1158,
    "sections": [{"key": k, "title": k.upper(), "mine": m, "theirs": t} for k, m, t in
                 (("cpu", 6000, 5000), ("mem", 6000, 6000), ("gpu", 7000, 5000), ("ux", 6000, 6000), ("ai", 6245, 6001))],
    "headline": "You beat the Samsung Galaxy A55 by 11%", "detail": "31,245 to 28,001. Faster in CPU speed, graphics and AI."}


def build(links: bool):
    tmp = Path(tempfile.mkdtemp(prefix="thweb-challenge-"))
    api = FakeApi([CHALLENGER, ANSWER], 5, STRESS, STAMPS)
    site = load_site(api, ROOT / "data", log=lambda *a: None)
    cfg = Config(origin="https://example.test", base_path="", api="", out=tmp / "dist", cache=tmp / "cache",
                 noindex=False, max_pairs=5000, challenge_links=links)
    builder = Builder(cfg, log=lambda *a: None)
    builder.build(site)
    return tmp, builder


class ChallengePagesTest(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.tmp, cls.builder = build(links=False)
        cls.tmp2, cls.with_links = build(links=True)

    @classmethod
    def tearDownClass(cls):
        shutil.rmtree(cls.tmp, ignore_errors=True)
        shutil.rmtree(cls.tmp2, ignore_errors=True)

    def test_the_best_lines_show_and_go_into_the_share_text(self):
        page = text(self.builder, "/run/21/")
        self.assertIn('<li class="top">The fastest phone tested</li>', page)
        self.assertIn("<li>The fastest Pixel 9 tested</li>", page)
        self.assertIn("on the ThermoHammer benchmark — the fastest phone tested. Can your phone beat it?", page)

    def test_the_answer_shows_its_duel_told_from_outside(self):
        page = text(self.builder, "/run/21/")
        self.assertIn("The Google Pixel 9 beat the Samsung Galaxy A55 by 11%", page)
        self.assertIn("Faster in CPU speed, graphics and AI.", page)
        self.assertIn('href="/run/20/"', page)
        self.assertNotIn("You beat", page)

    def test_the_challenger_lists_who_took_it(self):
        page = text(self.builder, "/run/20/")
        self.assertIn("Who took this challenge", page)
        self.assertIn("beat it", page)
        self.assertIn('href="/run/21/"', page)

    def test_google_play_carries_the_challenge(self):
        page = text(self.builder, "/run/20/")
        self.assertIn("referrer=utm_source%3Dthermohammer.gtgroup.dev%26utm_medium%3Dchallenge%26utm_content%3Dchallenge_20", page)

    def test_take_the_challenge_only_once_the_apps_know_the_link(self):
        self.assertNotIn("Take the challenge", text(self.builder, "/run/20/"))
        page = text(self.with_links, "/run/20/")
        self.assertIn('href="thermohammer://challenge/20"', page)
        self.assertIn("intent://challenge/20#Intent;scheme=thermohammer;package=com.granturismo.thermohammer;", page)


if __name__ == "__main__":
    unittest.main()

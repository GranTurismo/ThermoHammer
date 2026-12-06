"""The store links carry where on the site the tap came from, and device pages are titled for what people search.
Built from made-up API answers (no network).

Run: .venv/bin/python -m unittest discover -s tests
"""
import re
import shutil
import unittest

from test_challenges import build
from test_versions import text


class StoreLinksTest(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.tmp, cls.builder = build(links=False)

    @classmethod
    def tearDownClass(cls):
        shutil.rmtree(cls.tmp, ignore_errors=True)

    def test_home_buttons_and_footer_are_tagged_apart(self):
        home = text(self.builder, "/")
        self.assertIn("referrer=utm_source%3Dthermohammer.gtgroup.dev%26utm_medium%3Dsite%26utm_campaign%3Dhome", home)
        self.assertIn("utm_campaign%3Dfooter", home)
        self.assertIn("apps.microsoft.com/detail/9MTR6W70JP79?cid=site-home", home)
        self.assertIn("apps.microsoft.com/detail/9MTR6W70JP79?cid=site-footer", home)

    def test_a_run_page_keeps_its_challenge_link_and_tags_only_the_footer(self):
        page = text(self.builder, "/run/20/")
        self.assertIn("utm_medium%3Dchallenge%26utm_content%3Dchallenge_20", page)
        self.assertIn("utm_campaign%3Dfooter", page)
        # the install-referrer reader only looks for utm_content=challenge_<id>: a site tag must never carry one
        for tag in re.findall(r"referrer=([^\"&]+)", page):
            if "utm_medium%3Dsite" in tag:
                self.assertNotIn("challenge_", tag)

    def test_apple_link_stays_clean(self):
        self.assertIn('href="https://apps.apple.com/app/thermohammer/id6791439615"', text(self.builder, "/"))

    def test_device_pages_are_titled_for_search(self):
        page = text(self.builder, "/devices/google-pixel-9/")
        title = re.search(r"<title>(.*?)</title>", page).group(1)
        self.assertIn("benchmark score", title)
        self.assertIn("Google Pixel 9", title)
        self.assertIn("benchmark score", page.split("<h1>", 1)[1].split("</section>", 1)[0])


if __name__ == "__main__":
    unittest.main()

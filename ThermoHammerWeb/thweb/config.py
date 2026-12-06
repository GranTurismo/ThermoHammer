"""Where the site lives and where its data comes from. Everything can be overridden from the environment."""
from __future__ import annotations

import os
from dataclasses import dataclass
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent


@dataclass(frozen=True)
class Config:
    origin: str          # scheme + host the pages are served from, no trailing slash
    base_path: str       # "" at the root of a host, or "/something" when the site lives in a folder
    api: str             # the leaderboard API
    out: Path            # where the finished site is written
    cache: Path          # API answers and rendered share images
    noindex: bool        # a preview copy: every page asks search engines to stay away
    max_pairs: int       # most comparison pages to make
    challenge_links: bool = False  # run pages offer "Take the challenge" into the app (apps 2.3 and later know the link)

    @property
    def site_url(self) -> str:
        return self.origin + self.base_path

    def url(self, path: str = "/") -> str:
        """A link inside the site, e.g. url('/leaderboard/')."""
        if not path.startswith("/"):
            path = "/" + path
        return self.base_path + path

    def abs_url(self, path: str = "/") -> str:
        return self.origin + self.url(path)

    # links that do not depend on where the site is hosted
    play_url = "https://play.google.com/store/apps/details?id=com.granturismo.thermohammer"
    appstore_url = "https://apps.apple.com/app/thermohammer/id6791439615"
    appstore_id = "6791439615"
    msstore_url = "https://apps.microsoft.com/detail/9MTR6W70JP79"
    privacy_url = "https://gtgroup.dev/thpolicy.html"
    support_url = "https://gtgroup.dev/thermohammer.html"
    support_email = "kupatadze2000@outlook.com"
    publisher = "GranTurismo Group"
    android_package = "com.granturismo.thermohammer"

    def play_link(self, where: str = "site") -> str:
        """Google Play, tagged with the page the tap came from. Play Console's UTM-source report and Google Analytics' first
        user source then show what the site brings in (untagged, those installs read as "direct"). The app only looks for
        utm_content=challenge_{id} in the referrer, so any other tag is ignored."""
        from urllib.parse import quote
        referrer = f"utm_source=thermohammer.gtgroup.dev&utm_medium=site&utm_campaign={where}"
        return f"{self.play_url}&referrer={quote(referrer, safe='')}"

    def msstore_link(self, where: str = "site") -> str:
        """The Microsoft Store page with a campaign id: Partner Center's acquisitions report breaks installs down by it."""
        return f"{self.msstore_url}?cid=site-{where}"

    def challenge_play_url(self, run_id: int) -> str:
        """Google Play, carrying the run whose challenge this is: the app reads it from the install referrer."""
        from urllib.parse import quote
        referrer = f"utm_source=thermohammer.gtgroup.dev&utm_medium=challenge&utm_content=challenge_{run_id}"
        return f"{self.play_url}&referrer={quote(referrer, safe='')}"

    @staticmethod
    def challenge_app_url(run_id: int) -> str:
        """Opens the challenge in an installed app (iPhone, iPad, Mac, Windows)."""
        return f"thermohammer://challenge/{run_id}"

    def challenge_intent_url(self, run_id: int) -> str:
        """Android: opens the challenge in the app, or Google Play (with the challenge) when it isn't installed."""
        from urllib.parse import quote
        return (f"intent://challenge/{run_id}#Intent;scheme=thermohammer;package={self.android_package};"
                f"S.browser_fallback_url={quote(self.challenge_play_url(run_id), safe='')};end")


def load() -> Config:
    env = os.environ
    return Config(
        origin=env.get("TH_SITE_ORIGIN", "https://thermohammer.gtgroup.dev").rstrip("/"),
        base_path=env.get("TH_BASE_PATH", "").rstrip("/"),
        api=env.get("THAPI_URL", "https://thapi.gtgroup.dev").rstrip("/"),
        out=Path(env.get("TH_OUT", ROOT / "dist")),
        cache=Path(env.get("TH_CACHE", ROOT / ".cache")),
        noindex=env.get("TH_NOINDEX", "") not in ("", "0", "false"),
        max_pairs=int(env.get("TH_MAX_PAIRS", "5000")),
        challenge_links=env.get("TH_CHALLENGE_LINKS", "") not in ("", "0", "false"),
    )

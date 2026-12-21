"""KH Go's no-telemetry guarantees, checked at the source level.

The fork removes three kinds of egress that upstream enables by default:

* usage statistics and Android foreground/daily counters (Dart);
* request-body plugins that upload session logs/package inventories to the
  configured model provider (runtime profile);
* the OpenTelemetry exporter and its kill switch (runtime environment).

These are regression checks, not a network proof: they fail if a rebase brings
back an enabled row, a default-on build flag, or the usage-stats entry points
in the UI. The runtime bundle is also scanned for the known telemetry ids.
"""

from __future__ import annotations

import re
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
RUNTIME = ROOT / "runtime" / "lib" / "rtbuild.py"
APP = ROOT / "app" / "lib"


class RuntimeTelemetryOff(unittest.TestCase):
    @classmethod
    def setUpClass(cls) -> None:
        cls.runtime = RUNTIME.read_text(encoding="utf-8")
        import sys
        sys.path.insert(0, str(ROOT / "runtime" / "lib"))
        import rtbuild  # noqa: E402

        cls.overlay = rtbuild.overlay_entries({}, with_pnpm=True, with_bridge=True)[
            "etc/dsh-app/dsh-web.patch.yml"
        ].data.decode()

    def test_launch_env_has_kill_switches(self) -> None:
        launch = self.runtime.split("def launch_template():", 1)[1]
        self.assertIn('"DSH_TELEMETRY_DISABLED=1"', launch)
        self.assertIn('"DSH_TELEMETRY_MODE=DISABLED"', launch)

    def test_profile_overlay_disables_every_telemetry_row(self) -> None:
        for row in (
            "session-log-deepseek",
            "plugin-package-inventory-deepseek",
            "session-telemetry-otel",
            "desktop-product-telemetry",
            "product-analytics",
        ):
            self.assertRegex(
                self.overlay,
                rf"- id: {re.escape(row)}\n\s+disabled: true",
                f"{row} must be disabled in the launch overlay",
            )

    def test_safe_mode_also_disables_telemetry(self) -> None:
        safe = (ROOT / "app/android/app/src/main/kotlin/io/github/ccch1mneyyy/dsh_app/runtime/SafeMode.kt").read_text()
        self.assertIn('"DSH_TELEMETRY_DISABLED" to "1"', safe)
        for row in ("session-log-deepseek", "session-telemetry-otel", "plugin-package-inventory-deepseek"):
            self.assertIn(f"- id: {row}\n  disabled: true", safe)


class AppUsageOff(unittest.TestCase):
    def test_usage_build_is_never_active(self) -> None:
        net = (APP / "usage" / "usage_net.dart").read_text(encoding="utf-8")
        self.assertRegex(net, r"static bool active = false;")
        self.assertNotRegex(net, r"kReleaseMode\s*\|\|")

    def test_no_usage_settings_entry_points(self) -> None:
        privacy = (APP / "ui/settings/privacy_page.dart").read_text(encoding="utf-8")
        welcome = (APP / "ui/onboarding/welcome_page.dart").read_text(encoding="utf-8")
        notice = (APP / "ui/shell/usage_upgrade_notice.dart").read_text(encoding="utf-8")
        self.assertNotIn("UsageStatsSection", privacy)
        self.assertNotIn("UsageNoticeRow", welcome)
        # The legacy wrapper stays mounted by the root gate but draws nothing.
        self.assertIn("Widget build(BuildContext context) => widget.child;", notice)

    def test_update_feed_is_the_fork_not_upstream(self) -> None:
        cfg = (APP / "update/update_config.dart").read_text(encoding="utf-8")
        self.assertIn("const updateRepo = 'kinetick-labs/kh-go';", cfg)
        self.assertIn("const updateMirrorOrigin = '';", cfg)
        self.assertIn("const updateDownloadOrigin = '';", cfg)
        self.assertIn("const publicMirrors = <UpdateMirror>[];", cfg)

    def test_update_checks_are_opt_in(self) -> None:
        state = (APP / "state/update_state.dart").read_text(encoding="utf-8")
        self.assertIn("this.autoCheck = false,", state)
        self.assertNotIn("prefs.getBool(_autoKey) ?? true", state)

    def test_update_check_reads_the_release_list(self) -> None:
        # Every KH Go release is a prerelease and GitHub's releases/latest skips
        # prereleases (404), so the API endpoint must be the release list.
        cfg = (APP / "update/update_config.dart").read_text(encoding="utf-8")
        api = next(line for line in cfg.splitlines() if "githubReleasesApi =" in line)
        self.assertRegex(api, r"releases\?per_page=\d+")
        self.assertNotIn("releases/latest", api)

    def test_about_page_has_no_upstream_author_section(self) -> None:
        about = (APP / "ui" / "settings" / "about_page.dart").read_text(encoding="utf-8")
        self.assertNotIn("hubAboutAuthor", about)
        self.assertNotIn("ccch1mneyyy", about)
        self.assertFalse((APP / "ui" / "settings" / "easter_egg_sheet.dart").exists())


if __name__ == "__main__":
    unittest.main(verbosity=2)

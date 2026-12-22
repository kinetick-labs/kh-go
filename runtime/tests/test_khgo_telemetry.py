"""KH Go must not carry or deliver telemetry (regression tests)."""
import pathlib
import re
import sys

ROOT = pathlib.Path(__file__).resolve().parents[2]
RUNTIME = ROOT / "runtime"
sys.path.insert(0, str(RUNTIME / "lib"))
import rtbuild  # noqa: E402

ACTIVE_DIRS = [
    ROOT / "app" / "lib",
    ROOT / "app" / "android" / "app" / "src" / "main",
    ROOT / "app" / "ios" / "Runner",
    ROOT / "app" / "ohos" / "entry" / "src" / "main",
    ROOT / "services" / "share-worker" / "src",
    RUNTIME / "bridge" / "dsh-go-bridge" / "lib",
    RUNTIME / "lib",
    RUNTIME / "boot",
    RUNTIME / "agent-host",
    RUNTIME / "direct",
]
FORBIDDEN_ENV = (
    "KH_TELEMETRY_DISABLED",
    "DSH_TELEMETRY_DISABLED",
    "KH_TELEMETRY_MODE",
    "DSH_TELEMETRY_MODE",
)
TELEMETRY_IDS = (
    "session-telemetry-otel",
    "host-product-telemetry-otel",
    "host-product-telemetry",
    "client-product-analytics",
    "anonymous-user-id",
    "session-log-deepseek",
    "plugin-package-inventory-deepseek",
)
TEXT_SUFFIXES = {".dart", ".kt", ".java", ".swift", ".ets", ".ts", ".js", ".mjs", ".py", ".sh", ".yml", ".yaml", ".json", ".go", ".rc"}


def iter_text(path):
    for p in path.rglob("*"):
        if p.is_file() and p.suffix in TEXT_SUFFIXES and "node_modules" not in p.parts:
            yield p


def test_usage_endpoint_files_are_gone():
    for rel in (
        "services/share-worker/src/usage.ts",
        "services/share-worker/src/usage-v4.ts",
        "services/share-worker/scripts/usage-v4-report.py",
        "runtime/bridge/dsh-go-bridge/lib/usage.js",
    ):
        assert not (ROOT / rel).exists(), rel
    index = (ROOT / "services/share-worker/src/index.ts").read_text(encoding="utf-8")
    for path in ("/api/usage/v1", "/api/usage/v4"):
        assert path not in index
    assert "usageV4" not in index and "from './usage'" not in index


def test_no_app_usage_feature_or_native_channel():
    assert not (ROOT / "app" / "lib" / "usage").exists()
    assert not (ROOT / "app" / "test" / "usage").exists()
    assert not (ROOT / "app" / "ios" / "Runner" / "UsageChannel.swift").exists()
    assert not (ROOT / "app" / "ohos" / "entry" / "src" / "main" / "ets" / "plugins" / "UsagePlugin.ets").exists()
    assert not (ROOT / "app" / "android" / "app" / "src" / "main" / "kotlin" / "io" / "github" / "ccch1mneyyy" / "dsh_app" / "usage").exists()
    for path in iter_text(ROOT / "app" / "lib"):
        text = path.read_text(encoding="utf-8", errors="ignore")
        assert "usage_stats" not in text and not re.search(r"\bUsageStats\b", text) and "dsh/usage" not in text, path


def test_no_telemetry_plugins_or_env_switches_in_active_code():
    for directory in ACTIVE_DIRS:
        if not directory.exists():
            continue
        for path in iter_text(directory):
            if path.name == "rtbuild.py":
                continue
            text = path.read_text(encoding="utf-8", errors="ignore")
            for env in FORBIDDEN_ENV:
                assert env not in text, f"{env} in {path}"
            for ident in TELEMETRY_IDS:
                assert ident not in text, f"{ident} in {path}"


def test_share_worker_has_no_usage_bindings_or_install_report():
    wrangler = (ROOT / "services/share-worker/wrangler.jsonc").read_text(encoding="utf-8")
    assert '"USAGE"' not in wrangler and '"USAGE_V4"' not in wrangler and "USAGE_LIMIT" not in wrangler
    for name in ("dshgo_usage", "dshgo_usage_v4"):
        assert name not in wrangler
    env_ts = (ROOT / "services/share-worker/src/env.ts").read_text(encoding="utf-8")
    assert "USAGE?:" not in env_ts and "USAGE_V4" not in env_ts and "USAGE_LIMIT" not in env_ts
    market = (ROOT / "services/share-worker/src/market-stats.ts").read_text(encoding="utf-8")
    assert "handleInstall" not in market and "/install" not in market
    assert "X-Market-Client-Telemetry" not in market
    workshop = (ROOT / "services/share-worker/src/workshop.ts").read_text(encoding="utf-8")
    assert "recordPassiveWorkshopDownload" not in workshop
    assert "X-Market-Client-Telemetry" not in workshop


def test_bridge_has_no_usage_collect_route():
    bridge = RUNTIME / "bridge" / "dsh-go-bridge"
    assert not (bridge / "lib" / "usage.js").exists()
    pkg = (bridge / "package.json").read_text(encoding="utf-8")
    assert "lib/usage.js" not in pkg
    for path in iter_text(bridge / "lib"):
        text = path.read_text(encoding="utf-8", errors="ignore")
        assert "v1/usage/collect" not in text, path
        assert "createUsage" not in text, path


def test_runtime_drops_any_telemetry_package():
    for scope in ("@deepseek-ai", "@kinetick-labs"):
        for prefix in ("dsh-", "kh-"):
            for name in sorted(rtbuild.TELEMETRY_PACKAGES):
                rel = f"node_modules/{scope}/{prefix}{name}/lib/index.js"
                assert rtbuild.dsh_drop_reason(rel, "arm64-v8a", True) == "telemetry-package", rel
    assert rtbuild.dsh_drop_reason("node_modules/@kinetick-labs/kh-session/package.json", "arm64-v8a", True) != "telemetry-package"
    assert rtbuild.dsh_drop_reason("node_modules/@earendil-works/pi-telemetry/package.json", "arm64-v8a", True) == "telemetry-package"
    assert rtbuild.dsh_drop_reason("node_modules/@earendil-works/pi-ai/dist/telemetry.js", "arm64-v8a", True) == "telemetry-package"
    assert rtbuild.dsh_drop_reason("node_modules/@earendil-works/pi-ai/dist/index.js", "arm64-v8a", True) != "telemetry-package"


def test_packaged_runtime_has_no_telemetry_plugins():
    tar_path = RUNTIME / "out" / "arm64-v8a" / "assets" / "runtime" / "rootfs-arm64-v8a.tar.xz"
    if not tar_path.exists():
        return
    import tarfile
    with tarfile.open(tar_path, "r:xz") as tar:
        for member in tar:
            low = member.name.lower()
            for ident in TELEMETRY_IDS:
                assert ident not in low, member.name
            assert "dsh-otel" not in low, member.name


def test_packaged_manifest_has_no_telemetry_switches():
    manifest_path = RUNTIME / "out" / "arm64-v8a" / "assets" / "runtime" / "manifest.json"
    if not manifest_path.exists():
        return
    import json
    manifest = json.loads(manifest_path.read_text(encoding="utf-8"))
    assert manifest.get("khVersion"), "manifest must carry khVersion"
    assert "dshVersion" not in manifest or manifest.get("dshVersion") == manifest.get("khVersion")
    argv = manifest.get("launch", {}).get("argv", [])
    for env in FORBIDDEN_ENV:
        assert not any(item.startswith(env + "=") for item in argv), env
    assert "KH_HOME=/root/.kh" in argv
    assert not any("dsh web" in item for item in argv), argv[-1]
    assert any("kh web" in item for item in argv), argv[-1]
    launch = json.dumps(manifest.get("launch", {}))
    for env in FORBIDDEN_ENV:
        assert env not in launch, env


def test_packaged_runtime_has_no_telemetry_switches_and_uses_kh_layout():
    tar_path = RUNTIME / "out" / "arm64-v8a" / "assets" / "runtime" / "rootfs-arm64-v8a.tar.xz"
    if not tar_path.exists():
        return
    import tarfile
    with tarfile.open(tar_path, "r:xz") as tar:
        names = set(tar.getnames())
        assert "usr/local/bin/kh" in names
        assert "opt/kh/lib/bin.js" in names
        assert "etc/kh-app/runtime.json" in names
        assert "etc/profile.d/kh-app.sh" in names
        assert "usr/local/bin/dsh" not in names
        assert not any(n.startswith("opt/dsh/") for n in names)
        for name in ("usr/local/bin/kh", "etc/profile.d/kh-app.sh", "opt/kh-go/local-web.mjs",
                     "opt/kh-go/boot-cache.mjs", "etc/kh-app/kh-web.patch.yml"):
            member = tar.getmember(name)
            data = tar.extractfile(member).read().decode("utf-8", errors="ignore")
            for env in FORBIDDEN_ENV:
                assert env not in data, f"{env} in {name}"
            for ident in TELEMETRY_IDS:
                assert ident not in data, f"{ident} in {name}"
        wrapper = tar.extractfile(tar.getmember("usr/local/bin/kh")).read().decode()
        assert "/opt/kh/lib/bin.js" in wrapper
        assert "dsh web" not in wrapper and "kh web" in wrapper
        env_sh = tar.extractfile(tar.getmember("etc/profile.d/kh-app.sh")).read().decode()
        assert "KH_HOME" in env_sh and "/root/.kh" in env_sh


def test_pi_telemetry_is_not_packaged():
    tar_path = RUNTIME / "out" / "arm64-v8a" / "assets" / "runtime" / "rootfs-arm64-v8a.tar.xz"
    if not tar_path.exists():
        return
    import tarfile
    with tarfile.open(tar_path, "r:xz") as tar:
        names = tar.getnames()
        assert not any("@earendil-works/pi-telemetry" in name for name in names)
        assert not any(name.endswith("/@earendil-works/pi-ai/dist/telemetry.js") for name in names)
        for name in ("opt/kh/node_modules/.modules.yaml", "opt/kh/node_modules/.pnpm/lock.yaml", "opt/kh/pnpm-lock.yaml", "opt/kh/node_modules/@earendil-works/pi-ai/README.md"):
            metadata = tar.extractfile(name).read().decode()
            assert "@earendil-works/pi-telemetry" not in metadata, name
            assert "## Telemetry" not in metadata, name
        models = tar.extractfile("opt/kh/node_modules/@earendil-works/pi-ai/dist/models.js").read().decode()
        assert "telemetry" not in models
        assert "observeModelRequest" not in models
        assert "AI_TELEMETRY_SCHEMA" not in models
        options = tar.extractfile("opt/kh/node_modules/@earendil-works/pi-ai/dist/api/simple-options.js").read().decode()
        assert "telemetry" not in options
        package = tar.extractfile("opt/kh/node_modules/@earendil-works/pi-ai/package.json").read().decode()
        assert "@earendil-works/pi-telemetry" not in package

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
    import inspect
    names = [name for name, fn in sorted(globals().items())
             if name.startswith("test_") and inspect.isfunction(fn)]
    for name in names:
        globals()[name]()
        print(f"PASS {name}")
    print(f"{len(names)} passed")

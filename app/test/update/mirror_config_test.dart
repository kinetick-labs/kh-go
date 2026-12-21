// Update sources without a beta channel token: compare our release feed and
// GitHub, with accelerators as a last resort. Never use go.chimneys.ai here.
// The copy can be moved or dropped at build time
// (DSH_UPDATE_MIRROR).

import 'dart:convert';

import 'package:dsh_app/update/checker.dart';
import 'package:dsh_app/update/release.dart';
import 'package:dsh_app/update/update_config.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support.dart';

const _api = 'https://api.github.com/repos/kinetick-labs/kh-go/releases?per_page=30';
const _apk = 'dsh-go-0.9.0-arm64.apk';
const _githubApk = 'https://github.com/kinetick-labs/kh-go/releases/download/v0.9.0/$_apk';
const _manifest = 'https://github.com/kinetick-labs/kh-go/releases/latest/download/update.json';
const _mirror = 'https://dl.example.com';
const _mirrorFeed = '$_mirror/update.json';
const _mirrorApk = '$_mirror/download/0.9.0/$_apk';
const _accelerators = 'https://ghfast.top/,https://gh-proxy.com/';

void main() {
  group('KH Go defaults', () {
    final sources = buildUpdateSources();

    test('GitHub only: no mirror, no accelerators, nothing on go.chimneys.ai or dl.chimneys.ai', () {
      expect(sources.channel, isNull);
      expect(sources.feed, isNull);
      expect(sources.mirrors.map((m) => m.id), ['github']);
      final endpoints = sources.metadataEndpoints();
      expect(endpoints.map((e) => e.id), ['manifest:github', 'api']);
      expect(endpoints.map((e) => e.url.toString()), [_manifest, _api]);
      expect(endpoints.every((e) => e.headers.isEmpty), isTrue);
      final urls = sources.downloadUrls([Uri.parse(_githubApk)]);
      expect(urls.map((u) => u.url.toString()), [_githubApk]);
      expect(urls.single.label, 'GitHub');
      expect(urls.every((u) => u.headers.isEmpty), isTrue);
      expect([for (final e in endpoints) e.url.host], isNot(contains('go.chimneys.ai')));
      expect([for (final e in endpoints) e.url.host], isNot(contains('dl.chimneys.ai')));
    });

    test('the shipped configuration is the same with no token', () {
      final shipped = defaultUpdateSources();
      expect(shipped.channel, isNull);
      expect(shipped.feed, isNull);
      expect(shipped.metadataEndpoints().map((e) => e.id), sources.metadataEndpoints().map((e) => e.id));
      expect(shipped.mirrors.map((m) => m.id), sources.mirrors.map((m) => m.id));
    });

    test('preference cannot invent an official source', () {
      expect(sources.metadataEndpoints(preferred: 'api').map((e) => e.id), ['manifest:github', 'api']);
    });

    test('GitHub update.json and the API agree', () async {
      final manifest = jsonEncode({
        'schema': 1,
        'version': '0.9.0+1021518',
        'tag': 'v0.9.0',
        'assets': {
          'arm64': {'name': _apk, 'size': 185254217, 'sha256': '1c' * 32, 'url': _githubApk},
        },
      });
      final http = FakeHttp({_manifest: (_, _) => textResponse(manifest)});
      final result = await UpdateChecker(http: http, sources: sources).check();
      expect(http.urls, [_manifest]);
      final found = result as CheckFound;
      expect(found.endpoint.id, 'manifest:github');
      final urls = sources.downloadUrls([found.release.apks[ApkFlavor.arm64]!.url]);
      expect(urls.map((u) => u.url.toString()).first, _githubApk);
    });

    test('GitHub down: the API answers, without a mirror request', () async {
      final http = FakeHttp({_api: (_, _) => textResponse(fixture('github_release.json'))});
      final result = await UpdateChecker(http: http, sources: sources).check();
      expect(http.urls, [_manifest, _api]);
      expect((result as CheckFound).endpoint.id, 'api');
    });
  });

  group('explicit mirror and accelerators still work', () {
    final sources = buildUpdateSources(mirror: _mirror, accelerators: _accelerators);

    test('mirror feed first, then GitHub, then accelerators', () {
      expect(sources.feed.toString(), _mirrorFeed);
      expect(sources.mirrors.map((m) => m.id), ['dshgo', 'github', 'custom0', 'custom1']);
      final urls = sources.downloadUrls([Uri.parse(_githubApk)]);
      expect(urls.map((u) => u.url.toString()), [
        _mirrorApk,
        _githubApk,
        'https://ghfast.top/$_githubApk',
        'https://gh-proxy.com/$_githubApk',
      ]);
      expect(urls.first.label, 'dl.example.com');
    });

    test('a manifest from the mirror: its URL first, no duplicate', () {
      final urls = sources.downloadUrls([Uri.parse(_mirrorApk), Uri.parse(_githubApk)]);
      expect(urls.map((u) => u.url.toString()).take(2), [_mirrorApk, _githubApk]);
    });

    test('whatever worked last still moves to the front', () {
      final urls = sources.downloadUrls([Uri.parse(_githubApk)], preferredMirror: 'github');
      expect(urls.first.url.toString(), _githubApk);
      expect(urls[1].url.toString(), _mirrorApk);
    });

    test('checksums go through the mirror too', () {
      final sums = githubReleaseAsset('v0.9.0', checksumsName);
      expect(sources.downloadUrls([sums]).first.url.toString(), '$_mirror/download/0.9.0/SHA256SUMS');
    });

    test('the configured feed answers when GitHub is down', () async {
      final manifest = jsonEncode({
        'schema': 1,
        'version': '0.9.0+1021518',
        'tag': 'v0.9.0',
        'assets': {
          'arm64': {'name': _apk, 'size': 185254217, 'sha256': '1c' * 32, 'url': _mirrorApk},
        },
      });
      final http = FakeHttp({_mirrorFeed: (_, _) => textResponse(manifest)});
      final result = await UpdateChecker(http: http, sources: sources).check();
      expect(http.urls, [_mirrorFeed, _manifest, _api]);
      final found = result as CheckFound;
      expect(found.endpoint.id, 'feed');
      expect(found.release.apks[ApkFlavor.arm64]!.url.toString(), _mirrorApk);
    });
  });

  group('the mirror only maps tagged release files', () {
    final mirror = UpdateMirror.selfHosted(_mirror);

    test('tag → version directory', () {
      expect(
        mirror.rewrite(githubReleaseAsset('v1.3.0-beta.1', 'dsh-go-1.3.0-beta.1-x64.apk')).toString(),
        '$_mirror/download/1.3.0-beta.1/dsh-go-1.3.0-beta.1-x64.apk',
      );
    });

    test('nothing else', () {
      expect(mirror.rewrite(githubLatestAsset(updateManifestName)), isNull);
      expect(mirror.rewrite(githubReleaseAsset('0.9.0', _apk)), isNull);
      expect(mirror.rewrite(Uri.parse('https://github.com/someone/else/releases/download/v1.0.0/a.apk')), isNull);
      expect(mirror.rewrite(Uri.parse(_mirrorApk)), isNull);
    });
  });

  group('overrides', () {
    test('another feed; downloads still try GitHub first without a mirror', () {
      final sources = buildUpdateSources(feed: 'https://update.example.com/dsh/update.json');
      expect(sources.feed.toString(), 'https://update.example.com/dsh/update.json');
      expect(sources.metadataEndpoints().first.id, 'feed');
      expect(sources.mirrors.first.id, 'github');
      expect(buildUpdateSources(feed: '').feed, isNull);
      expect(buildUpdateSources(mirror: _mirror, feed: '').feed, isNull);
    });

    test('no mirror at all: GitHub only', () {
      final sources = buildUpdateSources(mirror: '');
      expect(sources.feed, isNull);
      expect(sources.mirrors.map((m) => m.id), ['github']);
      expect(sources.metadataEndpoints().map((e) => e.id), ['manifest:github', 'api']);
    });

    test('accelerators replaced or dropped', () {
      expect(buildUpdateSources(accelerators: 'https://a.example/').mirrors.map((m) => m.id), [
        'github',
        'custom0',
      ]);
      expect(buildUpdateSources(accelerators: '').mirrors.map((m) => m.id), ['github']);
    });
  });

  group('KH Go Run preview track (DSH_UPDATE_CHANNEL=run)', () {
    const runFeed = 'https://dl.chimneys.ai/run/update.json';
    const runApk = 'https://dl.chimneys.ai/run/1.6.2-run.1/dsh-run-1.6.2-run.1-arm64.apk';
    final sources = buildUpdateSources(
      updateChannel: 'run',
      channelToken: 'dshc_should_be_ignored',
      mirror: 'https://dl.chimneys.ai',
    );

    test('the shipped run track is inert without a configured mirror', () {
      final shipped = buildUpdateSources(updateChannel: 'run', channelToken: 'dshc_should_be_ignored');
      expect(shipped.channel, isNull);
      expect(shipped.feed, isNull);
      expect(shipped.useGithubApi, isFalse);
      expect(shipped.mirrors, isEmpty);
      expect(shipped.metadataEndpoints(), isEmpty);
    });

    test('asks only dl.chimneys.ai/run/update.json; never GitHub, mirrors, or beta channel', () {
      expect(sources.channel, isNull);
      expect(sources.feed.toString(), runFeed);
      expect(sources.useGithubApi, isFalse);
      expect(sources.mirrors, isEmpty);
      final endpoints = sources.metadataEndpoints();
      expect(endpoints.map((e) => e.id), ['feed']);
      expect(endpoints.single.url.toString(), runFeed);
      expect(endpoints.single.headers, isEmpty);
    });

    test('downloads only the run APK URL and drops any GitHub fallback URL', () {
      final urls = sources.downloadUrls([Uri.parse(runApk), Uri.parse(_githubApk)]);
      expect(urls.map((u) => u.url.toString()), [runApk]);
      expect(urls.single.label, 'dl.chimneys.ai');
      expect(urls.single.headers, isEmpty);
    });

    test('checker reads the run feed only and fails cleanly without falling back to GitHub', () async {
      final manifest = jsonEncode({
        'schema': 1,
        'channel': 'run',
        'version': '1.6.2-run.1+12052130',
        'tag': 'v1.6.2-run.1',
        'title': 'KH Go Run 1.6.2-run.1',
        'assets': {
          'arm64': {
            'name': 'dsh-run-1.6.2-run.1-arm64.apk',
            'size': 220000000,
            'sha256': '2a' * 32,
            'url': runApk,
          },
        },
      });
      final http = FakeHttp({runFeed: (_, _) => textResponse(manifest), _manifest: (_, _) => textResponse(fixture('update.json'))});
      final result = await UpdateChecker(http: http, sources: sources).check();
      expect(http.urls, [runFeed]);
      final found = result as CheckFound;
      expect(found.endpoint.id, 'feed');
      expect(found.release.version.toString(), '1.6.2-run.1+12052130');
      expect(found.release.apks[ApkFlavor.arm64]!.url.toString(), runApk);

      final down = FakeHttp({runFeed: (_, _) => textResponse('nope', status: 404), _manifest: (_, _) => textResponse(fixture('update.json'))});
      final failed = await UpdateChecker(http: down, sources: sources).check();
      expect(down.urls, [runFeed]);
      expect((failed as CheckFailed).failure, CheckFailure.noRelease);
    });

    test('honors mirror and feed overrides', () {
      expect(buildUpdateSources(updateChannel: 'run', mirror: '$_mirror/').feed.toString(), '$_mirror/run/update.json');
      expect(
        buildUpdateSources(updateChannel: 'run', feed: 'https://custom.example/run.json').feed.toString(),
        'https://custom.example/run.json',
      );
    });
  });
}

/// Where in-app updates come from. Everything network-facing about updates is
/// configured here; the conventions and trade-offs are in `docs/release.md`.
///
/// KH Go checks this fork's GitHub releases only: no hosted mirror, no beta
/// channel, no public accelerators. The build-time overrides below remain for
/// test builds and forks that want to host their own copy.
library;

/// GitHub repository the releases live in.
const updateRepo = 'kinetick-labs/kh-go';

/// The REST API's release list: tag, notes, assets with sizes and SHA-256
/// digests. A list, not `releases/latest`: GitHub's "latest" skips
/// prereleases, and every KH Go release is a prerelease, so `releases/latest`
/// is a 404 here. Unauthenticated: 60 requests per hour per IP.
final githubReleasesApi = Uri.parse('https://api.github.com/repos/$updateRepo/releases?per_page=30');

/// The latest release's page, for "open in browser".
final githubReleasesPage = Uri.parse('https://github.com/$updateRepo/releases/latest');

/// A file attached to the latest release. github.com redirects to the asset
/// CDN; not rate limited like the API and reachable through download mirrors.
Uri githubLatestAsset(String name) => Uri.parse('https://github.com/$updateRepo/releases/latest/download/$name');

/// A file attached to the release tagged [tag].
Uri githubReleaseAsset(String tag, String name) =>
    Uri.parse('https://github.com/$updateRepo/releases/download/$tag/$name');

/// KH Go has no hosted mirror: updates come from this fork's GitHub releases
/// only. Keeping both origins empty also avoids accidentally inheriting the
/// upstream services' beta/update feeds when rebasing.
const updateMirrorOrigin = '';

/// No public copy of release files either; see [updateMirrorOrigin].
const updateDownloadOrigin = '';

/// Standalone preview track (`KH Go Run`): inert while [updateMirrorOrigin] is
/// empty, kept so a fork that hosts its own copy can switch the track back on.
const runUpdateChannel = 'run';
const runUpdateFeedPath = '/run/$updateManifestName';

/// The beta channel: `<origin>/beta/update.json` and `<origin>/beta/<version>/<file>`,
/// both behind `Authorization: Bearer <token>`. The token is compiled into beta
/// builds; it only ever goes to [origin] over HTTPS, under `/beta/` (dart:io
/// also drops it on a redirect to another origin).
class UpdateChannel {
  UpdateChannel._(this.origin, this.token);

  /// Null when [token] is empty or [origin] isn't an HTTPS origin (plain HTTP
  /// only for a loopback test server).
  static UpdateChannel? tryCreate({required String token, String origin = updateMirrorOrigin}) {
    final t = token.trim();
    final uri = Uri.tryParse(origin.trim().replaceFirst(RegExp(r'/+$'), ''));
    if (t.isEmpty || uri == null || uri.host.isEmpty || (uri.path.isNotEmpty && uri.path != '/')) return null;
    final loopback = uri.host == 'localhost' || uri.host == '127.0.0.1';
    if (uri.scheme != 'https' && !(uri.scheme == 'http' && loopback)) return null;
    return UpdateChannel._(uri.replace(path: ''), t);
  }

  final Uri origin;
  final String token;

  static const endpointId = 'beta';

  Uri get manifest => origin.replace(path: '/beta/$updateManifestName');

  /// Whether [url] is one of the channel's files, i.e. may carry the token.
  bool covers(Uri url) =>
      url.scheme == origin.scheme &&
      url.host == origin.host &&
      url.port == origin.port &&
      url.path.startsWith('/beta/') &&
      !url.path.contains('/../');

  Map<String, String> get headers => {'authorization': 'Bearer $token'};

  @override
  String toString() => 'UpdateChannel <$origin>';
}

/// A way to reach github.com release files. [prefix] null is GitHub itself;
/// otherwise a "prefix + full URL" accelerator (`https://ghfast.top/https://github.com/…`).
/// With [releases] it is a copy of the release files instead:
/// `…/releases/download/v<version>/<file>` → `<releases><version>/<file>`.
class UpdateMirror {
  const UpdateMirror({required this.id, required this.label, this.prefix, this.releases});

  final String id;

  /// Shown under the download progress ("via ghfast.top").
  final String label;
  final String? prefix;

  /// Base URL of a self-hosted copy of tagged release files, ending in `/`.
  final String? releases;

  static const github = UpdateMirror(id: 'github', label: 'GitHub');

  /// The app's own mirror at [origin] (default [updateDownloadOrigin]).
  static UpdateMirror selfHosted([String origin = updateDownloadOrigin]) {
    final base = origin.endsWith('/') ? origin.substring(0, origin.length - 1) : origin;
    return UpdateMirror(id: 'dshgo', label: Uri.tryParse(base)?.host ?? base, releases: '$base/download/');
  }

  /// Rewrites a github.com URL to go through this mirror. URLs on other hosts
  /// (a self-hosted CDN) are not touched: the result is null. A copy of the
  /// release files only has tagged releases' files (not `releases/latest`).
  Uri? rewrite(Uri url) {
    if (url.host != 'github.com') return null;
    if (releases case final base?) {
      final segments = url.pathSegments;
      final repo = updateRepo.split('/');
      final tagged =
          segments.length == 6 &&
          segments[0] == repo[0] &&
          segments[1] == repo[1] &&
          segments[2] == 'releases' &&
          segments[3] == 'download' &&
          segments[4].startsWith('v') &&
          segments[4].length > 1;
      if (!tagged) return null;
      return Uri.parse('$base${Uri.encodeComponent(segments[4].substring(1))}/${Uri.encodeComponent(segments[5])}');
    }
    if (prefix == null) return url;
    return Uri.parse('$prefix$url');
  }
}

/// No public GitHub accelerators: KH Go only talks to github.com for updates.
const publicMirrors = <UpdateMirror>[];

const _unset = '\u0000';
const _mirrorDefine = String.fromEnvironment('DSH_UPDATE_MIRROR', defaultValue: updateDownloadOrigin);
const _feedDefine = String.fromEnvironment('DSH_UPDATE_FEED', defaultValue: _unset);
const _mirrorsDefine = String.fromEnvironment('DSH_UPDATE_MIRRORS', defaultValue: _unset);
const _channelDefine = String.fromEnvironment('DSH_UPDATE_CHANNEL');
const _betaTokenDefine = String.fromEnvironment('DSH_BETA_CHANNEL_TOKEN');
const _betaOriginDefine = String.fromEnvironment('DSH_BETA_CHANNEL_ORIGIN', defaultValue: updateMirrorOrigin);

/// Whether this build is pinned to the standalone `KH Go Run` preview track.
bool get isRunUpdateChannel => _channelDefine.trim().toLowerCase() == runUpdateChannel;

/// The configuration the app ships with (see the library comment for overrides).
UpdateSources defaultUpdateSources() => buildUpdateSources(
  mirror: _mirrorDefine,
  feed: _feedDefine == _unset ? null : _feedDefine,
  accelerators: _mirrorsDefine == _unset ? null : _mirrorsDefine,
  updateChannel: _channelDefine,
  channelToken: _betaTokenDefine,
  channelOrigin: _betaOriginDefine,
);

/// [defaultUpdateSources] from the defines' values: [mirror] is the origin of
/// a copy of the release files ('' = none); [feed] another manifest to ask
/// (null = the mirror's, '' = none); [accelerators] a comma list replacing
/// [publicMirrors] (null = keep them); [updateChannel] `'run'` pins updates
/// strictly to `<mirror>/run/update.json` (no GitHub, no mirrors, no beta
/// token); [channelToken] turns on the beta channel at [channelOrigin] ('' = off).
UpdateSources buildUpdateSources({
  String mirror = updateDownloadOrigin,
  String? feed,
  String? accelerators,
  String updateChannel = '',
  String channelToken = '',
  String channelOrigin = updateMirrorOrigin,
}) {
  final origin = mirror.trim().replaceFirst(RegExp(r'/+$'), '');
  if (updateChannel.trim().toLowerCase() == runUpdateChannel) {
    final runFeedUrl = feed ?? (origin.isEmpty ? '' : '$origin$runUpdateFeedPath');
    return UpdateSources(
      channel: null,
      feed: runFeedUrl.isEmpty ? null : Uri.tryParse(runFeedUrl),
      useGithubApi: false,
      mirrors: const [],
    );
  }
  final own = origin.isEmpty ? null : UpdateMirror.selfHosted(origin);
  final public = accelerators == null
      ? publicMirrors
      : [
          for (final (i, prefix) in accelerators.split(',').map((s) => s.trim()).where((s) => s.isNotEmpty).indexed)
            UpdateMirror(id: 'custom$i', label: Uri.tryParse(prefix)?.host ?? prefix, prefix: prefix),
        ];
  final feedUrl = feed ?? (origin.isEmpty ? '' : '$origin/$updateManifestName');
  return UpdateSources(
    channel: UpdateChannel.tryCreate(token: channelToken, origin: channelOrigin),
    feed: feedUrl.isEmpty ? null : Uri.tryParse(feedUrl),
    mirrors: [?own, UpdateMirror.github, ...public],
  );
}

/// How a metadata endpoint answers.
enum EndpointKind {
  /// GitHub REST releases JSON: one release object or a list of them.
  githubApi,

  /// An `update.json` manifest (release asset or self-hosted feed).
  manifest,
}

/// One place to ask "what is the latest release?".
class UpdateEndpoint {
  const UpdateEndpoint({
    required this.id,
    required this.kind,
    required this.url,
    required this.mirrorId,
    this.headers = const {},
  });

  /// Stable id, used to remember a working accelerator for equal versions.
  final String id;
  final EndpointKind kind;
  final Uri url;

  /// Mirror the endpoint goes through; downloads prefer the same one.
  final String? mirrorId;

  /// Sent with the request (the beta channel's token). Never printed.
  final Map<String, String> headers;

  bool get isAccelerator => mirrorId != null && mirrorId != UpdateMirror.github.id;

  @override
  String toString() => '$id <$url>';
}

/// The ordered list of update sources.
///
/// Metadata ties prefer the beta channel, then our feed, then GitHub, then
/// accelerators. A previously selected accelerator wins ties among accelerators.
/// Downloads use the asset URL and its configured mirrors as before.
class UpdateSources {
  const UpdateSources({this.channel, this.feed, this.useGithubApi = true, this.mirrors = const [UpdateMirror.github]});

  final UpdateChannel? channel;
  final Uri? feed;
  final bool useGithubApi;
  final List<UpdateMirror> mirrors;

  List<UpdateEndpoint> metadataEndpoints({String? preferred}) {
    final manifests = [
      if (feed case final feed?) UpdateEndpoint(id: 'feed', kind: EndpointKind.manifest, url: feed, mirrorId: null),
      for (final mirror in mirrors)
        if (mirror.rewrite(githubLatestAsset(updateManifestName)) case final url?)
          UpdateEndpoint(id: 'manifest:${mirror.id}', kind: EndpointKind.manifest, url: url, mirrorId: mirror.id),
    ];
    return [
      if (channel case final channel?)
        UpdateEndpoint(
          id: UpdateChannel.endpointId,
          kind: EndpointKind.manifest,
          url: channel.manifest,
          mirrorId: null,
          headers: channel.headers,
        ),
      ...manifests.where((e) => !e.isAccelerator),
      if (useGithubApi)
        UpdateEndpoint(id: 'api', kind: EndpointKind.githubApi, url: githubReleasesApi, mirrorId: UpdateMirror.github.id),
      ..._preferFirst(manifests.where((e) => e.isAccelerator).toList(), (e) => e.id == preferred),
    ];
  }

  /// Where to download [urls] from (the asset's own URL first, then any
  /// fallbacks), expanded through the mirrors with [preferredMirror] first.
  /// Non-GitHub URLs are used as they are; the beta channel's carry its token.
  List<DownloadUrl> downloadUrls(List<Uri> urls, {String? preferredMirror}) {
    final ordered = _preferFirst(mirrors, (m) => m.id == preferredMirror);
    final seen = <Uri>{};
    final out = <DownloadUrl>[];
    for (final url in urls) {
      if (url.host != 'github.com') {
        if (seen.add(url)) {
          final channel = this.channel;
          final headers = channel != null && channel.covers(url) ? channel.headers : const <String, String>{};
          out.add(DownloadUrl(url, mirrorId: null, label: url.host, headers: headers));
        }
        continue;
      }
      for (final mirror in ordered) {
        final rewritten = mirror.rewrite(url);
        if (rewritten != null && seen.add(rewritten)) {
          out.add(DownloadUrl(rewritten, mirrorId: mirror.id, label: mirror.label));
        }
      }
    }
    return out;
  }

  static List<T> _preferFirst<T>(List<T> list, bool Function(T) test) {
    final i = list.indexWhere(test);
    if (i <= 0) return List.of(list);
    return [list[i], ...list.sublist(0, i), ...list.sublist(i + 1)];
  }
}

/// One candidate URL for a file download.
class DownloadUrl {
  const DownloadUrl(this.url, {required this.mirrorId, required this.label, this.headers = const {}});

  final Uri url;
  final String? mirrorId;
  final String label;

  /// Sent with every request for it (the beta channel's token). Never printed.
  final Map<String, String> headers;

  @override
  String toString() => url.toString();
}

/// Release asset names (docs/release.md).
const updateManifestName = 'update.json';
const checksumsName = 'SHA256SUMS';

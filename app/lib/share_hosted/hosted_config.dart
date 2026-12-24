// Where hosted conversation links live (docs/design/sharing.md). Same level
// as `shareLandingUrl` in share_code/share_link.dart.

/// The public share host. A link is
/// `$shareHostOrigin/c/<id>#k=<key>`; the key never reaches the server.
const shareHostOrigin = 'https://go.chimneys.ai';

/// Links from before the domain migration use the same public share host.
const legacyShareHostOrigin = 'https://go.dshtui.com';

/// The migration kept the same stored shares at the current origin.
String currentShareHostOrigin(String origin) => origin == legacyShareHostOrigin ? shareHostOrigin : origin;

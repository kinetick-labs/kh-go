// Golden screenshots of the notification UI, light and dark: the in-app
// banner (every kind, and in place over a page) and Settings → Notifications.
//
//   flutter test --update-goldens test/notify/notify_golden_test.dart

import 'package:dsh_app/state/hosts_state.dart';
import 'package:dsh_app/state/notify_state.dart';
import 'package:dsh_app/ui/common/app_sheet.dart';
import 'package:dsh_app/ui/notify/chat_alert_host.dart';
import 'package:dsh_app/ui/settings/notification_settings.dart';
import 'package:dsh_app/ui/settings/settings_widgets.dart';
import 'package:dsh_app/ui/theme/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../chat/support/harness.dart';

class _FixedAlerts extends ChatAlertsController {
  _FixedAlerts(this.alert);

  final ChatAlert? alert;

  @override
  ChatAlert? build() => alert;
}

class _FixedPrefs extends NotifyPrefsController {
  _FixedPrefs(this.prefs);

  final NotifyPrefs prefs;

  @override
  NotifyPrefs build() => prefs;
}

const _approval = ChatAlert(
  host: HostRef.local,
  sessionId: 's1',
  kind: AlertKind.approval,
  key: 'e1',
  title: 'Fix duplicate login button submissions',
  text: 'Waiting for your confirmation: run command · flutter test test/auth --reporter compact',
  eventId: 'e1',
);

const _gallery = [
  ChatAlert(
    host: HostRef.local,
    sessionId: 's2',
    kind: AlertKind.done,
    key: turnKey,
    title: 'Add dark mode to the settings page',
    text: 'Done · Dark mode is now wired to system settings, with no white flash when switching. Changed theme.dart and settings_screen.dart, and all tests passed.',
  ),
  _approval,
  ChatAlert(
    host: HostRef.local,
    sessionId: 's3',
    kind: AlertKind.question,
    key: 'q1',
    title: 'Database selection',
    text: 'Asking you: SQLite or Postgres? (2 total)',
  ),
  ChatAlert(
    host: HostRef.local,
    sessionId: 's4',
    kind: AlertKind.failed,
    key: turnKey,
    title: 'Summarize the new features in Flutter 3.47',
    text: 'Something went wrong · DeepSeek API Key is not configured yet',
  ),
  ChatAlert(
    host: HostRef.local,
    sessionId: 's5',
    kind: AlertKind.stopped,
    key: turnKey,
    title: 'Translate the README into English',
    text: 'Stopped',
  ),
];

void _golden(String name, Widget Function() home, {List<Override> Function()? overrides}) {
  for (final brightness in Brightness.values) {
    final mode = brightness == Brightness.dark ? 'dark' : 'light';
    testWidgets('$name ($mode)', (tester) async {
      SharedPreferences.setMockInitialValues({});
      await tester.runAsync(loadTestFonts);
      usePhoneView(tester);
      await tester.pumpWidget(testApp(home(), brightness: brightness, overrides: overrides?.call() ?? const []));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 600));
      await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/${name}_$mode.png'));
    });
  }
}

List<Override> _settings({NotifySystemStatus system = const NotifySystemStatus(), NotifyPrefs? prefs}) => [
  notifySystemStatusProvider.overrideWith((ref) async => system),
  notifyPrefsProvider.overrideWith(() => _FixedPrefs(prefs ?? const NotifyPrefs(loaded: true))),
];

/// Every kind of banner on a busy backdrop (so the glass has something to blur).
class _Gallery extends StatelessWidget {
  const _Gallery();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return AppBackdrop(
      child: Stack(
        children: [
          // Lines behind the glass.
          Positioned.fill(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(24, 80, 24, 0),
              child: Text(
                'Here is the conversation content.' * 60,
                style: theme.textTheme.bodyLarge?.copyWith(color: theme.colorScheme.onSurfaceVariant),
              ),
            ),
          ),
          SafeArea(
            child: ListView(
              padding: const EdgeInsets.symmetric(horizontal: AppSpace.md, vertical: AppSpace.sm),
              children: [
                for (final alert in _gallery) ...[AlertBanner(alert: alert, onTap: () {}), const SizedBox(height: 12)],
                AlertBanner(
                  alert: const ChatAlert(
                    host: HostRef.ssh('lab'),
                    sessionId: 'r1',
                    kind: AlertKind.done,
                    key: turnKey,
                    title: 'Run regression tests on the server',
                    text: 'Completed · All 312 test cases passed',
                  ),
                  hostName: hostLabel(HostKind.ssh, 'Lab'),
                  onTap: () {},
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Settings → Conversation → Notifications in its three states, each in its own scope.
class _TileGallery extends StatelessWidget {
  const _TileGallery();

  @override
  Widget build(BuildContext context) {
    Widget tile(String label, List<Override> overrides) => SheetGroup(
      margin: kSettingsGroupMargin,
      title: label,
      children: [ProviderScope(overrides: overrides, child: const NotificationSettingsTile())],
    );
    return AppBackdrop(
      child: SafeArea(
        child: ListView(
          children: [
            tile('Enable', _settings()),
            tile('The system turned off notifications', _settings(system: const NotifySystemStatus(enabled: false))),
            tile('Turn off in the App', _settings(prefs: const NotifyPrefs(enabled: false, loaded: true))),
          ],
        ),
      ),
    );
  }
}

void main() {
  _golden('notify_banners', () => const _Gallery());

  _golden('notify_tile', () => const _TileGallery());

  // The real slot: under the status bar, over whatever page is open.
  _golden(
    'notify_banner_over_page',
    () => const Stack(children: [NotificationSettingsPage(), AlertBannerLayer()]),
    overrides: () => [..._settings(), chatAlertsProvider.overrideWith(() => _FixedAlerts(_approval))],
  );

  _golden('notify_settings', () => const NotificationSettingsPage(), overrides: _settings);

  _golden(
    'notify_settings_blocked',
    () => const NotificationSettingsPage(),
    overrides: () => _settings(system: const NotifySystemStatus(enabled: false)),
  );

  _golden(
    'notify_settings_off',
    () => const NotificationSettingsPage(),
    overrides: () => _settings(prefs: const NotifyPrefs(enabled: false, loaded: true)),
  );
}

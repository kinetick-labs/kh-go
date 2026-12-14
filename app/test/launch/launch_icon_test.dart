// The first frame of the launch screen follows what the system drew: no icon is drawn in the system phase (Android 8–12, the first launch on 13+, or with a custom
// screen), the first frame isn't drawn either; the whale animation starts by fading the whale-tail graphic straight in; if the system drew the icon (13+ has changed to the selected icon's launch
// theme), the first frame picks up as-is, then its round base fades out and becomes a whale-tail graphic. Golden tests are generated for each of the four icons; the custom screen follows it
// Behind its own solid-color system screen.
//
//   flutter test --update-goldens test/launch/launch_icon_test.dart

import 'dart:ui' as ui;

import 'package:dsh_app/launch/custom_launch.dart';
import 'package:dsh_app/launch/launch_media.dart';
import 'package:dsh_app/launch/launch_state.dart';
import 'package:dsh_app/ui/launch/launch_overlay.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support.dart';

final _icon = find.byKey(LaunchMark.iconKey);

double _iconOpacity(WidgetTester tester) =>
    tester.widget<Opacity>(find.ancestor(of: _icon, matching: find.byType(Opacity)).first).opacity;

const _systemRect = Rect.fromLTWH(115, 342, 160, 160);

class _Still extends LaunchMedia {
  @override
  Size get size => const Size(90, 160);

  @override
  Widget view() => const ColoredBox(color: Color(0xFF2E5C8A));

  @override
  void play({VoidCallback? onDone}) {}
}

void main() {
  late FakeLaunchChannel channel;
  setUp(() => channel = FakeLaunchChannel());

  Future<LaunchController> start(
    WidgetTester tester, {
    required bool systemIcon,
    String variant = 'mist',
    int sdk = 35,
    bool systemSplash = true,
    bool dark = false,
    bool reduceMotion = false,
    CustomLaunch? custom,
    Color? background,
  }) async {
    usePhone(tester);
    final ui.Image icon = (await tester.runAsync(() => shippedIcon(320, variant: variant)))!;
    final c = LaunchController(
      snapshot: snapshotFor(
        icon: icon,
        sdk: sdk,
        systemSplash: systemSplash,
        dark: dark,
        systemIcon: systemIcon,
        background: background,
      ),
      custom: custom,
      channel: channel,
    );
    await tester.pumpWidget(
      launchApp(c, reduceMotion: reduceMotion, brightness: dark ? Brightness.dark : Brightness.light),
    );
    return c;
  }

  Future<void> finish(WidgetTester tester, LaunchController c) async {
    c.skip();
    c.ready();
    await tester.pump(const Duration(seconds: 1));
    await tester.pump(const Duration(seconds: 1));
  }

  test('begin says whether the system splash shows the icon', () async {
    Future<LaunchSnapshot?> parse(Object? systemIcon) => LaunchSnapshot.fromMap({
      'active': true,
      'sdk': 35,
      'iconPx': 420,
      'background': 0xFFEBF1FE,
      'systemIcon': ?systemIcon,
    });
    expect((await parse(false))!.systemIcon, isFalse);
    expect((await parse(true))!.systemIcon, isTrue);
  });

  group('the system showed no icon (the page alone)', () {
    testWidgets('first frame: the page, no icon at all; then the mark comes in by itself', (tester) async {
      final c = await start(tester, systemIcon: false);
      expect(c.phase, LaunchPhase.cover);
      expect(_iconOpacity(tester), 0);
      // The blank splash is taken away at once: nothing to redraw.
      await c.handOver(null, removed: true);
      await tester.pump();
      expect(c.phase, LaunchPhase.playing);
      expect(channel.calls, isNot(contains('reveal')));
      await tester.pump();
      // No plate to dissolve: the whale starts from the plain mark, centred on the system's square.
      expect(whaleOf(tester).scene.icon, isNull);
      expect(whaleOf(tester).cover, _systemRect);
      await tester.pump(const Duration(milliseconds: 120));
      expect(whaleMs(tester), closeTo(120, 1));
      await finish(tester, c);
    });

    testWidgets('Android 8–11: the window was the page alone too; the icon comes in from the first frame', (
      tester,
    ) async {
      final c = await start(tester, systemIcon: false, sdk: 30, systemSplash: false);
      expect(_iconOpacity(tester), 0);
      await tester.pump();
      expect(c.phase, LaunchPhase.playing);
      expect(whaleOf(tester).scene.icon, isNull);
      await finish(tester, c);
    });

    testWidgets('Reduce motion: no fade, the icon is simply there once the launch screen takes over', (tester) async {
      final c = await start(tester, systemIcon: false, sdk: 30, systemSplash: false, reduceMotion: true);
      expect(_iconOpacity(tester), 0);
      await tester.pump();
      expect(c.phase, LaunchPhase.playing);
      expect(_iconOpacity(tester), 1);
      await finish(tester, c);
    });
  });

  group('the system showed the chosen icon (Android 13+, its own splash theme)', () {
    for (final variant in ['mist', 'night', 'frost', 'ink']) {
      testWidgets('$variant: the first frame is that icon in the system\'s square, whole', (tester) async {
        final c = await start(tester, systemIcon: true, variant: variant);
        expect(rectOf(tester, _icon), _systemRect);
        expect(_iconOpacity(tester), 1);
        await c.handOver(_systemRect, removed: true);
        await tester.pump();
        // The whale starts on that same icon, in the same square, and dissolves its plate.
        expect(whaleOf(tester).scene.icon, same(c.snapshot.icon));
        expect(whaleOf(tester).cover, _systemRect);
        await finish(tester, c);
      });
    }
  });

  testWidgets('custom launch screen: its own plain colour from the system on, no icon ever', (tester) async {
    const custom = CustomLaunch(
      kind: LaunchMediaKind.image,
      path: '/x.png',
      width: 90,
      height: 160,
      backdrop: LaunchBackdrop.white,
    );
    final c = await start(tester, systemIcon: false, custom: custom, background: const Color(0xFFFFFFFF));
    final page = tester.widget<ColoredBox>(
      find.descendant(of: find.byType(LaunchBackground), matching: find.byType(ColoredBox)),
    );
    expect(page.color, const Color(0xFFFFFFFF));
    await c.handOver(null, removed: true);
    await tester.pump();
    c.useMedia(_Still());
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    // The picture took the icon's place: it never came in.
    expect(_iconOpacity(tester), 0);
    expect(find.byType(CustomLaunchView), findsOneWidget);
    await finish(tester, c);
  });

  // ── Goldens: what each launch looks like at its first frame and as the icon comes in ──

  for (final variant in ['mist', 'night', 'frost', 'ink']) {
    testWidgets('golden: $variant at the hand-over (13+, its own splash theme)', (tester) async {
      final c = await start(tester, systemIcon: true, variant: variant);
      await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/launch_icon_${variant}_handover.png'));
      await finish(tester, c);
    });
  }

  for (final dark in [false, true]) {
    final mode = dark ? 'dark' : 'light';
    testWidgets('golden: night, no system icon, coming in ($mode)', (tester) async {
      final c = await start(tester, systemIcon: false, variant: 'night', dark: dark);
      await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/launch_noicon_start_$mode.png'));
      await c.handOver(null, removed: true);
      await tester.pump();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 160));
      await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/launch_noicon_in_$mode.png'));
      await finish(tester, c);
    });
  }
}

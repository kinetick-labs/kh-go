import 'package:dsh_app/ui/common/app_sheet.dart';
import 'package:dsh_app/ui/common/segmented_pill.dart';
import 'package:dsh_app/ui/common/sheet_navigator.dart';
import 'package:dsh_app/ui/common/sheet_title_bar.dart';
import 'package:dsh_app/ui/common/status_chip.dart';
import 'package:dsh_app/ui/theme/app_icons.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../shell/golden_harness.dart';
import '../support/semantics_tap_check.dart';

void main() {
  for (final scale in [1.0, 2.0]) {
    testWidgets('sheet title bar geometry and semantics at text scale $scale', (tester) async {
      final semantics = tester.ensureSemantics();
      usePhoneSurface(tester);
      await tester.pumpWidget(
        goldenApp(
          brightness: Brightness.light,
          home: Builder(
            builder: (context) => Scaffold(
              body: TextButton(
                onPressed: () => showAppSheet<void>(
                  context,
                  dismissal: SheetDismissal.button,
                  builder: (_) => MediaQuery.withClampedTextScaling(
                    minScaleFactor: scale,
                    maxScaleFactor: scale,
                    child: SheetNavigator(
                      root: (sheet) => Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const SheetHeader('Heading 1'),
                          const SheetGroup(title: 'Group heading', children: [SizedBox(height: 16)]),
                          TextButton(
                            onPressed: () => SheetNavigator.of(sheet).push((_) => const SheetHeader('Heading 2')),
                            child: const Text('Next page'),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                child: const Text('Open'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();
      void measure(String label, bool secondary) {
        final bar = tester.getRect(find.byType(SheetTitleBar));
        final text = tester.getRect(find.text(label));
        final close = tester.getRect(
          find.descendant(of: find.byTooltip('Close'), matching: find.byType(DecoratedBox)).first,
        );
        expect(text.left - bar.left, closeTo(secondary ? 62 : 20, 0.01));
        expect(bar.right - close.right, closeTo(20, 0.01));
        expect(close.center.dy, closeTo(text.center.dy, 0.5));
        expect(bar.height, greaterThanOrEqualTo(text.height));
        expect(tester.getSemantics(find.text(label)), isSemantics(label: label, isHeader: true));
        if (secondary) {
          final back = tester.getRect(
            find.descendant(of: find.byTooltip('Back'), matching: find.byType(DecoratedBox)).first,
          );
          expect(back.left - bar.left, closeTo(20, 0.01));
          expect(back.center.dy, closeTo(close.center.dy, 0.01));
        }
        expectAllButtonsTappable();
        expect(tester.takeException(), isNull);
      }

      measure('Heading 1', false);
      expect(tester.getRect(find.text('Group heading')).left, closeTo(28, 0.01));
      await tester.tap(find.text('Next page'));
      await tester.pumpAndSettle();
      measure('Heading 2', true);
      tester.semantics.tap(find.semantics.byLabel('Back'));
      await tester.pumpAndSettle();
      expect(find.text('Heading 1'), findsOneWidget);
      tester.semantics.tap(find.semantics.byLabel('Close'));
      await tester.pumpAndSettle();
      expect(find.byType(SheetTitleBar), findsNothing);
      semantics.dispose();
    });
  }

  testWidgets('action keys sit as close to each other as to the close key', (tester) async {
    usePhoneSurface(tester);
    await tester.pumpWidget(
      goldenApp(
        brightness: Brightness.light,
        home: Scaffold(
          body: SheetHeader(
            'Title',
            actions: [
              SheetIconButton(icon: AppIcons.copy, tooltip: 'Copy', onPressed: () {}),
              SheetIconButton(icon: AppIcons.share, tooltip: 'Share', onPressed: () {}),
            ],
          ),
        ),
      ),
    );
    Rect circle(String tooltip) =>
        tester.getRect(find.descendant(of: find.byTooltip(tooltip), matching: find.byType(DecoratedBox)).first);
    final copy = circle('Copy');
    final share = circle('Share');
    final close = circle('Close');
    expect(share.left - copy.right, closeTo(12, 0.01));
    expect(close.left - share.right, closeTo(12, 0.01));
    expect(tester.getRect(find.byType(SheetTitleBar)).right - close.right, closeTo(20, 0.01));
    for (final key in [copy, share]) {
      expect(key.center.dy, closeTo(close.center.dy, 0.01));
    }
  });

  testWidgets('segmented and status buttons respond to semantic taps', (tester) async {
    final semantics = tester.ensureSemantics();
    var picked = 0;
    var statusTaps = 0;
    await tester.pumpWidget(
      goldenApp(
        brightness: Brightness.light,
        home: Scaffold(
          body: Column(
            children: [
              SegmentedPill<int>(
                segments: const [PillSegment(0, 'Option A'), PillSegment(1, 'Option B')],
                selected: 0,
                onChanged: (value) => picked = value,
              ),
              StatusChip(tone: StatusTone.ok, label: 'Status button', onTap: () => statusTaps++),
            ],
          ),
        ),
      ),
    );
    expectAllButtonsTappable();
    tester.semantics.tap(find.semantics.byLabel('Option B'));
    tester.semantics.tap(find.semantics.byLabel('Status button'));
    await tester.pump();
    expect(picked, 1);
    expect(statusTaps, 1);
    semantics.dispose();
  });
}

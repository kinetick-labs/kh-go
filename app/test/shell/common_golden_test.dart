// Golden screenshots of the shared frame pieces other screens build on: the
// secondary page (large title, and a detail page with a PageHero), a glass
// sheet with its header, and the empty view.
//
//   flutter test --update-goldens test/shell/common_golden_test.dart

import 'package:dsh_app/ui/common/app_sheet.dart';
import 'package:dsh_app/ui/common/empty_view.dart';
import 'package:dsh_app/ui/common/page_hero.dart';
import 'package:dsh_app/ui/common/status_dot.dart';
import 'package:dsh_app/ui/shell/page_frame.dart';
import 'package:dsh_app/ui/theme/app_icons.dart';
import 'package:dsh_app/ui/theme/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'golden_harness.dart';

List<Widget> _rows() => [
  const PageSectionLabel('Common'),
  SheetGroup(
    children: [
      for (final (icon, title) in const [
        (AppIcons.automation, 'Automation'),
        (AppIcons.history, 'Background tasks'),
        (AppIcons.plugin, 'Plugin'),
      ])
        // Plain rows: ListTile's theme style has no font family, which the
        // test renderer draws as boxes.
        SizedBox(
          height: 52,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Row(
              children: [
                Icon(icon, size: 20),
                const SizedBox(width: 14),
                Expanded(child: Text(title)),
              ],
            ),
          ),
        ),
    ],
  ),
];

void _noop() {}

void main() {
  goldenBoth('page_large_title', () => AppPage.list(title: 'All features', children: _rows()));

  goldenBoth(
    'page_hero',
    () => AppPage(
      title: 'Engine',
      hero: PageHero(
        leading: SizedBox.square(
          dimension: 56,
          child: Builder(
            builder: (context) => DecoratedBox(
              decoration: ShapeDecoration(
                color: Theme.of(context).colorScheme.primaryContainer,
                shape: const CircleBorder(),
              ),
              child: Icon(AppIcons.engine, color: Theme.of(context).colorScheme.onPrimaryContainer),
            ),
          ),
        ),
        title: 'Local engine',
        subtitle: const Row(
          children: [
            StatusDot(tone: StatusTone.ok, size: 7),
            SizedBox(width: 6),
            Text('Running · KH Go 0.2.1'),
          ],
        ),
        stats: const [('2 hours', 'Ran'), ('34', 'Dialogue'), ('1.2 GB', 'Usage')],
      ),
      slivers: [SliverList.list(children: _rows())],
    ),
  );

  // The page scrolled: the hero has faded and the title sits in the bar.
  goldenBoth(
    'page_hero_scrolled',
    () => AppPage(
      title: 'Engine',
      hero: const PageHero(title: 'Local engine', subtitle: Text('Running'), stats: [('2 hours', 'Ran'), ('34', 'Dialogue')]),
      slivers: [
        SliverList.list(children: [for (var i = 0; i < 4; i++) ..._rows()]),
      ],
    ),
    before: (tester) async {
      await tester.drag(find.byType(CustomScrollView), const Offset(0, -160));
      await tester.pump(const Duration(milliseconds: 600));
    },
  );

  goldenBoth(
    'sheet_header',
    () => Builder(
      builder: (context) => Scaffold(
        body: Center(
          child: TextButton(
            onPressed: () => showAppSheet<void>(
              context,
              builder: (_) => SafeArea(
                top: false,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const SheetHeader('Switch host'),
                    SheetGroup(
                      children: [
                        for (final (icon, title, on) in const [
                          (AppIcons.thisPhone, 'Local', true),
                          (AppIcons.terminal, 'Computer', false),
                        ])
                          SizedBox(
                            height: 52,
                            child: Padding(
                              padding: const EdgeInsets.symmetric(horizontal: 16),
                              child: Row(
                                children: [
                                  Icon(icon, size: 20),
                                  const SizedBox(width: 14),
                                  Expanded(child: Text(title)),
                                  if (on) Icon(AppIcons.selected, color: Theme.of(context).colorScheme.primary),
                                ],
                              ),
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 12),
                  ],
                ),
              ),
            ),
            child: const Text('open'),
          ),
        ),
      ),
    ),
    before: (tester) async {
      await tester.tap(find.text('open'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 600));
    },
  );

  goldenBoth(
    'empty_view',
    () => Scaffold(
      backgroundColor: Colors.transparent,
      body: AppBackdrop(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            EmptyView(
              icon: AppIcons.time,
              title: 'No automation tasks yet',
              message: 'Schedule KH Go to run it for you',
              actionLabel: 'New',
              onAction: _noop,
            ),
            const SizedBox(height: 64),
            EmptyView(
              compact: true,
              icon: AppIcons.offline,
              title: 'Failed to load conversation list',
              message: 'The connection to the host may have been lost',
              actionLabel: 'Retry',
              onAction: () {},
            ),
          ],
        ),
      ),
    ),
  );
}

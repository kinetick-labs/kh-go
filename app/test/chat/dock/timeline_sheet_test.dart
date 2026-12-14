// The Timeline sheet: the chronicle tab (Timeline) after KH Go-better-sidebar,
// cards that open in place, and the task and report pages inside the sheet.

import 'package:dsh_app/state/session_detail_state.dart';
import 'package:dsh_app/state/timeline_actions.dart';
import 'package:dsh_app/state/timeline_state.dart';
import 'package:dsh_app/ui/chat/dock/timeline_sheet.dart';
import 'package:dsh_app/ui/common/sheet_title_bar.dart';
import 'package:dsh_app/ui/theme/app_icons.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/harness.dart';
import '../support/timeline_fixture.dart';

class _Panels extends SessionPanelsController {
  _Panels(super.sessionId);

  @override
  SessionPanels build() => SessionPanels(timeline: timelineView());
}

Future<void> _open(WidgetTester tester) async {
  usePhoneView(tester);
  await tester.pumpWidget(
    testApp(
      Scaffold(
        body: Builder(
          builder: (context) => Center(
            child: TextButton(onPressed: () => showTimelineSheet(context, 's1'), child: const Text('open')),
          ),
        ),
      ),
      overrides: [sessionPanelsProvider.overrideWith2(_Panels.new), timelineEditableProvider.overrideWithValue(true)],
    ),
  );
  await tester.tap(find.text('open'));
  // The plan breathes while a task is under way: frames, not settling.
  await pumpFrames(tester, 8);
}

Future<void> _chronicle(WidgetTester tester) async {
  await tester.tap(find.text('Timeline 4'));
  await pumpFrames(tester, 6);
}

void main() {
  setUpAll(loadTestFonts);

  testWidgets('the chronicle: the outermost report with its calls, what it asks, the tasks it moved', (tester) async {
    await _open(tester);
    await _chronicle(tester);
    expect(find.text('All 4'), findsOneWidget);
    expect(find.text('Periodic report 1'), findsOneWidget);
    expect(find.text('Task evolution 3'), findsOneWidget);
    expect(find.text('Discussion 1'), findsOneWidget);

    expect(find.text('4h'), findsOneWidget);
    expect(find.text('8 calls'), findsOneWidget);
    expect(find.text('20:40 ·  Work 58s'), findsOneWidget, reason: 'the time and the work by the mark');
    expect(find.textContaining('Now you can let me take the verified field table'), findsOneWidget);
    expect(find.textContaining('Demo leaf'), findsOneWidget);
    expect(find.textContaining('67→65%'), findsOneWidget);
    expect(find.textContaining('Paused for 7 days 9 hours'), findsOneWidget);
    expect(find.textContaining('Only verification was done this hour'), findsNothing, reason: 'the 1h report is inside the 4h one');

    await tester.tap(find.text('View subordinate summary (1h · 15m)'));
    await pumpFrames(tester, 6);
    expect(find.text('Only checking was done this hour.'), findsOneWidget);
    expect(find.text('1h'), findsOneWidget);
    expect(find.text('15m'), findsOneWidget);
  });

  testWidgets('a burst of updates shows three, the rest on a tap; a row opens the task', (tester) async {
    await _open(tester);
    await _chronicle(tester);
    await tester.tap(find.text('Task evolution 3'));
    await pumpFrames(tester, 6);
    await tester.scrollUntilVisible(find.text('Expand the other 3 items'), 200, scrollable: find.byType(Scrollable).last);
    expect(find.text('High-priority todo'), findsNothing);
    await tester.tap(find.text('Expand the other 3 items'));
    await pumpFrames(tester, 6);
    expect(find.text('High-priority todo'), findsOneWidget);
    expect(find.text('0→100%'), findsWidgets);

    await tester.tap(find.text('High-priority todo'));
    await pumpFrames(tester, 6);
    expect(find.text('Evolution record'), findsOneWidget);
    expect(find.text('Demo leaf'), findsWidgets, reason: 'the group above, in the trail');
  });

  testWidgets('the report page: when, how much work, all of it; back finds the chronicle as it was', (tester) async {
    await _open(tester);
    await _chronicle(tester);
    await tester.tap(find.text('8 calls'));
    await pumpFrames(tester, 6);
    expect(find.text('Periodic report · 4 hours'), findsOneWidget);
    expect(find.text('58 seconds'), findsOneWidget);
    expect(find.text('What you need to do'), findsOneWidget);
    expect(find.text('Tasks advanced during this period'), findsOneWidget);
    expect(find.text('Child summary'), findsOneWidget);

    // Scrolled down, down a level, and back up twice; the page is where it
    // was left.
    double scrolled() => Scrollable.of(tester.element(find.text('Child summary'))).position.pixels;
    await tester.drag(find.text('Child summary'), const Offset(0, -160));
    await pumpFrames(tester, 6);
    final offset = scrolled();
    expect(offset, greaterThan(0));
    await tester.tap(find.text('Only checking was done this hour.'));
    await pumpFrames(tester, 6);
    expect(find.text('Periodic report · 1 hour'), findsOneWidget);
    await tester.tap(find.byTooltip('Back'));
    await pumpFrames(tester, 6);
    expect(find.text('Periodic report · 4 hours'), findsOneWidget);
    expect(scrolled(), offset);
    await tester.tap(find.byTooltip('Back'));
    await pumpFrames(tester, 6);
    expect(find.text('All 4'), findsOneWidget, reason: 'still on the chronicle');
    expect(find.text('8 calls'), findsOneWidget);
  });

  testWidgets('a discussion card opens in full, and its task is a tap away', (tester) async {
    await _open(tester);
    await _chronicle(tester);
    await tester.tap(find.text('Discussion 1'));
    await pumpFrames(tester, 6);
    expect(find.text('What is this?'), findsOneWidget);
    expect(find.text('Replied'), findsOneWidget);
    expect(find.text('8 calls'), findsNothing);
    await tester.tap(find.text('Low-priority todo'));
    await pumpFrames(tester, 6);
    expect(find.byType(SheetTitleBar), findsOneWidget);
    expect(find.text('2 / 5'), findsOneWidget);
    expect(find.text('Discussion'), findsOneWidget);
  });

  testWidgets('a long press opens a task\'s page: its place, history and actions', (tester) async {
    await _open(tester);
    expect(find.text('Subagent A: organize read-view field list'), findsNothing, reason: 'a finished group starts folded');
    await tester.tap(find.text('Field list'));
    await pumpFrames(tester, 6);
    await tester.longPress(find.text('Subagent A: organize read-view field list'));
    await pumpFrames(tester, 6);
    expect(find.text('Timeline feature demo'), findsOneWidget);
    expect(find.text('Evolution record'), findsOneWidget);
    expect(find.text('0% → 100%'), findsOneWidget);
    expect(find.text('Detailed record'), findsOneWidget);
    expect(find.text('Related reports'), findsNothing, reason: 'no report covers that day');
    expect(find.text('Message'), findsOneWidget);
    expect(find.text('Pause'), findsNothing, reason: 'done');
  });

  testWidgets('a group\'s page lists its subtasks, which open in turn', (tester) async {
    await _open(tester);
    await tester.longPress(find.text('Field list'));
    await pumpFrames(tester, 6);
    expect(find.text('Subtask'), findsOneWidget);
    expect(find.text('In progress simultaneously'), findsOneWidget);
    await tester.tap(find.text('Sub-agent B: organize the usage FAQ'));
    await pumpFrames(tester, 6);
    expect(find.text('In progress simultaneously'), findsNothing, reason: 'on the subtask now');
    expect(find.byIcon(AppIcons.back), findsOneWidget);

    // Its trail leads back up to the group.
    await tester.tap(find.text('Field list'));
    await pumpFrames(tester, 6);
    expect(find.text('Subtask'), findsOneWidget);
  });

  testWidgets('the overview opens in full: every task under way and every one stuck', (tester) async {
    await _open(tester);
    expect(find.text('Merge into one description'), findsWidgets);
    expect(find.textContaining('+1'), findsWidgets);
    await tester.tap(find.text('Doing'));
    await pumpFrames(tester, 6);
    expect(find.text('Low-priority todo'), findsNWidgets(2), reason: 'in the overview and in the tree');
  });

  testWidgets('large chronicle and task tree virtualize offscreen entries via ListView.builder', (tester) async {
    final base = DateTime.now().millisecondsSinceEpoch - 60000;
    final bigJson = <String, Object?>{
      'trees': [
        {
          'id': 't-big',
          'title': '大计划',
          'description': '',
          'status': 'active',
          'mode': 'serial',
          'createdAt': base - 50 * 60000,
          'updatedAt': base,
          'tasks': [
            for (var i = 0; i < 60; i++)
              taskJson(
                'task-$i',
                '任务条目 #$i',
                status: i == 0 ? 'active' : 'pending',
                done: i == 0 ? const [1, 2] : const [0, 1],
                updatedAt: base - i * 1000,
              ),
          ],
        },
      ],
      'reports': [
        for (var i = 0; i < 40; i++)
          reportJson(
            'rep-$i',
            0,
            start: base - (i + 1) * 900000,
            end: base - i * 900000,
            progress: ['第 $i 条周期报告正文内容'],
          ),
      ],
      'annotations': const <Object?>[],
      'decisions': const <Object?>[],
      'currentTreeId': 't-big',
    };
    final bigView = TimelineView.fromJson(bigJson)!;

    usePhoneView(tester);
    await tester.pumpWidget(
      testApp(
        Scaffold(
          body: Builder(
            builder: (context) => Center(
              child: TextButton(onPressed: () => showTimelineSheet(context, 's1'), child: const Text('open')),
            ),
          ),
        ),
        overrides: [
          sessionPanelsProvider.overrideWith2((id) => _StaticPanels(id, bigView)),
          timelineEditableProvider.overrideWithValue(false),
        ],
      ),
    );
    await tester.tap(find.text('open'));
    await pumpFrames(tester, 8);

    // Task tree uses ListView.builder: top task visible, far-offscreen task #59 not built.
    expect(find.text('任务条目 #0'), findsWidgets);
    expect(find.text('任务条目 #59', skipOffstage: false), findsNothing);

    // Switch to chronicle: top report visible, far-offscreen report #39 not built.
    await tester.tap(find.textContaining('时间脉络'));
    await pumpFrames(tester, 6);
    expect(find.textContaining('第 0 条周期报告正文内容'), findsOneWidget);
    expect(find.textContaining('第 39 条周期报告正文内容', skipOffstage: false), findsNothing);
    // Live pulse indicator is isolated inside a RepaintBoundary.
    expect(
      find.ancestor(of: find.byType(ScaleTransition).first, matching: find.byType(RepaintBoundary)),
      findsWidgets,
    );
  });
}

class _StaticPanels extends SessionPanelsController {
  _StaticPanels(super.sessionId, this.view);

  final TimelineView view;

  @override
  SessionPanels build() => SessionPanels(timeline: view);
}

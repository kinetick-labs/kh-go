import 'package:dsh_app/state/agents_state.dart';
import 'package:dsh_app/state/session_detail_state.dart';
import 'package:dsh_app/ui/session/session_detail_page.dart';
import 'package:flutter_test/flutter_test.dart';

import '../chat/support/harness.dart';

class _Panels extends SessionPanelsController {
  _Panels(super.sessionId);

  @override
  SessionPanels build() => SessionPanels.empty;
}

void main() {
  Future<void> pumpPage(WidgetTester tester, {required bool fromSubagents}) async {
    usePhoneView(tester);
    final harness = ChatHarness(session: 's1', connected: false);
    await tester.pumpWidget(
      testApp(
        fromSubagents
            ? const SessionDetailPage(sessionId: 's1', initialTab: SessionTab.subagents)
            : const SessionDetailPage(sessionId: 's1'),
        overrides: [
          ...harness.overrides,
          subagentLineageProvider.overrideWith((ref, sessionId) => const []),
          sessionPanelsProvider.overrideWith2(_Panels.new),
        ],
      ),
    );
    await pumpFrames(tester, 6);
  }

  testWidgets('The subagent entry selects the subagent and shows an empty state when there is no assignment record', (tester) async {
    await pumpPage(tester, fromSubagents: true);
    final tabs = tester.widget<GlassSegments>(find.byType(GlassSegments));
    expect(tabs.labels, contains('Subagent'));
    expect(tabs.labels[tabs.controller.index], 'Subagent');
    expect(find.byType(SubagentsTab), findsOneWidget);
    expect(find.text('No subagents dispatched'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('The regular details entry still defaults to trace when there is no task-dispatch record and does not add a subagent tab', (tester) async {
    await pumpPage(tester, fromSubagents: false);
    final tabs = tester.widget<GlassSegments>(find.byType(GlassSegments));
    expect(tabs.labels, isNot(contains('Subagent')));
    expect(tabs.labels[tabs.controller.index], 'Trace');
    expect(find.byType(TrajectoryTab), findsOneWidget);
    expect(find.text('No subagents dispatched'), findsNothing);
    expect(tester.takeException(), isNull);
  });
}

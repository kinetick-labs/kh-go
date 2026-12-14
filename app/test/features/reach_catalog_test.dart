import 'package:dsh_app/state/bots_state.dart';
import 'package:dsh_app/state/session_search.dart';
import 'package:dsh_app/state/sessions_state.dart';
import 'package:dsh_app/ui/common/tile_grid.dart';
import 'package:dsh_app/ui/features/all_features_page.dart';
import 'package:dsh_app/ui/features/feature_catalog.dart';
import 'package:dsh_app/ui/files/files_page.dart';
import 'package:dsh_app/ui/forum/forum_home_page.dart';
import 'package:dsh_app/ui/shell/session_search_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../search/support.dart';
import '../shell/golden_harness.dart';

FeatureItem item(String id) => featureSections.expand((section) => section.items).singleWhere((item) => item.id == id);

class _Inbox extends DsBotInboxController {
  @override
  DsBotInbox build() => const DsBotInbox();

  void counts(Map<String, int> unread) => state = DsBotInbox(unread: unread);
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('The forum has a native entry point, file titles match, and search uses the action returned in the results', () {
    final forum = item('forum');
    expect(forum.title, 'Forum');
    expect(forum.native!(null), isA<ForumHomePage>());
    expect(forum.web, isNull);
    final files = item('files');
    expect(files.title, 'File');
    expect(files.native!('s1'), isA<WorkspaceFilesPage>());
    expect(item('search').action, isNotNull);
    expect(item('search').native, isNull);
  });

  test('Only engine voice and the web version retain the web entry point', () {
    final webIds = featureSections
        .expand((section) => section.items)
        .where((item) => item.web != null)
        .map((item) => item.id)
        .toSet();
    expect(webIds, {'voice-input', 'web'});
  });

  testWidgets('DS Bot badge aggregates unread in real time, hides zero, caps above 99', (tester) async {
    final inbox = _Inbox();
    final tile = FeatureTileFor(item: item('ds-bot'), tint: 2, onOpen: () {});
    await tester.pumpWidget(
      goldenApp(
        brightness: Brightness.light,
        overrides: [dsBotInboxProvider.overrideWith(() => inbox)],
        home: Scaffold(body: SizedBox(width: 200, child: tile)),
      ),
    );
    await tester.pumpAndSettle();
    String? badge() => tester.widget<FeatureCard>(find.byType(FeatureCard)).badge;
    expect(badge(), isNull);

    inbox.counts({'bot': 2, 'room': 5});
    await tester.pumpAndSettle();
    expect(badge(), '7');
    expect(find.text('7'), findsOneWidget);

    inbox.counts({'bot': 99});
    await tester.pumpAndSettle();
    expect(badge(), '99');
    inbox.counts({'bot': 99, 'room': 1});
    await tester.pumpAndSettle();
    expect(badge(), '99+');
    expect(find.text('99+'), findsOneWidget);

    inbox.counts({});
    await tester.pumpAndSettle();
    expect(badge(), isNull);
    expect(find.text('99+'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Full feature search results return to the home page and select the corresponding conversation', (tester) async {
    usePhoneSurface(tester);
    final backend = FakeContentSearch();
    await tester.pumpWidget(
      goldenApp(
        brightness: Brightness.light,
        overrides: [
          sessionsProvider.overrideWith(() => SearchSessions(sampleSearchSessions())),
          sessionContentSearchProvider.overrideWithValue(backend),
          currentSessionProvider.overrideWith(() => FakeCurrentSession('s1')),
        ],
        home: Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: TextButton(
                onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => AllFeaturesPage(
                      sections: [
                        FeatureSection('Host & Settings', [item('search')]),
                      ],
                    ),
                  ),
                ),
                child: const Text('Home entry'),
              ),
            ),
          ),
        ),
      ),
    );
    final container = ProviderScope.containerOf(tester.element(find.byType(MaterialApp)));
    await tester.tap(find.text('Home entry'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Search chats'));
    await tester.pumpAndSettle();
    expect(find.byType(SessionSearchPage), findsOneWidget);
    expect(container.read(currentSessionProvider), 's1');
    await tester.enterText(find.byType(TextField), 'Login');
    await tester.pump(SessionSearchController.debounce);
    await tester.pumpAndSettle();
    final result = find.ancestor(of: find.text('Add remember password to the login page'), matching: find.byType(SearchResultTile));
    expect(result, findsOneWidget);
    await tester.tap(result);
    await tester.pumpAndSettle();
    expect(container.read(currentSessionProvider), 's2');
    expect(find.byType(SessionSearchPage), findsNothing);
    expect(find.byType(AllFeaturesPage), findsNothing);
    expect(find.text('Home entry'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}

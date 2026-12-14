// The drawer's folder and multi-select flows against an in-memory host:
// create a folder, file a conversation in it (and undo), delete a folder
// (and undo), filter, and bulk archive with undo.
//
//   flutter test test/drawer/drawer_flows_test.dart

import 'package:dsh_app/state/drawer_view_state.dart';
import 'package:dsh_app/state/session_attention_state.dart';
import 'package:dsh_app/state/connection_state.dart';
import 'package:dsh_app/state/sessions_state.dart';
import 'package:dsh_app/state/workspaces_state.dart';
import 'package:dsh_app/ui/common/capsule_chip.dart';
import 'package:dsh_app/ui/shell/drawer/drawer_filter_bar.dart';
import 'package:dsh_app/ui/shell/drawer/folder_header.dart';
import 'package:dsh_app/ui/shell/drawer/selection_bars.dart';
import 'package:dsh_app/ui/shell/drawer/session_tile.dart';
import 'package:dsh_app/ui/shell/home_shell.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../shell/golden_harness.dart';
import '../workspace/support.dart';
import 'support.dart';

Future<void> _settle(WidgetTester tester) async {
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 450));
  await tester.pump(const Duration(milliseconds: 450));
}

Future<(DrawerHost, ProviderContainer)> _start(
  WidgetTester tester, {
  Map<String, Object> prefs = const {},
  Map<String, PendingKind> pending = const {},
}) async {
  SharedPreferences.setMockInitialValues(prefs);
  final host = DrawerHost();
  final midnight = DateTime(DateTime.now().year, DateTime.now().month, DateTime.now().day);
  host.seedSession('s1', 'Fix login button', midnight.add(const Duration(seconds: 3)), running: true);
  host.seedSession('s2', 'Dark mode', midnight.add(const Duration(seconds: 2)));
  host.seedSession('s3', 'proot intro', midnight.add(const Duration(seconds: 1)));
  host.pinned = ['s3'];
  usePhoneSurface(tester);
  await tester.pumpWidget(
    goldenApp(
      brightness: Brightness.light,
      home: HomeShell(chatBuilder: (_) => const SizedBox.expand(), initiallyOpen: true),
      overrides: [
        ...workspaceOverrides(host, prefs: const WorkspacePrefs(loaded: true), current: 's2'),
        pendingInteractionsProvider.overrideWith(() => FixedPending(pending)),
      ],
    ),
  );
  await _settle(tester);
  final container = ProviderScope.containerOf(tester.element(find.byType(HomeShell)));
  final client = container.read(activeConnectionProvider).value!.client;
  addTearDown(client.close);
  return (host, container);
}

Finder _tile(String title) => find.widgetWithText(SessionTile, title);

void main() {
  testWidgets('a folder can start a new chat without creating an empty engine session', (tester) async {
    final (host, container) = await _start(
      tester,
      prefs: storedView(
        const DrawerView(
          loaded: true,
          folders: [DrawerFolder(id: 'f1', name: 'Work')],
        ),
      ),
    );
    await tester.longPress(find.widgetWithText(DrawerFolderHeader, 'Work'));
    await _settle(tester);
    await tester.tap(find.text('New conversation').last);
    await _settle(tester);
    expect(container.read(currentSessionProvider), isNull);
    expect(container.read(pendingSessionFolderProvider), 'f1');
    expect(host.argsOf('session/create'), isEmpty);

    container.read(currentSessionProvider.notifier).select('s2');
    expect(container.read(pendingSessionFolderProvider), isNull);
  });

  testWidgets('New folder from the options sheet, then file a conversation in it and undo', (tester) async {
    final (_, container) = await _start(tester);
    await tester.tap(find.byType(DrawerViewButton));
    await _settle(tester);
    await tester.tap(find.text('New folder'));
    await _settle(tester);
    await tester.enterText(find.byType(TextField), 'Work');
    await tester.pump();
    await tester.tap(find.text('Create'));
    await _settle(tester);
    expect(find.widgetWithText(DrawerFolderHeader, 'Work'), findsOneWidget);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString('drawer.view.local.local'), contains('Work'));

    await tester.longPress(_tile('Dark mode'));
    await _settle(tester);
    await tester.tap(find.text('Move to folder'));
    await _settle(tester);
    await tester.tap(find.text('Work').last);
    await _settle(tester);
    final folderId = container.read(drawerViewProvider).folders.single.id;
    expect(container.read(drawerViewProvider).folderOf, {'s2': folderId});
    expect(find.text('Moved to "Work" '), findsOneWidget);
    // Inside the folder: one indent in.
    final header = tester.getRect(find.widgetWithText(DrawerFolderHeader, 'Work'));
    final title = tester.getRect(find.descendant(of: _tile('Dark mode'), matching: find.text('Dark mode')));
    expect(title.top, greaterThan(header.top));

    await tester.tap(find.text('Undo'));
    await _settle(tester);
    expect(container.read(drawerViewProvider).folderOf, isEmpty);
  });

  testWidgets('deleting a folder keeps its conversations; undo brings it back', (tester) async {
    final (_, container) = await _start(
      tester,
      prefs: storedView(
        const DrawerView(
          loaded: true,
          folders: [
            DrawerFolder(id: 'f1', name: 'Work', sessionIds: ['s1']),
          ],
        ),
      ),
    );
    await tester.longPress(find.widgetWithText(DrawerFolderHeader, 'Work'));
    await _settle(tester);
    await tester.tap(find.text('Delete folder'));
    await _settle(tester);
    expect(find.byType(DrawerFolderHeader), findsNothing);
    expect(_tile('Fix login button'), findsOneWidget);
    await tester.tap(find.text('Undo'));
    await _settle(tester);
    expect(find.widgetWithText(DrawerFolderHeader, 'Work'), findsOneWidget);
    expect(container.read(drawerViewProvider).folderOf, {'s1': 'f1'});
  });

  testWidgets('filters: Running and Pending confirmation show only their matches, or say there are none', (tester) async {
    await _start(tester, pending: {'s3': PendingKind.approval});
    expect(find.descendant(of: _tile('proot intro'), matching: find.text('Pending confirmation')), findsOneWidget);
    await tester.tap(find.widgetWithText(CapsuleChoiceChip, 'Running'));
    await _settle(tester);
    expect(_tile('Fix login button'), findsOneWidget);
    expect(_tile('Dark mode'), findsNothing);
    await tester.tap(find.widgetWithText(CapsuleChoiceChip, 'Pending confirmation 1'));
    await _settle(tester);
    expect(_tile('proot intro'), findsOneWidget);
    expect(_tile('Fix login button'), findsNothing);
    await tester.tap(find.widgetWithText(CapsuleChoiceChip, 'Unread'));
    await _settle(tester);
    expect(find.text('No unread conversations'), findsOneWidget);
  });

  testWidgets('multi-select: delayed archive undo keeps folders, pin and the open one without Host writes', (
    tester,
  ) async {
    final (host, container) = await _start(
      tester,
      prefs: storedView(
        const DrawerView(
          loaded: true,
          folders: [
            DrawerFolder(id: 'f1', name: 'Work', sessionIds: ['s2', 's3']),
          ],
        ),
      ),
    );
    await tester.tap(find.byType(DrawerViewButton));
    await _settle(tester);
    await tester.tap(find.text('Multi-select'));
    await _settle(tester);
    expect(find.byType(SelectionActionBar), findsOneWidget);
    await tester.tap(_tile('Dark mode'));
    await tester.tap(_tile('proot intro'));
    await tester.pump();
    expect(find.text('2 selected'), findsOneWidget);
    await tester.tap(find.descendant(of: find.byType(SelectionActionBar), matching: find.text('Archive')));
    await _settle(tester);
    expect(host.argsOf('workspace/archiveSession'), isEmpty);
    expect(host.argsOf('workspace/unarchiveSession'), isEmpty);
    expect(find.text('Archived 2 conversations'), findsOneWidget);
    expect(host.pinned, ['s3']);
    expect(container.read(drawerViewProvider).folderOf, {'s2': 'f1', 's3': 'f1'});
    expect(container.read(drawerSelectionProvider), isNull);
    expect(container.read(currentSessionProvider), isNull);
    expect(_tile('Dark mode'), findsNothing);

    await tester.tap(find.text('Undo'));
    await _settle(tester);
    await tester.pump(const Duration(seconds: 5));
    expect(host.argsOf('workspace/archiveSession'), isEmpty);
    expect(host.argsOf('workspace/unarchiveSession'), isEmpty);
    expect(host.argsOf('workspace/pinSession'), isEmpty);
    expect(host.archived, isEmpty);
    expect(host.pinned, ['s3']);
    expect(container.read(drawerViewProvider).folderOf, {'s2': 'f1', 's3': 'f1'});
    expect(find.widgetWithText(DrawerFolderHeader, 'Work'), findsOneWidget);
    expect(container.read(currentSessionProvider), 's2');
    expect(_tile('Dark mode'), findsOneWidget);
  });

  testWidgets('long press Multi-select starts with that row; Done ends it', (tester) async {
    final (_, container) = await _start(tester);
    await tester.longPress(_tile('Dark mode'));
    await _settle(tester);
    await tester.tap(find.text('Multi-select'));
    await _settle(tester);
    expect(container.read(drawerSelectionProvider), {'s2'});
    await tester.tap(find.byType(DoneButton));
    await _settle(tester);
    expect(container.read(drawerSelectionProvider), isNull);
  });
}

import 'dart:async';

import 'package:dsh_app/state/easter_egg_state.dart';
import 'package:dsh_app/state/market_stats.dart';
import 'package:dsh_app/state/workshop_account_state.dart';
import 'package:dsh_app/l10n/l10n.dart';
import 'package:dsh_app/state/workshop_submissions_state.dart';
import 'package:dsh_app/ui/common/status_chip.dart';
import 'package:dsh_app/ui/workshop/workshop_mine.dart';
import 'package:dsh_app/ui/workshop/workshop_publish_page.dart';
import 'package:dsh_app/workshop/workshop_models.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../chat/support/harness.dart' show testApp, testTheme, usePhoneView;
import '../../workshop/support.dart' show workshopCaps, workshopMeta, workshopSubmissionJson;
import 'workshop_mine_support.dart';

const _lost = WorkshopException('workshop_timeout', resultUnknown: true);

Widget _page() => const Scaffold(body: CustomScrollView(slivers: [WorkshopMineSliver()]));

Future<ProviderContainer> _open(WidgetTester tester, WorkshopPageWorld world) async {
  await tester.pumpWidget(world.app(_page()));
  await settle(tester);
  return ProviderScope.containerOf(tester.element(find.byType(WorkshopMineSliver)));
}

Future<void> _openDetail(WidgetTester tester) async {
  await tester.tap(find.byType(WorkshopSubmissionRow).first);
  await settle(tester);
  expect(find.text(zh.workshopMineDetailTitle), findsOneWidget);
}

/// Opens the reason field, types [reason] and presses Continue.
Future<void> _askWithdraw(WidgetTester tester, String reason) async {
  await tester.tap(find.text(zh.workshopMineWithdraw));
  await settle(tester);
  if (reason.isNotEmpty) await tester.enterText(find.byType(TextField), reason);
  await tester.tap(find.text(zh.commonContinue));
  await settle(tester);
}

void main() {
  testWidgets('not signed in: explains that submissions are tied to the account, offers sign-in, and does not read the list', (tester) async {
    usePhoneView(tester);
    final world = WorkshopPageWorld(account: authSignedOut);
    await _open(tester, world);

    expect(find.text(zh.workshopMineSignInTitle), findsOneWidget);
    expect(find.text(zh.workshopSignInTitle), findsOneWidget);
    expect(find.text(zh.workshopMinePublish), findsNothing);
    expect(world.client.pages, isEmpty);
    expectNoCodes(tester);

    // Sign-in goes through the GitHub device-code dialog.
    await tester.tap(find.text(zh.workshopSignInTitle));
    await settle(tester);
    expect(world.accountController.signInStarts, 1);
    expect(find.text('TEST-CODE'), findsOneWidget);
  });

  testWidgets('has not yet agreed to hand over credentials: shows the explanation first, agrees to the pair of sources in the explanation, and only then reads the list', (tester) async {
    usePhoneView(tester);
    final world = WorkshopPageWorld(consent: false)
      ..client.readPage = (cursor, status) async => WorkshopSubmissionPage([personalRow()], null);
    await _open(tester, world);

    expect(find.text(zh.workshopMineConsentTitle), findsOneWidget);
    expect(world.client.pages, isEmpty);
    expectNoCodes(tester);

    await tester.tap(find.text(zh.workshopMineConsentAction));
    await settle(tester);
    expect(find.text(zh.workshopDisclosureTitle), findsOneWidget);
    expect(find.text('workshop.example'), findsOneWidget);
    expect(find.text('github.com'), findsOneWidget);
    expect(world.preferences.writes, 0);

    // 「暂不」什么都不记。
    await tester.tap(find.text(zh.workshopDisclosureDecline));
    await settle(tester);
    expect(world.preferences.writes, 0);
    expect(world.client.pages, isEmpty);

    await tester.tap(find.text(zh.workshopMineConsentAction));
    await settle(tester);
    await tester.tap(find.text(zh.workshopDisclosureAccept));
    await settle(tester);
    expect(world.preferences.writes, 1);
    expect(world.client.pages, hasLength(1));
    expect(find.text('Kitty'), findsOneWidget);
  });

  testWidgets('agreed but could not save it locally: still reads the list and explains that it may ask again next time', (tester) async {
    usePhoneView(tester);
    final world = WorkshopPageWorld(consent: false)
      ..preferences.writeDisclosure = (worker, account) async => throw StateError('disk');
    await _open(tester, world);

    await tester.tap(find.text(zh.workshopMineConsentAction));
    await settle(tester);
    await tester.tap(find.text(zh.workshopDisclosureAccept));
    await tester.pump();
    await tester.pump();
    expect(find.text(zh.workshopDisclosureUnsaved), findsOneWidget);
    await settle(tester);
    expect(world.client.pages, hasLength(1));
    expectNoCodes(tester);
  });

  testWidgets('the workshop check failed: one plain-language sentence plus Retry; after Retry the list is read', (tester) async {
    usePhoneView(tester);
    final world = WorkshopPageWorld()
      ..client.readCapabilities = () async => throw const WorkshopException('workshop_network');
    await _open(tester, world);

    expect(find.text(zh.workshopUnavailableTitle), findsOneWidget);
    expect(find.text(zh.workshopErrorNetwork), findsOneWidget);
    expect(world.client.pages, isEmpty);
    expectNoCodes(tester);

    world.client.readCapabilities = null;
    await tester.tap(find.text(zh.commonRetry));
    await settle(tester);
    expect(world.client.pages, hasLength(1));
    expect(find.text(zh.workshopMineEmptyTitle), findsOneWidget);
  });

  testWidgets('list: each row is name, type and version, status; a Submit entry and status filter at the top', (tester) async {
    usePhoneView(tester);
    final world = WorkshopPageWorld()
      ..client.readPage = (cursor, status) async => WorkshopSubmissionPage([
        personalRow(),
        personalRow(id: personalSecondId, status: WorkshopSubmissionStatus.rejected),
        personalRow(id: personalThirdId, status: WorkshopSubmissionStatus.withdrawn),
      ], null);
    await _open(tester, world);

    expect(find.byType(WorkshopSubmissionRow), findsNWidgets(3));
    expect(find.text('Kitty'), findsNWidgets(3));
    expect(find.text('${zh.workshopKindPet} · 1.0.0'), findsNWidgets(3));
    final chips = tester.widgetList<StatusChip>(find.byType(StatusChip)).map((chip) => chip.label).toList();
    expect(chips, [zh.workshopMineStatusPending, zh.workshopMineStatusRejected, zh.workshopMineStatusWithdrawn]);
    // One submission entry point, no second solid button.
    expect(find.text(zh.workshopMinePublish), findsOneWidget);
    expect(find.byType(FilledButton), findsNothing);
    expect(find.text(zh.workshopKindAll), findsOneWidget);
    expect(find.text(zh.workshopMineLoadMore), findsNothing);
    expectNoCodes(tester);
  });

  testWidgets('none at all: empty state includes Submit; after returning from the Submit page, reads the list again', (tester) async {
    usePhoneView(tester);
    final world = WorkshopPageWorld();
    await _open(tester, world);

    expect(find.text(zh.workshopMineEmptyTitle), findsOneWidget);
    // The empty state has its own submit, no extra one at the top.
    expect(find.text(zh.workshopMinePublish), findsOneWidget);
    expect(find.text(zh.workshopKindAll), findsNothing);
    expect(world.client.pages, hasLength(1));

    await tester.tap(find.text(zh.workshopMinePublish));
    await settle(tester);
    expect(find.byType(WorkshopPublishPage), findsOneWidget);
    tester.state<NavigatorState>(find.byType(Navigator)).pop();
    await settle(tester);
    expect(find.byType(WorkshopPublishPage), findsNothing);
    expect(world.client.pages, hasLength(2));
  });

  testWidgets('workshop has paused submissions: the Submit entry is replaced with an explanation, and the list can still be viewed as usual', (tester) async {
    usePhoneView(tester);
    final world = WorkshopPageWorld();
    world.client
      ..value = WorkshopCapabilities.fromJson(workshopCaps(account: authAccount.toString(), uploads: false))
      ..readPage = (cursor, status) async => WorkshopSubmissionPage([personalRow()], null);
    await _open(tester, world);

    expect(find.byType(WorkshopSubmissionRow), findsOneWidget);
    expect(find.text(zh.workshopErrorUploadOff), findsOneWidget);
    expect(find.text(zh.workshopMinePublish), findsNothing);
  });

  testWidgets('failed to read the first time: the empty state has one plain-language sentence plus Retry; after Retry the list appears', (tester) async {
    usePhoneView(tester);
    final world = WorkshopPageWorld()
      ..client.readPage = (cursor, status) async => throw const WorkshopException('workshop_network');
    await _open(tester, world);

    expect(find.text(zh.workshopMineLoadFailed), findsOneWidget);
    expect(find.text(zh.workshopErrorNetwork), findsOneWidget);
    expect(find.byType(WorkshopSubmissionRow), findsNothing);
    expectNoCodes(tester);

    world.client.readPage = (cursor, status) async => WorkshopSubmissionPage([personalRow()], null);
    await tester.tap(find.text(zh.commonRetry));
    await settle(tester);
    expect(find.byType(WorkshopSubmissionRow), findsOneWidget);
    expect(find.text(zh.workshopMineLoadFailed), findsNothing);
  });

  testWidgets('refresh failed: old rows remain, with an explanation and Retry above', (tester) async {
    usePhoneView(tester);
    final world = WorkshopPageWorld()
      ..client.readPage = (cursor, status) async => WorkshopSubmissionPage([personalRow()], null);
    final container = await _open(tester, world);

    world.client.readPage = (cursor, status) async => throw const WorkshopException('workshop_rate_limited');
    await container.read(workshopSubmissionsProvider.notifier).refresh();
    await settle(tester);

    expect(find.byType(WorkshopSubmissionRow), findsOneWidget);
    expect(find.text('${zh.workshopMineStale} ${zh.workshopErrorRateLimited}'), findsOneWidget);
    expect(find.text(zh.commonRetry), findsOneWidget);
    expectNoCodes(tester);

    world.client.readPage = (cursor, status) async => WorkshopSubmissionPage([personalRow()], null);
    await tester.tap(find.text(zh.commonRetry));
    await settle(tester);
    expect(find.textContaining(zh.workshopMineStale), findsNothing);
  });

  testWidgets('load more: appends the next page, hides when there is no next page; when busy, other actions only show a hint', (tester) async {
    usePhoneView(tester);
    final second = Completer<WorkshopSubmissionPage>();
    final world = WorkshopPageWorld()
      ..client.readPage = (cursor, status) =>
          cursor == null ? Future.value(WorkshopSubmissionPage([personalRow()], personalFirstId)) : second.future;
    await _open(tester, world);

    expect(find.byType(WorkshopSubmissionRow), findsOneWidget);
    await tester.tap(find.text(zh.workshopMineLoadMore));
    await tester.pump();
    // The next page is loading: the button gives way to a small spinner, filters are not accepted.
    expect(find.text(zh.workshopMineLoadMore), findsNothing);
    await tester.tap(find.text(zh.workshopMineStatusRejected));
    await tester.pump();
    await tester.pump();
    expect(find.text(zh.workshopErrorBusy), findsOneWidget);
    expect(world.client.pages, hasLength(2));

    second.complete(WorkshopSubmissionPage([personalRow(id: personalSecondId)], null));
    await settle(tester);
    expect(find.byType(WorkshopSubmissionRow), findsNWidgets(2));
    expect(find.text(zh.workshopMineLoadMore), findsNothing);
    expect(world.client.pages.last.cursor, personalFirstId);
  });

  testWidgets('filter by status: requests only that status; if none, says there are no submissions of this type, and the Submit entry remains', (tester) async {
    usePhoneView(tester);
    final world = WorkshopPageWorld()
      ..client.readPage = (cursor, status) async =>
          WorkshopSubmissionPage(status == null ? [personalRow()] : const [], null);
    await _open(tester, world);

    await tester.tap(find.text(zh.workshopMineStatusRejected));
    await settle(tester);
    expect(world.client.pages.last.status, WorkshopSubmissionStatus.rejected);
    expect(find.text(zh.workshopMineEmptyFiltered), findsOneWidget);
    expect(find.byType(WorkshopSubmissionRow), findsNothing);
    expect(find.text(zh.workshopMinePublish), findsOneWidget);

    await tester.tap(find.text(zh.workshopKindAll));
    await settle(tester);
    expect(world.client.pages.last.status, isNull);
    expect(find.byType(WorkshopSubmissionRow), findsOneWidget);
  });

  testWidgets('switched accounts: the previous account’s rows disappear immediately, and the new account’s rows appear only after they are read', (tester) async {
    usePhoneView(tester);
    final world = WorkshopPageWorld()
      ..client.readPage = (cursor, status) async => WorkshopSubmissionPage([personalRow()], null);
    await _open(tester, world);
    expect(find.byType(WorkshopSubmissionRow), findsOneWidget);

    final next = Completer<WorkshopSubmissionPage>();
    world.client.readPage = (cursor, status) => next.future;
    world.accountController.emit(
      authSignedIn(
        credential: const WorkshopAccountCredential('TEST_ONLY_KEY_B'),
        userId: 43,
      ),
    );
    await settle(tester, 4);
    expect(find.byType(WorkshopSubmissionRow), findsNothing);
    expect(find.text('Kitty'), findsNothing);

    next.complete(WorkshopSubmissionPage([personalRow(id: personalSecondId, userId: 43)], null));
    await settle(tester);
    expect(find.byType(WorkshopSubmissionRow), findsOneWidget);
  });

  testWidgets('pull-to-refresh entry: rereads when possible; does not throw when not signed in or when reading fails', (tester) async {
    usePhoneView(tester);
    final world = WorkshopPageWorld();
    late WidgetRef pageRef;
    await tester.pumpWidget(
      world.app(
        Scaffold(
          body: Consumer(
            builder: (context, ref, _) {
              pageRef = ref;
              return const CustomScrollView(slivers: [WorkshopMineSliver()]);
            },
          ),
        ),
      ),
    );
    await settle(tester);
    expect(world.client.pages, hasLength(1));

    await refreshWorkshopMine(pageRef);
    expect(world.client.pages, hasLength(2));

    world.client.readPage = (cursor, status) async => throw StateError('boom');
    await refreshWorkshopMine(pageRef);
    expect(world.client.pages, hasLength(3));
    await settle(tester);
    expectNoCodes(tester);

    world.accountController.emit(authSignedOut);
    await settle(tester, 4);
    await refreshWorkshopMine(pageRef);
    expect(world.client.pages, hasLength(3));
  });

  group('single item details', () {
    testWidgets('rejected: one status sentence, review comments, two timestamps, and can be withdrawn', (tester) async {
      usePhoneView(tester);
      final world = WorkshopPageWorld()
        ..client.readPage = (cursor, status) async =>
            WorkshopSubmissionPage([personalRow(status: WorkshopSubmissionStatus.rejected)], null);
      await _open(tester, world);
      await _openDetail(tester);

      expect(find.text(zh.workshopMineAboutRejected), findsOneWidget);
      expect(find.text(zh.workshopMineReviewReason), findsOneWidget);
      expect(find.text('review reason'), findsOneWidget);
      expect(find.text(zh.workshopMineCreatedAt), findsOneWidget);
      expect(find.text(zh.workshopMineUpdatedAt), findsOneWidget);
      expect(find.text(zh.workshopMineWithdraw), findsOneWidget);
      expectNoCodes(tester);
    });

    testWidgets('withdrawn: shows the withdrawal reason and no longer offers withdrawal', (tester) async {
      usePhoneView(tester);
      final world = WorkshopPageWorld()
        ..client.readPage = (cursor, status) async =>
            WorkshopSubmissionPage([personalRow(status: WorkshopSubmissionStatus.withdrawn)], null);
      await _open(tester, world);
      await _openDetail(tester);

      expect(find.text(zh.workshopMineAboutWithdrawn), findsOneWidget);
      expect(find.text(zh.workshopMineWithdrawReason), findsOneWidget);
      expect(find.text('author withdrew'), findsOneWidget);
      expect(find.text(zh.workshopMineWithdraw), findsNothing);
    });

    testWidgets('refresh this item: rereads only this item, the newly read status appears immediately, and the row in the list changes too', (tester) async {
      usePhoneView(tester);
      final world = WorkshopPageWorld()
        ..client.readPage = ((cursor, status) async => WorkshopSubmissionPage([personalRow()], null))
        ..client.readSubmission = (id) async => personalRow(id: id, status: WorkshopSubmissionStatus.approved);
      await _open(tester, world);
      await _openDetail(tester);
      expect(find.text(zh.workshopMineAboutPending), findsOneWidget);

      await tester.tap(find.byTooltip(zh.workshopMineRefreshOne));
      await settle(tester);
      expect(world.client.details, [personalFirstId]);
      expect(world.client.pages, hasLength(1));
      expect(find.text(zh.workshopMineAboutApproved), findsOneWidget);
      // The status in the detail and the row behind it in the list.
      expect(find.widgetWithText(StatusChip, zh.workshopMineStatusApproved), findsNWidgets(2));
    });

    testWidgets('this item failed to refresh: explains that the previous status is shown, and no error code appears', (tester) async {
      usePhoneView(tester);
      final world = WorkshopPageWorld()
        ..client.readPage = ((cursor, status) async => WorkshopSubmissionPage([personalRow()], null))
        ..client.readSubmission = (id) async => throw const WorkshopException('workshop_account_unavailable');
      await _open(tester, world);
      await _openDetail(tester);

      await tester.tap(find.byTooltip(zh.workshopMineRefreshOne));
      await settle(tester);
      expect(find.text('${zh.workshopMineDetailStale} ${zh.workshopErrorAccountDown}'), findsOneWidget);
      expect(find.text(zh.workshopMineAboutPending), findsOneWidget);
      expectNoCodes(tester);
    });

    testWidgets('withdraw: asks for a reason first, then confirms; Cancel does not send; only after confirmation sends once, and on success the status becomes withdrawn', (tester) async {
      usePhoneView(tester);
      final world = WorkshopPageWorld()
        ..client.readPage = (cursor, status) async => WorkshopSubmissionPage([personalRow()], null);
      await _open(tester, world);
      await _openDetail(tester);

      // No reason written: one line under the field, no confirmation dialog.
      await _askWithdraw(tester, '');
      expect(find.text(zh.workshopMineReasonEmpty), findsOneWidget);
      expect(find.text(zh.workshopMineWithdrawConfirmTitle), findsNothing);

      await tester.enterText(find.byType(TextField), 'Wrong file uploaded');
      await tester.tap(find.text(zh.commonContinue));
      await settle(tester);
      expect(find.text(zh.workshopMineWithdrawConfirmTitle), findsOneWidget);
      expect(find.text(zh.workshopMineWithdrawConfirmMessage('Kitty')), findsOneWidget);
      expect(world.client.withdrawals, isEmpty);

      await tester.tap(find.text(zh.commonCancel).last);
      await settle(tester);
      expect(world.client.withdrawals, isEmpty);

      await tester.tap(find.text(zh.commonContinue));
      await settle(tester);
      await tester.tap(find.text(zh.workshopMineWithdrawConfirm));
      await tester.pump();
      await tester.pump();
      expect(find.text(zh.workshopMineWithdrawDone), findsOneWidget);
      await settle(tester);
      expect(world.client.withdrawals, [(id: personalFirstId, reason: 'Wrong file uploaded')]);
      expect(find.text(zh.workshopMineAboutWithdrawn), findsOneWidget);
      expect(find.text(zh.workshopMineWithdraw), findsNothing);
      expect(find.byType(TextField), findsNothing);
      expectNoCodes(tester);
    });

    testWidgets('withdrawal explicitly rejected: one plain-language sentence; can edit and try again', (tester) async {
      usePhoneView(tester);
      final world = WorkshopPageWorld()
        ..client.readPage = ((cursor, status) async => WorkshopSubmissionPage([personalRow()], null))
        ..client.withdrawSubmission = (id, reason) async => throw const WorkshopException('workshop_rate_limited');
      await _open(tester, world);
      await _openDetail(tester);

      await _askWithdraw(tester, 'No longer want to publish');
      await tester.tap(find.text(zh.workshopMineWithdrawConfirm));
      await settle(tester);
      expect(find.text(zh.workshopErrorRateLimited), findsOneWidget);
      expect(find.text(zh.commonContinue), findsOneWidget);
      expect(find.text(zh.workshopMineWithdrawDone), findsNothing);
      expectNoCodes(tester);

      // The server does not accept this reason: the error is under the field.
      world.client.withdrawSubmission = (id, reason) async => throw const WorkshopException('workshop_bad_reason');
      await tester.tap(find.text(zh.commonContinue));
      await settle(tester);
      await tester.tap(find.text(zh.workshopMineWithdrawConfirm));
      await settle(tester);
      expect(find.text(zh.workshopMineReasonRejected), findsOneWidget);
      expect(find.text(zh.workshopErrorRateLimited), findsNothing);
      expectNoCodes(tester);
    });

    testWidgets('withdrawal result unknown: says it is uncertain and only offers checking the result; only if it is still not withdrawn does it offer withdrawal again', (tester) async {
      usePhoneView(tester);
      final world = WorkshopPageWorld()
        ..client.readPage = ((cursor, status) async => WorkshopSubmissionPage([personalRow()], null))
        ..client.withdrawSubmission = (id, reason) async => throw _lost;
      await _open(tester, world);
      await _openDetail(tester);

      await _askWithdraw(tester, 'No longer want to publish');
      await tester.tap(find.text(zh.workshopMineWithdrawConfirm));
      await settle(tester);

      expect(find.text(zh.workshopMineWithdrawUnknown), findsOneWidget);
      expect(find.text(zh.workshopMineWithdrawQuery), findsOneWidget);
      // No second blind-withdraw entry point, and it is not called withdrawn.
      expect(find.text(zh.workshopMineWithdraw), findsNothing);
      expect(find.text(zh.commonContinue), findsNothing);
      expect(find.text(zh.workshopMineWithdrawDone), findsNothing);
      expect(find.text(zh.workshopMineAboutPending), findsOneWidget);
      expect(world.client.withdrawals, hasLength(1));
      expectNoCodes(tester);

      // The lookup itself failed: still unknown, still only a lookup.
      world.client.readSubmission = (id) async => throw const WorkshopException('workshop_network');
      await tester.tap(find.text(zh.workshopMineWithdrawQuery));
      await settle(tester);
      expect(find.text(zh.workshopMineWithdrawQuery), findsOneWidget);
      expect(find.text(zh.workshopMineWithdraw), findsNothing);

      // Found it is still there: withdrawing now is not blind withdrawal.
      world.client.readSubmission = (id) async => personalRow(id: id);
      await tester.tap(find.text(zh.workshopMineWithdrawQuery));
      await settle(tester);
      expect(world.client.details, [personalFirstId, personalFirstId]);
      expect(find.text(zh.workshopMineWithdrawStill), findsOneWidget);
      expect(find.text(zh.workshopMineWithdraw), findsOneWidget);
      expect(world.client.withdrawals, hasLength(1));
    });

    testWidgets('withdrawal result unknown, and the check shows it is already withdrawn: states truthfully that it is now withdrawn', (tester) async {
      usePhoneView(tester);
      final world = WorkshopPageWorld()
        ..client.readPage = ((cursor, status) async => WorkshopSubmissionPage([personalRow()], null))
        ..client.withdrawSubmission = ((id, reason) async => throw _lost)
        ..client.readSubmission = (id) async => personalRow(id: id, status: WorkshopSubmissionStatus.withdrawn);
      await _open(tester, world);
      await _openDetail(tester);

      await _askWithdraw(tester, 'No longer want to publish');
      await tester.tap(find.text(zh.workshopMineWithdrawConfirm));
      await settle(tester);
      await tester.tap(find.text(zh.workshopMineWithdrawQuery));
      await settle(tester);

      expect(find.text(zh.workshopMineWithdrawReconciled), findsOneWidget);
      expect(find.text(zh.workshopMineAboutWithdrawn), findsOneWidget);
      expect(find.text(zh.workshopMineWithdrawUnknown), findsNothing);
      expect(find.text(zh.workshopMineWithdraw), findsNothing);
      expect(world.client.withdrawals, hasLength(1));
    });

    testWidgets('another operation was running at confirmation time: the withdrawal was not accepted, only a wait hint is shown, and it is not treated as success', (tester) async {
      usePhoneView(tester);
      final world = WorkshopPageWorld()
        ..client.readPage = (cursor, status) async => WorkshopSubmissionPage([personalRow()], null);
      final container = await _open(tester, world);
      await _openDetail(tester);
      await _askWithdraw(tester, 'No longer want to publish');
      expect(find.text(zh.workshopMineWithdrawConfirmTitle), findsOneWidget);

      final hanging = Completer<WorkshopSubmissionPage>();
      world.client.readPage = (cursor, status) => hanging.future;
      unawaited(container.read(workshopSubmissionsProvider.notifier).refresh());
      await tester.pump();

      await tester.tap(find.text(zh.workshopMineWithdrawConfirm));
      await tester.pump();
      await tester.pump();
      expect(find.text(zh.workshopErrorBusy), findsOneWidget);
      expect(find.text(zh.workshopMineWithdrawDone), findsNothing);
      expect(world.client.withdrawals, isEmpty);

      hanging.complete(WorkshopSubmissionPage([personalRow()], null));
      await settle(tester);
    });

    testWidgets('account switched while details are open: no longer shows this submission from the previous account', (tester) async {
      usePhoneView(tester);
      final world = WorkshopPageWorld()
        ..client.readPage = (cursor, status) async => WorkshopSubmissionPage([personalRow()], null);
      await _open(tester, world);
      await _openDetail(tester);

      world.client.readPage = (cursor, status) async => const WorkshopSubmissionPage([], null);
      world.accountController.emit(
        authSignedIn(
          credential: const WorkshopAccountCredential('TEST_ONLY_KEY_B'),
          userId: 43,
        ),
      );
      await settle(tester);
      expect(find.text(zh.workshopMineAccountChanged), findsOneWidget);
      expect(find.text('Kitty'), findsNothing);
      expect(find.text(zh.workshopMineWithdraw), findsNothing);
    });
  });

  group('360dp wide, font size 1.3', () {
    testWidgets('list and details do not overflow', (tester) async {
      useNarrowLargeText(tester);
      final world = WorkshopPageWorld()
        ..client.readPage = (cursor, status) async => WorkshopSubmissionPage([
          personalRow(),
          personalRow(id: personalSecondId, status: WorkshopSubmissionStatus.rejected),
        ], personalSecondId);
      await _open(tester, world);
      expect(find.byType(WorkshopSubmissionRow), findsNWidgets(2));
      expect(tester.takeException(), isNull);

      await tester.tap(find.byType(WorkshopSubmissionRow).last);
      await settle(tester);
      await tester.tap(find.text(zh.workshopMineWithdraw));
      await settle(tester);
      expect(find.byType(TextField), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('English UI: uses English titles and statuses, and does not overflow', (tester) async {
      useNarrowLargeText(tester);
      AppLocale.use(AppLocale.en);
      addTearDown(() => AppLocale.use(AppLocale.en));
      final en = lookupL10n(AppLocale.en);
      final world = WorkshopPageWorld()
        ..client.readPage = (cursor, status) async =>
            WorkshopSubmissionPage([personalRow(status: WorkshopSubmissionStatus.approved)], null);
      await tester.pumpWidget(
        ProviderScope(
          overrides: world.overrides,
          child: MaterialApp(
            theme: testTheme(Brightness.light),
            locale: AppLocale.en,
            supportedLocales: AppLocale.supported,
            home: _page(),
          ),
        ),
      );
      await settle(tester);

      expect(find.text('Cat'), findsOneWidget);
      expect(find.text(en.workshopMineStatusApproved), findsWidgets);
      expect(find.text(en.workshopMinePublish), findsOneWidget);
      expect(tester.takeException(), isNull);

      await tester.tap(find.byType(WorkshopSubmissionRow));
      await settle(tester);
      expect(find.text(en.workshopMineAboutApproved), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('approved works display a summary of creator work data, deduplicate multiple versions of the same work, and trigger creator Easter egg badges and milestone congratulations', (tester) async {
      usePhoneView(tester);
      SharedPreferences.setMockInitialValues({});
      WorkshopSubmission approvedRow({
        required String sid,
        required String kind,
        required String id,
        required String version,
        required String zhTitle,
        required String updatedAt,
      }) => WorkshopSubmission.fromJson({
        ...workshopSubmissionJson(
          id: sid,
          status: 'approved',
          metadata: {
            ...workshopMeta(kind: kind, id: id, version: version),
            'title': {'zh': zhTitle, 'en': id},
          },
        ),
        'owner': {'accountOrigin': authAccount.toString(), 'accountId': 42, 'username': 'test-user'},
        'updatedAt': updatedAt,
      });

      final world = WorkshopPageWorld()
        ..client.readPage = (cursor, status) async => WorkshopSubmissionPage([
          // Two approved versions of pet/cat should count as 1 unique work without double-counting stats.
          approvedRow(
            sid: personalFirstId,
            kind: 'pet',
            id: 'cat',
            version: '1.0.0',
            zhTitle: 'Kitty',
            updatedAt: '2026-12-01T00:00:00.000Z',
          ),
          approvedRow(
            sid: personalSecondId,
            kind: 'pet',
            id: 'cat',
            version: '1.1.0',
            zhTitle: 'Kitty New Version',
            updatedAt: '2026-12-05T00:00:00.000Z',
          ),
          approvedRow(
            sid: personalThirdId,
            kind: 'theme',
            id: 'cobalt-codex',
            version: '1.0.0',
            zhTitle: 'Cobalt Blue Manuscript',
            updatedAt: '2026-12-06T00:00:00.000Z',
          ),
        ], null);

      final stats = MarketStatsSnapshot(
        generatedAt: DateTime.utc(2026, 12, 10),
        workshop: const {
          'pet/cat': ItemEngagementStats(downloads: 40, likes: 8),
          'theme/cobalt-codex': ItemEngagementStats(downloads: 80, likes: 15),
        },
      );

      await tester.pumpWidget(
        testApp(
          _page(),
          overrides: [
            ...world.overrides,
            marketStatsProvider.overrideWith((ref) async => stats),
          ],
        ),
      );
      await settle(tester);

      // Creator stats card renders deduplicated totals: 2 works, 120 downloads, 23 likes.
      expect(find.byKey(const ValueKey('workshop-creator-stats-card')), findsOneWidget);
      expect(find.text(zh.workshopMineCreatorStats), findsOneWidget);
      expect(find.text('2'), findsOneWidget);
      expect(find.text('120'), findsOneWidget);
      expect(find.text('23'), findsOneWidget);

      // Easter egg creator badge unlocked and milestone echo queued for Companion Cabin!
      final container = ProviderScope.containerOf(tester.element(find.byType(WorkshopMineSliver)));
      final egg = container.read(easterEggProvider);
      expect(egg.hasBadge(EasterEggBadgeId.workshopCreator), isTrue);
      expect(egg.workshopLikeMilestone, 10);
      expect(egg.workshopDownloadMilestone, 50);
      expect(egg.pendingWorkshopEcho, isNotNull);
      expect(egg.pendingWorkshopEcho!.kind, WorkshopMilestoneKind.likes);
      expect(egg.pendingWorkshopEcho!.topWorkTitle, 'Cobalt Blue Manuscript');
      expectNoCodes(tester);
    });
  });
}

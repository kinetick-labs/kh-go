// Onboarding choice, signing-in state and account page, driven through the UI
// with the real controller against an in-memory Host.

import 'package:dsh_app/state/account_state.dart';
import 'package:dsh_app/state/onboarding_state.dart';
import 'package:dsh_app/ui/account/account_page.dart';
import 'package:dsh_app/ui/account/account_widgets.dart';
import 'package:dsh_app/ui/common/app_sheet.dart';
import 'package:dsh_app/ui/onboarding/api_key_page.dart';
import 'package:dsh_app/ui/onboarding/connect_page.dart';
import 'package:dsh_app/ui/theme/theme.dart';
import 'package:dsh_client/dsh_client.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support.dart';

Future<void> _settle(WidgetTester tester) async {
  await tester.pump();
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 600));
}

ProviderContainer _containerOf(WidgetTester tester, Type type) =>
    ProviderScope.containerOf(tester.element(find.byType(type)));

void main() {
  group('onboarding connect step', () {
    late FakeAccountApi api;
    late FakeBrowser browser;
    late int done;

    Future<void> pumpConnect(WidgetTester tester) async {
      usePhoneSurface(tester);
      await tester.pumpWidget(
        accountApp(
          home: ConnectPage(onDone: () => done++),
          overrides: accountOverrides(api: api, browser: browser),
        ),
      );
      await _settle(tester);
    }

    setUp(() {
      api = FakeAccountApi();
      browser = FakeBrowser();
      done = 0;
    });

    testWidgets('account sign-in is the primary choice; cancel returns to it', (tester) async {
      await pumpConnect(tester);
      expect(find.widgetWithText(FilledButton, 'Sign in with a DeepSeek account'), findsOneWidget);
      expect(find.widgetWithText(OutlinedButton, 'Use an API Key'), findsOneWidget);
      expect(find.text('Set up later'), findsOneWidget);

      await tester.tap(find.text('Sign in with a DeepSeek account'));
      await _settle(tester);
      expect(api.calls, contains('startSignIn:web'));
      expect(find.text('Preparing sign-in'), findsOneWidget);

      api.emit(signedOutView(attempt: attempt(SignInPhase.waitingBrowser)));
      await _settle(tester);
      expect(find.text('Finish signing in in the browser'), findsOneWidget);
      expect(browser.opened.single.queryParameters['theme'], 'light');
      expect(find.text('Reopen the sign-in page'), findsOneWidget);

      await tester.tap(find.text('Cancel sign-in'));
      await _settle(tester);
      expect(api.calls, contains('cancelSignIn:att-1'));
      expect(find.text('Connect DeepSeek'), findsOneWidget);
      expect(find.text('Sign-in did not finish'), findsNothing, reason: 'cancelling is not an error');
      expect(done, 0);
    });

    testWidgets('success shows a short confirmation, then continues and stops asking', (tester) async {
      await pumpConnect(tester);
      await tester.tap(find.text('Sign in with a DeepSeek account'));
      await _settle(tester);
      api.emit(signedOutView(attempt: attempt(SignInPhase.waitingBrowser)));
      await _settle(tester);
      api.emit(signedInView(attempt: attempt(SignInPhase.succeeded)));
      await _settle(tester);

      expect(find.text('Signed in'), findsOneWidget);
      expect(find.text('Welcome, Wulan'), findsOneWidget);
      expect(done, 0);
      await tester.pump(const Duration(seconds: 1));
      expect(done, 1);
      expect(_containerOf(tester, ConnectPage).read(onboardingPrefsProvider).keySkipped, isTrue);
      expect(api.calls, contains('initializeDefaultModel'));
    });

    testWidgets('a failure is explained inline and can be dismissed', (tester) async {
      api.onStart = () async => throw const DshRemoteException('gateway/internal', 'account: no-response');
      await pumpConnect(tester);
      await tester.tap(find.text('Sign in with a DeepSeek account'));
      await _settle(tester);
      expect(find.text('Cannot reach DeepSeek'), findsOneWidget);
      expect(find.text('Check your phone network and try again'), findsOneWidget);

      await tester.tap(find.byTooltip('Close'));
      await _settle(tester);
      expect(find.text('Cannot reach DeepSeek'), findsNothing);
    });

    testWidgets('returning without a result offers to reopen the page', (tester) async {
      await pumpConnect(tester);
      await tester.tap(find.text('Sign in with a DeepSeek account'));
      await _settle(tester);
      api.emit(signedOutView(attempt: attempt(SignInPhase.waitingBrowser)));
      await _settle(tester);

      _containerOf(tester, ConnectPage).read(accountProvider.notifier).noteAppResumed();
      await tester.pump(const Duration(seconds: 2));
      await _settle(tester);
      expect(find.text('No sign-in result yet'), findsOneWidget);
      await tester.tap(find.widgetWithText(FilledButton, 'Reopen the sign-in page'));
      await _settle(tester);
      expect(browser.opened, hasLength(2));
      await tester.tap(find.text('Cancel sign-in'));
      await _settle(tester);
    });

    testWidgets('’Use an API Key’ keeps the key path, with a way back', (tester) async {
      await pumpConnect(tester);
      await tester.tap(find.text('Use an API Key'));
      await _settle(tester);
      expect(find.byType(ApiKeyPage), findsOneWidget);
      expect(find.text('Save and continue'), findsOneWidget);

      await tester.tap(find.byTooltip('Back'));
      await _settle(tester);
      expect(find.byType(ApiKeyPage), findsNothing);
      expect(find.text('Sign in with a DeepSeek account'), findsOneWidget);

      await tester.tap(find.text('Use API Key'));
      await _settle(tester);
      await tester.enterText(find.byType(TextField), 'sk-0123456789abcdef0123456789');
      await tester.pump();
      await tester.tap(find.text('Save and continue'));
      await _settle(tester);
      expect(done, 1);
    });

    testWidgets('system back returns from key entry without finishing', (tester) async {
      await pumpConnect(tester);
      expect(tester.widget<PopScope<void>>(find.byType(PopScope<void>)).canPop, isTrue);
      await tester.tap(find.text('Use API Key'));
      await _settle(tester);
      await tester.binding.handlePopRoute();
      await _settle(tester);
      expect(find.byType(ApiKeyPage), findsNothing);
      expect(find.text('Connect DeepSeek'), findsOneWidget);
      expect(done, 0);
    });

    testWidgets('system back cancels a pending browser sign-in', (tester) async {
      await pumpConnect(tester);
      await tester.tap(find.text('Sign in with a DeepSeek account'));
      await _settle(tester);
      api.emit(signedOutView(attempt: attempt(SignInPhase.waitingBrowser)));
      await _settle(tester);
      await tester.binding.handlePopRoute();
      await _settle(tester);
      expect(api.calls, contains('cancelSignIn:att-1'));
      expect(find.text('Connect DeepSeek'), findsOneWidget);
      expect(done, 0);
    });

    testWidgets('’Set up later’ continues without signing in', (tester) async {
      await pumpConnect(tester);
      await tester.tap(find.text('Set up later'));
      await _settle(tester);
      expect(done, 1);
      expect(_containerOf(tester, ConnectPage).read(onboardingPrefsProvider).keySkipped, isTrue);
      expect(api.calls.where((c) => c.startsWith('startSignIn')), isEmpty);
    });
  });

  group('account page', () {
    Future<(FakeAccountApi, FakeBrowser)> pumpPage(WidgetTester tester, FakeAccountApi api) async {
      final browser = FakeBrowser();
      usePhoneSurface(tester);
      await tester.pumpWidget(
        accountApp(
          home: const AccountPage(),
          overrides: accountOverrides(api: api, browser: browser),
        ),
      );
      await _settle(tester);
      return (api, browser);
    }

    testWidgets('shows profile and both wallets; top-up opens the Host\'s link', (tester) async {
      final (api, browser) = await pumpPage(tester, FakeAccountApi(initial: signedInView()));
      expect(find.text('Mist Blue'), findsOneWidget);
      expect(find.text('138****5678'), findsOneWidget);
      expect(find.text('¥128.45'), findsOneWidget);
      expect(find.text('¥10.00'), findsOneWidget);

      await tester.tap(find.text('Top up'));
      await _settle(tester);
      expect(browser.opened.single.toString(), links.topUpUrl);
      expect(api.calls.where((c) => c == 'getBalance'), hasLength(1));
    });

    testWidgets('sign-out asks first, then lands on the sign-in panel', (tester) async {
      final (api, _) = await pumpPage(tester, FakeAccountApi(initial: signedInView()));
      await tester.tap(find.text('Sign out'));
      await _settle(tester);
      expect(find.text('Sign out of DeepSeek account?'), findsOneWidget);
      expect(find.textContaining('API Keys will be kept'), findsOneWidget);

      await tester.tap(find.widgetWithText(TextButton, 'Cancel'));
      await _settle(tester);
      expect(api.calls, isNot(contains('signOut')));

      await tester.tap(find.text('Sign out'));
      await _settle(tester);
      await tester.tap(find.widgetWithText(FilledButton, 'Sign out'));
      await _settle(tester);
      expect(api.calls, contains('signOut'));
      expect(find.text('No API Key needed after signing in'), findsOneWidget);
      expect(find.widgetWithText(FilledButton, 'Sign in with a DeepSeek account'), findsOneWidget);
    });

    testWidgets('sign-out confirms in the danger colours', (tester) async {
      usePhoneSurface(tester);
      await tester.pumpWidget(
        accountApp(
          home: const AccountPage(),
          brightness: Brightness.dark,
          overrides: accountOverrides(api: FakeAccountApi(initial: signedInView())),
        ),
      );
      await _settle(tester);
      await tester.ensureVisible(find.text('Sign out'));
      await tester.tap(find.text('Sign out'));
      await _settle(tester);
      final finder = find.widgetWithText(FilledButton, 'Sign out');
      final button = tester.widget<FilledButton>(finder);
      final colors = DshColors.of(tester.element(finder));
      expect(button.style!.backgroundColor!.resolve({}), colors.danger);
      expect(button.style!.foregroundColor!.resolve({}), colors.onDanger);
    });

    testWidgets('sign-out warns when account tasks are running', (tester) async {
      await pumpPage(tester, FakeAccountApi(initial: signedInView())..runningTasks = true);
      await tester.tap(find.text('Sign out'));
      await _settle(tester);
      expect(find.textContaining('Signing out will immediately stop tasks using the account model'), findsOneWidget);
    });

    testWidgets('a wallet failure keeps the page usable', (tester) async {
      await pumpPage(
        tester,
        FakeAccountApi(initial: signedInView())..balanceError = const AccountQueryFailed('balance'),
      );
      expect(find.text('Balance is temporarily unavailable'), findsOneWidget);
      expect(find.text('Mist Blue'), findsOneWidget);
    });

    testWidgets('signed out: signs in from the page', (tester) async {
      final (api, browser) = await pumpPage(tester, FakeAccountApi());
      await tester.tap(find.widgetWithText(FilledButton, 'Sign in with a DeepSeek account'));
      await _settle(tester);
      api.emit(signedOutView(attempt: attempt(SignInPhase.waitingBrowser)));
      await _settle(tester);
      expect(find.text('Complete sign-in in the browser'), findsOneWidget);
      expect(browser.opened, hasLength(1));
      api.emit(signedInView(attempt: attempt(SignInPhase.succeeded)));
      await _settle(tester);
      expect(find.text('¥128.45'), findsOneWidget);
      expect(find.text('Signed in to DeepSeek account'), findsOneWidget);
    });
  });

  group('small screen, large text: nothing overflows', () {
    const waiting = AccountState(
      phase: AccountPhase.signingIn,
      stage: SignInStage.waitingBrowser,
      authorizeUrl: authorizeUrl,
      connected: true,
      browserHint: BrowserHint.returned,
    );
    final screens = <String, (Widget Function(), AccountState)>{
      'connect': (
        () => ConnectPage(onDone: () {}),
        const AccountState(
          phase: AccountPhase.signedOut,
          connected: true,
          failure: SignInFailure(SignInFailureKind.interrupted),
        ),
      ),
      'connect waiting': (() => ConnectPage(onDone: () {}), waiting),
      'account signed in': (
        () => const AccountPage(),
        const AccountState(
          phase: AccountPhase.signedIn,
          connected: true,
          links: links,
          profile: AccountProfile(
            id: 'u',
            name: 'A DeepSeek user with a really really really long name',
            contact: 'someone.with.a.long.mail@example.com',
          ),
        ),
      ),
      'account signed out': (() => const AccountPage(), const AccountState(phase: AccountPhase.signedOut)),
      'account waiting': (() => const AccountPage(), waiting),
    };
    for (final MapEntry(key: name, value: (build, state)) in screens.entries) {
      testWidgets(name, (tester) async {
        tester.view.devicePixelRatio = 2;
        tester.view.physicalSize = const Size(320 * 2, 568 * 2);
        addTearDown(tester.view.reset);
        await tester.pumpWidget(
          accountApp(
            home: Builder(
              builder: (context) => MediaQuery(
                data: MediaQuery.of(context).copyWith(textScaler: const TextScaler.linear(1.3)),
                child: build(),
              ),
            ),
            overrides: [
              ...accountOverrides(),
              accountProvider.overrideWith(() => FixedAccount(state)),
              accountBalanceProvider.overrideWith(
                (ref) async => const AccountBalance(
                  recharge: [AccountWallet(currency: 'CNY', balance: '123456789.99')],
                  bonus: [
                    AccountWallet(currency: 'CNY', balance: '20'),
                    AccountWallet(currency: 'USD', balance: '3.5'),
                  ],
                ),
              ),
            ],
          ),
        );
        await _settle(tester);
        expect(tester.takeException(), isNull);
      });
    }
  });

  testWidgets('AccountTile reflects the account and opens the page', (tester) async {
    usePhoneSurface(tester);
    final api = FakeAccountApi();
    await tester.pumpWidget(
      accountApp(
        home: const Scaffold(
          body: SafeArea(child: SheetGroup(children: [AccountTile()])),
        ),
        overrides: accountOverrides(api: api),
      ),
    );
    await _settle(tester);
    expect(find.text('Not signed in'), findsOneWidget);

    api.emit(signedInView());
    await _settle(tester);
    expect(find.text('Mist Blue'), findsOneWidget);
    expect(find.text('138****5678'), findsOneWidget);

    await tester.tap(find.byType(AccountTile));
    await _settle(tester);
    expect(find.byType(AccountPage), findsOneWidget);
  });
}

import 'dart:convert';

import 'package:kh_app/state/github_stars_state.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Refreshes once with [answer] standing in for the network; returns the hosts asked.
Future<List<String>> _refresh(ProviderContainer container, http.Response Function(Uri url) answer) async {
  final asked = <String>[];
  await http.runWithClient(
    () => container.read(githubStarsProvider.notifier).refresh(),
    () => MockClient((request) async {
      asked.add(request.url.host);
      return answer(request.url);
    }),
  );
  return asked;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('a fresh count survives a new container and expired counts refresh', () async {
    Future<int?> read(int result, int calls) async {
      final container = ProviderContainer();
      addTearDown(container.dispose);
      expect(
        await _refresh(container, (_) => http.Response(jsonEncode({'stargazers_count': result}), 200)),
        hasLength(calls),
      );
      return container.read(githubStarsProvider);
    }

    expect(await read(100, 1), 100);
    expect(await read(101, 0), 100);
    SharedPreferences.setMockInitialValues({
      'public_count:https://api.github.com/repos/kinetick-labs/kh-go': ['0', '100'],
    });
    expect(await read(102, 1), 102);
  });

  test('GitHub answers directly', () async {
    final container = ProviderContainer();
    addTearDown(container.dispose);
    final asked = await _refresh(container, (_) => http.Response(jsonEncode({'stargazers_count': 41460}), 200));
    expect(container.read(githubStarsProvider), 41460);
    expect(asked, ['api.github.com']);
  });

  test('a GitHub failure leaves the count empty', () async {
    final container = ProviderContainer();
    addTearDown(container.dispose);
    final asked = await _refresh(
      container,
      (_) => http.Response(jsonEncode({'error': 'unavailable'}), 503),
    );
    expect(container.read(githubStarsProvider), isNull);
    expect(asked, ['api.github.com']);
  });

  test('asks at most once in ten minutes, answered or not', () async {
    final container = ProviderContainer();
    addTearDown(container.dispose);
    expect(await _refresh(container, (_) => http.Response('', 503)), hasLength(1));
    expect(container.read(githubStarsProvider), isNull);
    expect(await _refresh(container, (_) => http.Response(jsonEncode({'stargazers_count': 1}), 200)), isEmpty);
  });
}

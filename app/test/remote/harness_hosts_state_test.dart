import 'package:dsh_app/remote/secret_store.dart';
import 'package:dsh_app/state/harness_hosts_state.dart';
import 'package:dsh_app/state/hosts_state.dart' show secretStoreProvider;
import 'package:dsh_client/dsh_client.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  test('saves, reloads and removes a Harness host with its cookie in secure storage', () async {
    SharedPreferences.setMockInitialValues({});
    final secrets = MemorySecretStore();
    final container = ProviderContainer(overrides: [secretStoreProvider.overrideWithValue(secrets)]);
    addTearDown(container.dispose);
    final notifier = container.read(harnessHostsProvider.notifier);
    await notifier.ready;

    final config = HarnessHostConfig(
      id: harnessHostIdFor(Uri.parse('http://192.168.1.20:3080')),
      name: 'Home Harness',
      url: 'http://192.168.1.20:3080',
    );
    final cookie = DshCookie(
      name: 'kh-remote-test',
      value: 'v1.qr.sig',
      authority: '192.168.1.20:3080',
      expiresAt: DateTime.now().add(const Duration(hours: 1)),
    );
    await notifier.save(config, cookie: cookie);

    expect(container.read(harnessHostsProvider).hosts.map((h) => h.id), [config.id]);
    expect(secrets.values.keys, contains('harness_cookie_${config.id}'));
    final loaded = await notifier.cookieFor(config.id);
    expect(loaded?.name, 'kh-remote-test');
    expect(loaded?.value, 'v1.qr.sig');

    await notifier.remove(config.id);
    expect(container.read(harnessHostsProvider).hosts, isEmpty);
    expect(await notifier.cookieFor(config.id), isNull);
    expect(secrets.values, isEmpty);
  });

  test('an expired cookie is treated as absent', () async {
    SharedPreferences.setMockInitialValues({});
    final secrets = MemorySecretStore();
    final container = ProviderContainer(overrides: [secretStoreProvider.overrideWithValue(secrets)]);
    addTearDown(container.dispose);
    final notifier = container.read(harnessHostsProvider.notifier);
    await notifier.ready;
    final config = HarnessHostConfig(id: 'kh-expired', name: 'Old', url: 'https://kh.example.com');
    await notifier.save(
      config,
      cookie: DshCookie(
        name: 'kh-auth-old',
        value: 'v1.old.sig',
        authority: 'kh.example.com',
        expiresAt: DateTime.now().subtract(const Duration(minutes: 1)),
      ),
    );
    expect(await notifier.cookieFor('kh-expired'), isNull);
  });

  test('restores saved hosts from preferences', () async {
    final config = HarnessHostConfig(id: 'kh-1', name: 'Office', url: 'https://kh.example.com');
    SharedPreferences.setMockInitialValues({
      HarnessHostsController.prefsKey: '[{"id":"kh-1","name":"Office","url":"https://kh.example.com"}]',
    });
    final container = ProviderContainer(overrides: [secretStoreProvider.overrideWithValue(MemorySecretStore())]);
    addTearDown(container.dispose);
    final notifier = container.read(harnessHostsProvider.notifier);
    await notifier.ready;
    expect(container.read(harnessHostsProvider).hosts.single.id, config.id);
    expect(container.read(harnessHostsProvider).hosts.single.name, config.name);
  });
}

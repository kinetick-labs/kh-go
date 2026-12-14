// Phone control on a phone without the on-device runtime: the status line
// says the runtime comes first, not "Takes effect after the engine starts" (it never would).

import 'package:dsh_app/runtime/runtime_bridge.dart';
import 'package:dsh_app/ui/phone/phone_control_screen.dart';
import 'package:flutter_test/flutter_test.dart';

import 'harness.dart';

const _missing = RuntimeStatus(
  phase: RuntimePhase.notInstalled,
  bundledVersion: 'r5-dsh0.2.1-rc.2-node24.22.1-ubuntu24.04.5-b3f6c96ee2f2',
  abi: 'arm64-v8a',
);

const _stopped = RuntimeStatus(
  phase: RuntimePhase.installed,
  bundledVersion: 'r5-dsh0.2.1-rc.2-node24.22.1-ubuntu24.04.5-b3f6c96ee2f2',
  installedVersion: 'r5-dsh0.2.1-rc.2-node24.22.1-ubuntu24.04.5-b3f6c96ee2f2',
  abi: 'arm64-v8a',
);

void main() {
  testWidgets('no runtime: points at installing it', (tester) async {
    await pumpPhone(tester, const PhoneControlScreen(), engine: _missing);
    expect(find.text('Available after installing the local runtime environment'), findsOneWidget);
    expect(find.text('Takes effect after engine starts'), findsNothing);
  });

  testWidgets('installed but stopped: still waits for the engine', (tester) async {
    await pumpPhone(tester, const PhoneControlScreen(), engine: _stopped);
    expect(find.text('Takes effect after engine starts'), findsOneWidget);
    expect(find.text('Available after installing the local runtime environment'), findsNothing);
  });
}

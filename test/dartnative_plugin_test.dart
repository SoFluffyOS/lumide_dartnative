import 'package:lumide_dartnative/lumide_dartnative.dart';
import 'package:test/test.dart';

import 'support/fake_host.dart';

void main() {
  test('activates while dn --version still runs', () async {
    final host = FakeHost();
    host.shell.hanging.add('--version');
    final plugin = DartNativePlugin();

    await plugin.onActivate(host).timeout(const Duration(seconds: 2));

    expect(host.commands.registered, contains(cmdRun));
    expect(
        host.shell.ran.map((command) => command.last), contains('--version'));
    await plugin.onDeactivate();
  });

  test('lists the devices again once the SDK is found', () async {
    final host = FakeHost();
    final answers = Map.of(host.shell.answers);
    host.shell.answers.clear();
    final plugin = DartNativePlugin();
    await plugin.onActivate(host);
    await settle();
    expect(plugin.deviceService.devices, isEmpty);

    host.shell.answers.addAll(answers);
    await plugin.sdkService.version(refresh: true);
    await settle();

    expect(plugin.deviceService.selected?.id, 'PHONE-1');
    await plugin.onDeactivate();
  });
}

Future<void> settle() => Future<void>.delayed(const Duration(milliseconds: 20));

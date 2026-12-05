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
}

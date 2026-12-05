import 'package:lumide_dartnative/lumide_dartnative.dart';
import 'package:test/test.dart';

import 'support/fake_host.dart';

void main() {
  late FakeHost host;
  late DeviceService devices;

  setUp(() {
    host = FakeHost();
    final logService = LogService((_) {});
    devices = DeviceService(
      host,
      SdkService(host, logService, fileExists: (_) => false),
      logService,
    );
  });

  test('selects the first physical device after a scan', () async {
    expect(devices.label, isNot('No Devices'));

    await devices.refresh();

    expect(devices.hasScanned, isTrue);
    expect(devices.selected?.id, 'PHONE-1');
    expect(devices.label, 'Test Phone');
  });

  test('scans once for requests made together', () async {
    await Future.wait([devices.refresh(), devices.refresh()]);

    expect(
      host.shell.ran.where((command) => command.contains('devices')),
      hasLength(1),
    );
  });

  test('keeps the picked device across scans', () async {
    await devices.refresh();
    host.window.pick = 'SIM-1';

    await devices.pick();
    await devices.refresh();

    expect(devices.selected?.id, 'SIM-1');
  });

  test('opens the picker at the given position', () async {
    await devices.refresh();

    await devices.pick(position: {'x': 10, 'y': 20});
    await devices.pick();

    expect(host.window.pickedAt, [
      {'x': 10, 'y': 20},
      null,
    ]);
  });

  test('says when there are no devices', () async {
    host.shell.answers.remove('devices --machine');

    await devices.refresh();

    expect(devices.selected, isNull);
    expect(devices.label, 'No Devices');
  });

  test('tells listeners when the devices change', () async {
    var changes = 0;
    devices.onDidChange = () => changes++;

    await devices.refresh();

    expect(changes, greaterThan(0));
  });
}

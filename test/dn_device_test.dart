import 'package:lumide_dartnative/lumide_dartnative.dart';
import 'package:test/test.dart';

import 'support/fake_host.dart';

void main() {
  test('reads the devices dn devices --machine lists', () {
    final devices = DnDevice.parseList(devicesJson);

    expect([for (final device in devices) device.id], ['SIM-1', 'PHONE-1']);
    expect(devices.first.isEmulator, isTrue);
    expect(devices.first.canStartPaused, isTrue);
    expect(devices.first.isIos, isTrue);
    expect(devices.last.canStartPaused, isFalse);
  });

  test('leaves out unsupported devices', () {
    final devices = DnDevice.parseList('''
[{"name": "macOS", "id": "macos", "isSupported": false,
  "targetPlatform": "darwin", "emulator": false}]
''');

    expect(devices, isEmpty);
  });

  test('reads nothing from text that is not a device list', () {
    expect(DnDevice.parseList('No devices found.'), isEmpty);
    expect(DnDevice.parseList(''), isEmpty);
  });

  test('lists physical devices before simulators', () {
    final devices = DnDevice.parseList(devicesJson)..sort(DnDevice.compare);

    expect(devices.first.id, 'PHONE-1');
  });
}

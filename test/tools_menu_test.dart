import 'package:lumide_api/lumide_api.dart';
import 'package:lumide_dartnative/lumide_dartnative.dart';
import 'package:test/test.dart';

import 'support/fake_host.dart';

void main() {
  late FakeHost host;
  var running = false;
  String? deviceName;
  String? version;

  setUp(() {
    host = FakeHost();
    running = false;
    deviceName = null;
    version = null;
  });

  Future<List<QuickPickItem>> open() async {
    await ToolsMenu(
      host,
      isRunning: () => running,
      selectedDeviceName: () => deviceName,
      sdkVersion: () => version,
    ).show();

    return host.window.pickedFrom.last;
  }

  QuickPickItem itemFor(List<QuickPickItem> items, String command) =>
      items.firstWhere((item) => item.payload == command);

  void expectCleanDividers(List<QuickPickItem> items) {
    expect(items.first.isSeparator, isFalse);
    expect(items.last.isSeparator, isFalse);
    for (var i = 1; i < items.length; i++) {
      expect(items[i].isSeparator && items[i - 1].isSeparator, isFalse);
    }
  }

  List<List<String?>> groupsOf(List<QuickPickItem> items) {
    final groups = <List<String?>>[[]];
    for (final item in items) {
      if (item.isSeparator) {
        groups.add([]);
        continue;
      }
      groups.last.add(item.payload as String?);
    }
    return groups;
  }

  test('groups the idle menu in four sections', () async {
    final items = await open();

    expectCleanDividers(items);
    expect(groupsOf(items), [
      [cmdRun, cmdDebug, cmdSelectDevice],
      [cmdTest, cmdPubGet, cmdPubUpgrade, cmdPubOutdated, cmdClean],
      [cmdDoctor, cmdSwitchRelease, cmdUpgrade, cmdDowngrade],
      [cmdSetLicenseKey, cmdTrial],
    ]);
  });

  test('adds the running group while an app runs', () async {
    running = true;

    final items = await open();

    expectCleanDividers(items);
    expect(groupsOf(items)[1], [
      cmdHotReload,
      cmdHotRestart,
      cmdOpenDevTools,
      cmdStop,
    ]);
    expect(groupsOf(items), hasLength(5));
  });

  test('lists Pub Outdated', () async {
    final items = await open();

    expect(itemFor(items, cmdPubOutdated).label, 'Pub Outdated');
  });

  test('shows the device and the release as details', () async {
    deviceName = 'Test Phone';
    version = '1.10.1';

    final items = await open();

    expect(itemFor(items, cmdSelectDevice).detail, 'Test Phone');
    expect(itemFor(items, cmdSwitchRelease).detail, '1.10.1');
    expect(itemFor(items, cmdRun).detail, isNull);
  });

  test('shows no detail when the values are unknown', () async {
    final items = await open();

    expect(itemFor(items, cmdSelectDevice).detail, isNull);
    expect(itemFor(items, cmdSwitchRelease).detail, isNull);
  });

  test('forwards the click position to the picked command', () async {
    host.window.pick = cmdSwitchRelease;

    await ToolsMenu(host, isRunning: () => false).show({
      'position': {'x': 40, 'y': 700.5},
    });

    expect(host.window.pickedAt.single, {'x': 40, 'y': 700});
    expect(host.commands.executedArgs.single, {
      'position': {'x': 40, 'y': 700},
    });
  });

  test('passes no arguments without a position', () async {
    host.window.pick = cmdPubOutdated;

    await open();

    expect(host.window.pickedAt.single, isNull);
    expect(host.commands.executedArgs.single, isNull);
  });

  test('runs the picked command', () async {
    host.window.pick = cmdPubOutdated;

    await open();

    expect(host.commands.executed, [cmdPubOutdated]);
  });
}

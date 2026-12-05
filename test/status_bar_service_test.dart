import 'package:lumide_dartnative/lumide_dartnative.dart';
import 'package:test/test.dart';

import 'support/fake_host.dart';

void main() {
  late FakeHost host;
  late StatusBarService statusBar;

  setUp(() {
    host = FakeHost();
    statusBar = StatusBarService(host);
  });

  const item = 'dartnative.status';
  final version = DnVersion.parse(
    'DartNative 1.10.1 • channel stable • https://dartnative.com\n'
    'Tools • Dart 3.12.2 • DevTools 2.57.0\n',
  );

  test('creates the item before updating it', () async {
    await Future.wait([statusBar.update(null), statusBar.update(version)]);

    expect(host.statusBar.calls, ['create $item', 'update $item']);
    expect(host.statusBar.items[item], version?.label);
  });

  test('creates the item again after it failed', () async {
    host.statusBar.failCreates = 1;

    await expectLater(statusBar.update(null), throwsStateError);
    await statusBar.update(version);

    expect(host.statusBar.calls, ['create $item', 'create $item']);
    expect(host.statusBar.items[item], version?.label);
  });
}

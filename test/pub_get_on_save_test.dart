import 'dart:async';

import 'package:lumide_dartnative/lumide_dartnative.dart';
import 'package:test/test.dart';

void main() {
  late List<String> ran;
  late Set<String> dartNativePackages;
  late Completer<void>? gate;
  late PubGetOnSave pubGetOnSave;

  setUp(() {
    ran = [];
    dartNativePackages = {'/work/my_app'};
    gate = null;
    pubGetOnSave = PubGetOnSave(
      shouldRun: (root) async => dartNativePackages.contains(root),
      pubGet: (root) async {
        ran.add(root);
        await gate?.future;
      },
      debounce: const Duration(milliseconds: 10),
    );
  });

  tearDown(() => pubGetOnSave.dispose());

  Future<void> wait() => Future<void>.delayed(const Duration(milliseconds: 30));

  String uri(String path) => Uri.file(path).toString();

  test('runs dn pub get once for a burst of saves', () async {
    pubGetOnSave
      ..handleSave(uri('/work/my_app/pubspec.yaml'))
      ..handleSave(uri('/work/my_app/pubspec.yaml'));
    await wait();

    expect(ran, ['/work/my_app']);
  });

  test('skips other files and other packages', () async {
    pubGetOnSave
      ..handleSave(uri('/work/my_app/lib/main.dart'))
      ..handleSave(uri('/work/flutter_app/pubspec.yaml'))
      ..handleSave('untitled:pubspec.yaml');
    await wait();

    expect(ran, isEmpty);
  });

  test('queues one more run for saves during a run', () async {
    gate = Completer<void>();
    pubGetOnSave.handleSave(uri('/work/my_app/pubspec.yaml'));
    await wait();
    pubGetOnSave.handleSave(uri('/work/my_app/pubspec.yaml'));
    await wait();
    pubGetOnSave.handleSave(uri('/work/my_app/pubspec.yaml'));
    await wait();
    gate?.complete();
    await wait();

    expect(ran, ['/work/my_app', '/work/my_app']);
  });

  test('stops after dispose', () async {
    pubGetOnSave
      ..handleSave(uri('/work/my_app/pubspec.yaml'))
      ..dispose();
    await wait();

    expect(ran, isEmpty);
  });
}

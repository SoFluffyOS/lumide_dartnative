import 'package:lumide_api/lumide_api.dart';
import 'package:lumide_dartnative/lumide_dartnative.dart';
import 'package:test/test.dart';

import 'support/fake_host.dart';

void main() {
  const dn = '/Users/me/zero/bin/dn';
  const key = 'dnk_0123456789secret';

  late FakeHost host;
  late List<String> log;
  late ProcessHub processHub;
  late SdkCommands commands;

  setUp(() async {
    host = FakeHost();
    log = [];
    processHub = ProcessHub(
      host.shell,
      exitGrace: Duration.zero,
      isWindows: false,
    );
    final logService = LogService(log.add);
    final sdkService = SdkService(
      host,
      logService,
      environment: const {'HOME': '/Users/me'},
      isWindows: false,
      fileExists: (path) => path == dn,
    );
    final projectService = ProjectService(host);
    await projectService.refresh();
    commands = SdkCommands(
      host,
      sdkService,
      DnRunner(host, sdkService, processHub, logService),
      projectService,
      logService,
      fileExists: (path) => path == dn,
    );
  });

  tearDown(() => processHub.dispose());

  String everythingShown() => [
        ...host.window.messages,
        ...log,
        for (final channel in host.window.channels) channel.text.toString(),
      ].join('\n');

  test('stores the license key with dn config and never shows it', () async {
    host.window.input = '  $key  ';
    host.shell.answers['config --license-key $key'] = const ProcessResult(
      exitCode: 0,
      stdout: 'Setting "license-key" value to "dnk_01…et".',
      stderr: '',
    );

    await commands.setLicenseKey();

    expect(host.shell.ran.last, [dn, 'config', '--license-key', key]);
    expect(host.window.messages, ['License key saved.']);
    expect(everythingShown(), isNot(contains(key)));
    expect(everythingShown(), isNot(contains('dnk_01')));
  });

  test('a failed dn config does not show the key either', () async {
    host.window.input = key;
    host.shell.answers['config --license-key $key'] = const ProcessResult(
      exitCode: 1,
      stdout: '',
      stderr: 'Could not write $key',
    );

    await commands.setLicenseKey();

    expect(host.window.messages.single, startsWith('Could not save'));
    expect(everythingShown(), isNot(contains(key)));
  });

  test('stores nothing when the input box is dismissed', () async {
    host.window.input = null;

    await commands.setLicenseKey();

    expect(
      host.shell.ran.where((command) => command.contains('config')),
      isEmpty,
    );
  });

  test('does not ask for a key without the SDK', () async {
    host.shell.answers.remove('--version');
    host.window.input = key;

    await commands.setLicenseKey();

    expect(host.window.messages.single, SdkService.missingMessage);
    expect(
      host.shell.ran.where((command) => command.contains('config')),
      isEmpty,
    );
  });

  test('clears the key with an empty value', () async {
    await commands.clearLicenseKey();

    expect(host.shell.ran.last, [dn, 'config', '--license-key', '']);
    expect(host.window.messages, ['License key cleared.']);
  });

  test('tells whether a key is stored from dn config --machine', () {
    expect(
      SdkCommands.licenseKeyIsSet(
        '{\n  "jdk-dir": "/jdk",\n  "license-key": "dnk_fa…34"\n}',
      ),
      isTrue,
    );
    expect(SdkCommands.licenseKeyIsSet('{\n  "jdk-dir": "/jdk"\n}'), isFalse);
    expect(SdkCommands.licenseKeyIsSet('not json'), isFalse);
  });

  group('pickers', () {
    const releases = ProcessResult(
      exitCode: 0,
      stdout: '1.10.1   2026-12-01  available  ← in use\n'
          '1.10.0   2026-11-22  available\n',
      stderr: '',
    );

    test('Switch Release opens at the given position', () async {
      host.shell.answers['releases'] = releases;

      await commands.switchRelease({
        'position': {'x': 5, 'y': 6},
      });
      await commands.switchRelease();

      expect(host.window.pickedAt, [
        {'x': 5, 'y': 6},
        null,
      ]);
    });

    test('the package picker opens at the given position', () async {
      final host = FakeHost(
        files: {
          '/work/a/pubspec.yaml': appPubspec,
          '/work/b/pubspec.yaml': appPubspec,
        },
      );
      final logService = LogService((_) {});
      final sdkService = SdkService(
        host,
        logService,
        fileExists: (path) => path == dn,
      );
      final projectService = ProjectService(host);
      await projectService.refresh();
      final onPackages = SdkCommands(
        host,
        sdkService,
        DnRunner(host, sdkService, processHub, logService),
        projectService,
        logService,
        fileExists: (path) => path == dn,
      );

      await onPackages.pubOutdated({
        'position': {'x': 7, 'y': 8},
      });
      await onPackages.pubOutdated();

      expect(host.window.pickedAt, [
        {'x': 7, 'y': 8},
        null,
      ]);
    });
  });

  test('switches to the picked release with dn use', () async {
    host.shell.answers['releases'] = const ProcessResult(
      exitCode: 0,
      stdout: 'Release  Date        State\n'
          '1.10.1   2026-12-01  available  ← in use\n'
          '1.10.0   2026-11-22  available\n'
          '1.1.0    2026-10-03  no longer available\n',
      stderr: '',
    );
    host.window.pick = '1.10.0';

    final switching = commands.switchRelease();
    await Future<void>.delayed(const Duration(milliseconds: 20));
    host.shell.emitExit(100, 0);
    await switching;

    expect(
      [for (final item in host.window.pickedFrom.single) item.label],
      ['1.10.1', '1.10.0'],
    );
    expect(host.shell.spawned.single, [dn, 'use', '1.10.0']);
  });

  test('asks before switching to a release that is not recommended', () async {
    host.shell.answers['releases'] = const ProcessResult(
      exitCode: 0,
      stdout: '1.10.1   2026-12-01  available  ← in use\n'
          '1.10.0   2026-11-22  not recommended: broken\n',
      stderr: '',
    );
    host.window
      ..pick = '1.10.0'
      ..confirm = false;

    await commands.switchRelease();

    expect(host.window.confirmations.single, contains('broken'));
    expect(host.shell.spawned, isEmpty);
  });

  test('runs dn pub get in the project', () async {
    final running = commands.pubGet();
    await Future<void>.delayed(const Duration(milliseconds: 20));
    host.shell.emitExit(100, 0);
    await running;

    expect(host.shell.spawned.single, [dn, 'pub', 'get']);
  });
}

import 'package:lumide_api/lumide_api.dart';
import 'package:lumide_dartnative/lumide_dartnative.dart';
import 'package:test/test.dart';

import 'support/fake_host.dart';
import 'support/test_output.dart';

void main() {
  late FakeHost host;
  late ProcessHub processHub;
  late TestRunService tests;

  setUp(() async {
    host = FakeHost();
    processHub = ProcessHub(
      host.shell,
      exitGrace: Duration.zero,
      isWindows: false,
    );
    final logService = LogService((_) {});
    final projectService = ProjectService(host);
    await projectService.refresh();
    tests = TestRunService(
      host,
      projectService,
      SdkService(host, logService, fileExists: (_) => false),
      processHub,
      logService,
      flushInterval: const Duration(milliseconds: 5),
    );
  });

  tearDown(() => processHub.dispose());

  Future<void> settle() =>
      Future<void>.delayed(const Duration(milliseconds: 20));

  Future<FakeTestRun> finishRun(int pid) async {
    host.shell
      ..emitStdout(pid, testMachineOutput)
      ..emitExit(pid, 1);
    final run = host.tests.runs.last;
    await run.ended.future;
    return run;
  }

  test('runs dn test --machine in the project', () async {
    await tests.runAll();

    expect(host.shell.spawned.single, ['dn', 'test', '--machine']);
    final run = await finishRun(100);
    expect(run.summary, '1 passed, 1 failed');
    expect(run.results.map((result) => result.label), contains('adds one'));
  });

  test('runs the tests of the open file', () async {
    host.editor.activeDocumentUri =
        Uri.file('/work/my_app/test/app_test.dart').toString();

    await tests.runFile();

    expect(host.shell.spawned.single.last, 'test/app_test.dart');
  });

  test('says so when the file is not in a DartNative project', () async {
    await tests.runFile({'path': '/work/other/test/a_test.dart'});

    expect(host.shell.spawned, isEmpty);
    expect(host.window.messages.single, contains('not in a DartNative'));
  });

  test('reruns one failed test from the Tests pane', () async {
    await tests.runAll();
    final run = await finishRun(100);
    final failed = run.results.lastWhere(
      (result) => result.label == 'subtracts one',
    );

    await tests.rerun({
      'runId': 'lumide_dartnative:${run.id}',
      'testIds': [failed.id],
    });

    expect(host.shell.spawned.last.skip(3),
        ['--name', r'^subtracts one$', 'test/app_test.dart']);
    expect(host.tests.runs.last.title, 'subtracts one');
  });

  test('stops a run', () async {
    await tests.runAll();

    final stopping = tests.stop();
    await settle();
    host.shell.emitExit(100, 130);
    await stopping;

    expect(host.shell.signals, isNotEmpty);
    expect(host.tests.runs.single.summary, 'Stopped.');
  });

  test('keeps the output in order when Lumide is slow', () async {
    host.window.appendDelay = const Duration(milliseconds: 15);
    await tests.runAll();

    for (var line = 1; line <= 20; line++) {
      host.shell.emitStderr(100, 'line $line\n');
      await Future<void>.delayed(const Duration(milliseconds: 2));
    }
    await finishRun(100);

    final output = host.window.channels.single;
    final lines = [
      for (final line in output.text.toString().split('\n'))
        if (line.startsWith('line ')) line,
    ];
    expect(lines, [for (var line = 1; line <= 20; line++) 'line $line']);
    expect(output.mostWritingAtOnce, 1);
  });

  test('shutting down ends a run that ignores signals in time', () async {
    await tests.runAll();
    final stopwatch = Stopwatch()..start();

    await tests.dispose();

    expect(stopwatch.elapsed, lessThan(const Duration(seconds: 3)));
    expect(host.shell.signals.last, (100, LumideProcessSignal.kill));
  });

  test('tries again to create the output after it failed', () async {
    host.window.failChannels = 1;

    await expectLater(tests.runAll(), throwsStateError);
    await tests.runAll();

    expect(host.window.channels, hasLength(1));
    expect(host.shell.spawned, hasLength(1));
  });

  test('needs the SDK', () async {
    host.shell.answers.remove('--version');

    await tests.runAll();

    expect(host.shell.spawned, isEmpty);
    expect(host.window.messages.single, SdkService.missingMessage);
  });
}

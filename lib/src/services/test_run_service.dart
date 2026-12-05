import 'dart:async';

import 'package:lumide_api/lumide_api.dart';
import 'package:lumide_dartnative/src/constants.dart';
import 'package:lumide_dartnative/src/models/models.dart';
import 'package:lumide_dartnative/src/services/log_service.dart';
import 'package:lumide_dartnative/src/services/output_writer.dart';
import 'package:lumide_dartnative/src/services/process_hub.dart';
import 'package:lumide_dartnative/src/services/project_service.dart';
import 'package:lumide_dartnative/src/services/sdk_service.dart';
import 'package:path/path.dart' as path;

/// Runs `dn test --machine` and shows the results in Lumide's Tests pane.
class TestRunService {
  TestRunService(
    this.context,
    this.projectService,
    this.sdkService,
    this.processHub,
    this.logService, {
    this.flushInterval = const Duration(milliseconds: 100),
  });

  /// Runs remembered for rerunning from the Tests pane.
  static const maxRememberedRuns = 10;

  final LumideContext context;
  final ProjectService projectService;
  final SdkService sdkService;
  final ProcessHub processHub;
  final LogService logService;

  /// How often results and output are sent to Lumide while tests run.
  final Duration flushInterval;

  final Map<String, _ActiveRun> _active = {};
  final Map<String, _RunRecord> _records = {};
  Future<LumideOutputChannel>? _output;

  bool get isRunning => _active.isNotEmpty;

  /// Runs every test of a project.
  Future<void> runAll([Map<String, dynamic>? args]) async {
    final package = await projectService.pickPackage(args: args);
    if (package == null) {
      return;
    }

    await _start(
      package.root,
      const TestInvocation(),
      requestId: _requestIdOf(args),
    );
  }

  /// Runs the tests in the active editor's file, or in a file or folder a
  /// menu passes. A `name` runs only the test or group with that full
  /// name; `kind: test` leaves out tests whose names only start with it.
  Future<void> runFile([Map<String, dynamic>? args]) async {
    final target = _pathFromArgs(args) ?? await _activeDocumentPath();
    if (target == null) {
      await context.window.showMessage(
        'Open a test file to run its tests.',
        type: MessageType.warning,
        title: pluginName,
      );
      return;
    }

    final package = await _packageFor(target);
    if (package == null) {
      await context.window.showMessage(
        'This file is not in a DartNative project.',
        type: MessageType.warning,
        title: pluginName,
      );
      return;
    }

    final name = args?['name'];
    final invocation = switch (name) {
      final String name when name.isNotEmpty => TestInvocation(
          files: [target],
          namePattern: testNamePattern(
            name,
            includeChildren: args?['kind'] != 'test',
          ),
        ),
      _ => TestInvocation(files: [target]),
    };
    await _start(
      package.root,
      invocation,
      title: switch (name) {
        final String name when name.isNotEmpty => name,
        _ => null,
      },
      requestId: _requestIdOf(args),
    );
  }

  /// Runs a remembered run again, or only its tests named in `testIds`, as
  /// the Tests pane asks with `{'runId': …, 'testIds': […]}`.
  Future<void> rerun([Map<String, dynamic>? args]) async {
    final runId = args?['runId'];
    final record = switch (runId) {
      final String id => _lookup(_records, id),
      _ => null,
    };
    if (record == null) {
      logService.warn('Cannot rerun tests: unknown run $runId');
      return;
    }

    final testIds = [
      for (final id in args?['testIds'] as List? ?? const [])
        if (id is String) id,
    ];
    if (testIds.isEmpty) {
      await _start(
        record.root,
        record.invocation,
        title: record.title,
        requestId: _requestIdOf(args),
      );
      return;
    }

    final targets = [
      for (final id in testIds)
        if (record.reporter.targetOf(id) case final target?) target,
    ];
    if (targets.isEmpty) {
      return;
    }

    await _start(
      record.root,
      invocationFor(targets),
      title: switch (targets) {
        [final only] => only.name ?? path.basename(only.file),
        _ => '${targets.length} tests',
      },
      requestId: _requestIdOf(args),
    );
  }

  /// Stops the run named by `runId`, or every run without one.
  Future<void> stop([Map<String, dynamic>? args]) async {
    final runs = switch (args?['runId']) {
      final String runId => [
          if (_lookup(_active, runId) case final active?) active,
        ],
      _ => _active.values.toList(),
    };
    await Future.wait(runs.map(_stopRun));
  }

  /// Ends the test runs quickly, since Lumide gives a plugin only a few
  /// seconds to shut down.
  Future<void> dispose() async {
    await Future.wait([
      for (final active in _active.values.toList())
        _stopRun(
          active,
          escalateAfter: const Duration(milliseconds: 500),
          timeout: const Duration(milliseconds: 1500),
          finishTimeout: const Duration(milliseconds: 500),
        ),
    ]);
  }

  Future<void> _start(
    String root,
    TestInvocation invocation, {
    String? title,
    String? requestId,
  }) async {
    if (await sdkService.version() == null) {
      await context.window.showMessage(
        SdkService.missingMessage,
        type: MessageType.error,
        title: pluginName,
      );
      return;
    }

    final arguments = ['test', '--machine', ...invocation.arguments(root)];
    final runTitle = title ?? 'dn ${arguments.join(' ')}';
    final output = await _channel();

    final LumideTestRun testRun;
    try {
      testRun = await context.tests.createRun(
        title: runTitle,
        output: output,
        runCommand: cmdRerunTests,
        stopCommand: cmdStopTests,
        requestId: requestId,
      );
    } catch (error) {
      logService.error('Could not create a test run', error);
      return;
    }

    final writer = OutputWriter(output, interval: flushInterval)
      ..add('\n> dn ${arguments.join(' ')}\n');
    final reporter = TestMachineReporter(
      projectRoot: root,
      onOutput: (line) => writer.add('$line\n'),
    );
    _remember(
      testRun.id,
      _RunRecord(
        root: root,
        invocation: invocation,
        title: runTitle,
        reporter: reporter,
      ),
    );

    final HostProcess process;
    try {
      process = await processHub.spawn(
        await sdkService.executable(),
        arguments,
        workingDirectory: root,
      );
    } catch (error) {
      logService.error('Could not start dn test', error);
      await writer.close();
      await testRun.end(summary: 'Could not start dn test.');
      return;
    }

    final active = _ActiveRun(
      process: process,
      testRun: testRun,
      reporter: reporter,
      writer: writer,
    );
    _active[testRun.id] = active;
    active.flushTimer =
        Timer.periodic(flushInterval, (_) => _sendResults(active));
    final lines = LineBuffer();
    final stdout = process.stdout
        .listen((chunk) => lines.add(chunk).forEach(reporter.addLine))
        .asFuture<void>();
    final stderr = process.stderr
        .listen((text) => writer.add('${text.trimRight()}\n'))
        .asFuture<void>();
    unawaited(() async {
      final exitCode = await process.exitCode;
      await Future.wait([stdout, stderr]);
      lines.close().forEach(reporter.addLine);
      await _finish(active, exitCode);
    }());
  }

  Future<void> _finish(_ActiveRun active, int exitCode) async {
    active.flushTimer?.cancel();
    active.reporter.finish();

    final summary = switch ((active.cancelled, active.reporter.summary)) {
      (true, _) => 'Stopped.',
      (_, '0 passed') when exitCode != 0 => 'dn test exited with $exitCode.',
      (_, final summary) => summary,
    };
    active.writer.add('$summary\n');
    await active.resultsInFlight;
    _sendResults(active);
    await active.resultsInFlight;
    await active.writer.close();
    try {
      await active.testRun.end(summary: summary);
    } catch (error) {
      logService.error('Could not end the test run', error);
    }
    _active.remove(active.testRun.id);
    active.done.complete();
  }

  /// Sends the results reported since the last call, one request at a
  /// time: while one is on its way, newer results wait for the next call.
  void _sendResults(_ActiveRun active) {
    if (active.resultsInFlight != null) {
      return;
    }

    final results = active.reporter.takePending();
    if (results.isEmpty) {
      return;
    }

    active.resultsInFlight =
        active.testRun.update(results).catchError((Object error) {
      logService.warn('Could not send test results: $error');
    }).whenComplete(() => active.resultsInFlight = null);
  }

  Future<void> _stopRun(
    _ActiveRun active, {
    Duration escalateAfter = const Duration(seconds: 3),
    Duration timeout = const Duration(seconds: 5),
    Duration finishTimeout = const Duration(seconds: 5),
  }) async {
    active.cancelled = true;
    await active.process.stop(escalateAfter: escalateAfter, timeout: timeout);
    await active.done.future.timeout(finishTimeout, onTimeout: () {});
  }

  Future<LumideOutputChannel> _channel() {
    return _output ??= context.window
        .createOutputChannel(channelTests)
        .catchError((Object error) {
      _output = null;
      throw error;
    });
  }

  Future<DartNativePackage?> _packageFor(String filePath) async {
    if (projectService.packageFor(filePath) case final package?) {
      return package;
    }

    await projectService.refresh();
    return projectService.packageFor(filePath);
  }

  void _remember(String runId, _RunRecord record) {
    _records.remove(runId);
    _records[runId] = record;
    while (_records.length > maxRememberedRuns) {
      _records.remove(_records.keys.first);
    }
  }

  /// Lumide may put the plugin id before a run id (`plugin:run-1`).
  static T? _lookup<T>(Map<String, T> byRunId, String runId) {
    if (byRunId[runId] case final direct?) {
      return direct;
    }

    final separator = runId.lastIndexOf(':');
    if (separator < 0) {
      return null;
    }

    return byRunId[runId.substring(separator + 1)];
  }

  static String? _requestIdOf(Map<String, dynamic>? args) =>
      switch (args?[LumideTests.requestIdArgument]) {
        final String requestId => requestId,
        _ => null,
      };

  String? _pathFromArgs(Map<String, dynamic>? args) {
    if (projectService.pathFromMenuContext(args) case final menuPath?) {
      return menuPath;
    }

    return switch (args?['path'] ?? args?['uri']) {
      final String value when value.startsWith('file:') =>
        Uri.parse(value).toFilePath(),
      final String value when value.isNotEmpty => value,
      _ => null,
    };
  }

  Future<String?> _activeDocumentPath() async {
    try {
      return filePathOf(await context.editor.getActiveDocumentUri() ?? '');
    } catch (_) {
      return null;
    }
  }
}

class _RunRecord {
  const _RunRecord({
    required this.root,
    required this.invocation,
    required this.title,
    required this.reporter,
  });

  final String root;
  final TestInvocation invocation;
  final String title;
  final TestMachineReporter reporter;
}

class _ActiveRun {
  _ActiveRun({
    required this.process,
    required this.testRun,
    required this.reporter,
    required this.writer,
  });

  final HostProcess process;
  final LumideTestRun testRun;
  final TestMachineReporter reporter;
  final OutputWriter writer;
  final Completer<void> done = Completer<void>();
  Timer? flushTimer;
  Future<void>? resultsInFlight;
  bool cancelled = false;
}

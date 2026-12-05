import 'dart:async';
import 'dart:convert';

import 'package:lumide_api/lumide_api.dart';
import 'package:lumide_dartnative/lumide_dartnative.dart';
import 'package:test/test.dart';

import 'support/fake_host.dart';

void main() {
  late FakeHost host;
  late ProcessHub processHub;
  late DeviceService deviceService;
  late RunService runService;

  setUp(() async {
    host = FakeHost();
    processHub = ProcessHub(
      host.shell,
      exitGrace: Duration.zero,
      isWindows: false,
    );
    final logService = LogService((_) {});
    final sdkService = SdkService(host, logService, fileExists: (_) => false);
    final projectService = ProjectService(host);
    await projectService.refresh();
    deviceService = DeviceService(host, sdkService, logService);
    runService = RunService(
      host,
      projectService,
      sdkService,
      deviceService,
      processHub,
      logService,
    );
  });

  tearDown(() => processHub.dispose());

  Future<void> settle() =>
      Future<void>.delayed(const Duration(milliseconds: 20));

  void emit(int pid, String event, Map<String, Object?> params) {
    host.shell.emitStdout(
      pid,
      '${jsonEncode([
            {'event': event, 'params': params},
          ])}\n',
    );
  }

  void answer(int pid, int id, {int code = 0, String message = ''}) {
    host.shell.emitStdout(
      pid,
      '${jsonEncode([
            {
              'id': id,
              'result': {'code': code, 'message': message},
            },
          ])}\n',
    );
  }

  Map<String, Object?> lastRequest() {
    final (_, line) = host.shell.written.last;
    final [request as Map<String, Object?>] = jsonDecode(line) as List;
    return request;
  }

  Future<void> startApp() async {
    await runService.run();
    emit(100, 'app.start', {'appId': 'a1', 'deviceId': 'PHONE-1'});
    emit(100, 'app.started', {'appId': 'a1'});
    await settle();
  }

  Future<void> startTwoApps() async {
    host.files
      ..clear()
      ..['/work/a/pubspec.yaml'] = appPubspec
      ..['/work/b/pubspec.yaml'] = appPubspec;
    await runService.projectService.refresh();
    for (final (index, folder) in ['a', 'b'].indexed) {
      await runService.run({
        'context': {
          'selectedPaths': ['/work/$folder/lib/main.dart'],
        },
      });
      emit(100 + index, 'app.start', {'appId': folder, 'deviceId': 'PHONE-1'});
      emit(100 + index, 'app.started', {'appId': folder});
    }
    await settle();
  }

  test('runs the app on the selected device with dn run --machine', () async {
    await runService.run();

    expect(host.shell.spawned.single, [
      'dn',
      'run',
      '--machine',
      '-d',
      'PHONE-1',
      '--debug',
      '-t',
      'lib/main.dart',
    ]);
    expect(host.launch.started.single.deviceId, 'PHONE-1');
    expect(host.window.channels.single.name, 'DartNative Run: my_app');
  });

  test('starts an app once when launched twice at the same time', () async {
    host.shell.spawnGate = Completer<void>();
    final first = runService.run();
    final second = runService.run();
    await settle();
    host.shell.spawnGate?.complete();
    await Future.wait([first, second]);

    expect(host.shell.spawned, hasLength(1));
    expect(host.window.messages, ['my_app is already running.']);
  });

  test('does not start without a device', () async {
    host.shell.answers.remove('devices --machine');

    await runService.run();

    expect(host.shell.spawned, isEmpty);
    expect(host.window.messages.single, startsWith('No device to run on.'));
    expect(host.launch.ended.single.message, startsWith('No device'));
  });

  test('scans again when the last scan found no device', () async {
    host.shell.answers.remove('devices --machine');
    await deviceService.refresh();
    host.shell.answers['devices --machine'] = const ProcessResult(
      exitCode: 0,
      stdout: devicesJson,
      stderr: '',
    );

    await runService.run();

    expect(host.shell.spawned.single, containsAllInOrder(['-d', 'PHONE-1']));
  });

  test('a configured device id wins over the selected one', () async {
    await runService.init();

    await host.launch.launchHandler?.call(
      const LumideLaunchRequest(
        providerId: launchProviderDartNative,
        kind: LumideLaunchKind.run,
        configuration: LumideLaunchConfiguration(
          id: 'custom',
          label: 'Profile on the simulator',
          arguments: {
            'app': '/work/my_app',
            'deviceId': 'SIM-1',
            'mode': 'profile',
            'target': 'lib/main_dev.dart',
          },
        ),
      ),
    );

    expect(
        host.shell.spawned.single,
        containsAllInOrder(
          ['-d', 'SIM-1', '--profile', '-t', 'lib/main_dev.dart'],
        ));
    expect(host.launch.started.single.configurationId, 'custom');
  });

  test('publishes a run configuration for each app', () async {
    await deviceService.refresh();
    await runService.init();

    final configuration = host.launch.configurations.last.single;
    expect(configuration.label, 'my_app');
    expect(configuration.arguments['app'], '/work/my_app');
    expect(configuration.arguments['canLaunch'], isTrue);
    expect(configuration.arguments['deviceLabel'], 'Test Phone');
  });

  test('the build mode option applies to the next run', () async {
    await runService.init();

    await host.launch.configureHandler?.call(
      const LumideLaunchConfigureRequest(
        providerId: launchProviderDartNative,
        actionId: optionBuildMode,
        value: 'release',
      ),
    );
    await runService.run();

    expect(host.shell.spawned.single, contains('--release'));
    expect(host.toolbar.items, isEmpty);
  });

  test('hot reloads through app.restart and shows the result', () async {
    await startApp();
    expect(host.toolbar.items, {cmdHotReload, cmdHotRestart});

    final reload = runService.hotReload();
    await settle();
    final request = lastRequest();
    expect(request['method'], 'app.restart');
    expect(request['params'], {
      'appId': 'a1',
      'fullRestart': false,
      'pause': false,
      'reason': 'manual',
    });
    answer(100, request['id'] as int, message: 'Reloaded 1 of 512 libraries');
    await reload;
    await Future<void>.delayed(const Duration(milliseconds: 100));

    expect(
      host.window.channels.single.text.toString(),
      contains('Reloaded 1 of 512 libraries'),
    );
  });

  test('hot restart asks for a full restart', () async {
    await startApp();

    final restart = runService.hotRestart();
    await settle();
    final request = lastRequest();
    answer(100, request['id'] as int);
    await restart;

    expect((request['params'] as Map)['fullRestart'], isTrue);
  });

  test('a failed reload says why', () async {
    await startApp();

    final reload = runService.hotReload();
    await settle();
    answer(100, lastRequest()['id'] as int, code: 1, message: 'Compile error');
    await reload;

    expect(host.window.messages.single, contains('Compile error'));
  });

  test('saving a Dart file in the app hot reloads it', () async {
    await startApp();

    await runService
        .handleSave(Uri.file('/work/my_app/lib/main.dart').toString());
    await runService.handleSave(Uri.file('/work/other/lib/a.dart').toString());
    await Future<void>.delayed(const Duration(milliseconds: 300));

    expect(host.shell.written, hasLength(1));
    expect((lastRequest()['params'] as Map)['fullRestart'], isFalse);
  });

  test('saving does not reload when the setting is off', () async {
    host.workspace.settings[confHotReloadOnSave] = false;
    await startApp();

    await runService
        .handleSave(Uri.file('/work/my_app/lib/main.dart').toString());
    await Future<void>.delayed(const Duration(milliseconds: 300));

    expect(host.shell.written, isEmpty);
  });

  test('the running-app picker opens at the given position', () async {
    await startTwoApps();

    unawaited(runService.stop({
      'position': {'x': 3, 'y': 4},
    }));
    await settle();

    expect(host.window.pickedAt.last, {'x': 3, 'y': 4});
  });

  test('a toolbar tap opens the running-app picker where it was', () async {
    await startTwoApps();

    for (final id in [cmdHotReload, cmdHotRestart]) {
      unawaited(runService.handleToolbarTap(id, {'x': 30, 'y': 8}));
      await settle();

      expect(host.window.pickedAt.last, {'x': 30, 'y': 8});
    }
    expect(host.window.pickedAt, hasLength(2));
  });

  test('a toolbar tap without a position opens the picker centered', () async {
    await startTwoApps();

    unawaited(runService.handleToolbarTap(cmdHotReload, {}));
    await settle();

    expect(host.window.pickedAt.single, isNull);
  });

  test('a tap on another toolbar item does nothing', () async {
    await startTwoApps();

    await runService.handleToolbarTap('other.item', {'x': 30, 'y': 8});

    expect(host.window.pickedAt, isEmpty);
    expect(host.shell.written, isEmpty);
  });

  test('stops with app.stop and reports the end', () async {
    await startApp();

    final stop = runService.stop();
    await settle();
    expect(lastRequest()['method'], 'app.stop');
    host.shell.emitExit(100, 0);
    await stop;
    await settle();

    expect(runService.runs, isEmpty);
    expect(host.launch.ended.single.exitCode, 0);
    expect(host.toolbar.items, isEmpty);
  });

  test('stops a launch.json configuration without an app', () async {
    await runService.init();
    const configuration = LumideLaunchConfiguration(
      id: 'DartNative App',
      label: 'DartNative App',
      workspaceFolder: '/work',
      arguments: {'target': 'lib/main.dart', 'mode': 'debug'},
    );
    await host.launch.launchHandler?.call(
      const LumideLaunchRequest(
        providerId: launchProviderDartNative,
        kind: LumideLaunchKind.run,
        configuration: configuration,
      ),
    );
    emit(100, 'app.start', {'appId': 'a1', 'deviceId': 'PHONE-1'});
    await settle();

    final stop = host.launch.configureHandler?.call(
      const LumideLaunchConfigureRequest(
        providerId: launchProviderDartNative,
        actionId: 'stop',
        configuration: configuration,
      ),
    );
    await settle();
    expect(lastRequest()['method'], 'app.stop');
    host.shell.emitExit(100, 0);
    await stop;
    await settle();

    expect(runService.runs, isEmpty);
    expect(host.launch.ended.single.configurationId, 'DartNative App');
  });

  test('shutting down ends an app that ignores signals in time', () async {
    await startTwoApps();
    final stopwatch = Stopwatch()..start();

    await runService.dispose();

    expect(stopwatch.elapsed, lessThan(const Duration(seconds: 3)));
    expect(host.shell.written, isEmpty);
    expect(
      host.shell.signals,
      containsAll(
          [(100, LumideProcessSignal.kill), (101, LumideProcessSignal.kill)]),
    );
  });

  test('tells Lumide where the VM service is', () async {
    await runService.run();
    emit(100, 'app.debugPort', {
      'appId': 'a1',
      'wsUri': 'ws://127.0.0.1:50000/abc=/ws',
    });
    await settle();

    expect(
      host.launch.attached.single.vmServiceUri,
      'ws://127.0.0.1:50000/abc=/ws',
    );
  });

  test('opens DevTools on the running app', () async {
    await startApp();
    emit(100, 'app.debugPort', {'wsUri': 'ws://127.0.0.1:50000/abc=/ws'});
    emit(100, 'app.devTools', {'uri': 'http://127.0.0.1:9100'});
    await settle();

    await runService.openDevTools();

    expect(host.window.openedUrls.single, startsWith('http://127.0.0.1:9100'));
    expect(
      Uri.parse(host.window.openedUrls.single).queryParameters['uri'],
      'ws://127.0.0.1:50000/abc=/ws',
    );
  });

  test('reloads for Lumide by configuration id', () async {
    await runService.init();
    await startApp();

    final reload = host.launch.reloadHandler?.call(
      LumideLaunchReloadRequest(
        providerId: launchProviderDartNative,
        kind: LumideLaunchKind.run,
        configurationId: appConfigurationId('/work/my_app'),
      ),
    );
    await settle();
    answer(100, lastRequest()['id'] as int, message: 'Reloaded');
    final result = await reload;

    expect(result?.ok, isTrue);
    expect(host.window.messages, isEmpty);
  });
}

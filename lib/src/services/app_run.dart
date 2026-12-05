import 'dart:async';

import 'package:lumide_api/lumide_api.dart';
import 'package:lumide_dartnative/src/models/models.dart';
import 'package:lumide_dartnative/src/services/process_hub.dart';

/// One app started with `dn run --machine`: reads its events, writes its
/// output, and sends it hot reload, hot restart and stop requests.
class AppRun {
  AppRun({
    required this.package,
    required this.device,
    required this.kind,
    required this.mode,
    required this.event,
    required this.process,
    required void Function(String text) write,
    this.onDebugPort,
    this.onStarted,
    this.stopTimeout = const Duration(seconds: 5),
  }) : _write = write;

  final DartNativePackage package;
  final DnDevice device;
  final LumideLaunchKind kind;
  final BuildMode mode;

  /// The launch as Lumide knows it, for `didStart`/`didEnd`.
  final LumideLaunchEvent event;
  final HostProcess process;
  final void Function(String text) _write;

  /// Called once with the VM service's WebSocket address.
  final void Function(String wsUri)? onDebugPort;

  /// Called once the app runs on the device.
  final void Function()? onStarted;

  /// How long the app has to stop after `app.stop` before it is ended.
  final Duration stopTimeout;

  final MachineRequests _requests = MachineRequests();
  final LineBuffer _lines = LineBuffer();
  List<String>? _restartErrors;
  bool _stopping = false;

  String? _appId;
  String? _vmServiceUri;
  String? _devToolsUri;
  bool _started = false;

  String? get appId => _appId;

  String? get vmServiceUri => _vmServiceUri;

  /// The DevTools page dn serves for this app, when it serves one.
  String? get devToolsUri => _devToolsUri;

  bool get isStarted => _started;

  bool get isDebug => kind == LumideLaunchKind.debug;

  bool get supportsHotReload => mode.supportsHotReload || isDebug;

  /// A name for menus, such as `my_app on iPhone 17`.
  String get label => '${package.name} on ${device.name}';

  /// Reads the process's output until it ends.
  Future<void> forwardOutput() {
    return Future.wait([
      process.stdout.forEach(_addStdout).whenComplete(_flushLines),
      process.stderr.forEach(_write),
    ]);
  }

  /// Hot reloads, or with [fullRestart] hot restarts, the app.
  Future<MachineResult> restart({
    required bool fullRestart,
    String reason = 'manual',
  }) async {
    final appId = _appId;
    if (appId == null || process.hasExited) {
      return const MachineResult(
        code: -1,
        message: 'The app has not started yet.',
      );
    }
    if (!supportsHotReload) {
      return MachineResult(
        code: -1,
        message: 'A ${mode.name} build cannot hot reload.',
      );
    }

    final errors = <String>[];
    _restartErrors = errors;
    try {
      final result = await _send('app.restart', {
        'appId': appId,
        'fullRestart': fullRestart,
        'pause': false,
        'reason': reason,
      });
      return result.withErrors(errors);
    } finally {
      if (identical(_restartErrors, errors)) {
        _restartErrors = null;
      }
    }
  }

  /// Asks the app to stop, and ends the process when it does not.
  Future<void> stop() async {
    if (process.hasExited || _stopping) {
      return;
    }

    _stopping = true;
    if (_appId case final appId?) {
      unawaited(_send('app.stop', {'appId': appId}));
      final stopped = await process.exitCode
          .then((_) => true)
          .timeout(stopTimeout, onTimeout: () => false);
      if (stopped) {
        return;
      }
    }

    await process.stop();
  }

  /// Gives up on requests the app can no longer answer.
  void ended() => _requests.cancelAll();

  Future<MachineResult> _send(
      String method, Map<String, Object?> params) async {
    final (id, result) = _requests.create();
    final written = await process.write(machineRequest(id, method, params));
    if (!written) {
      _requests.fail(id, 'The app is no longer running.');
    }
    return result;
  }

  void _addStdout(String chunk) {
    for (final line in _lines.add(chunk)) {
      _handleLine(line);
    }
  }

  void _flushLines() {
    for (final line in _lines.close()) {
      _handleLine(line);
    }
  }

  void _handleLine(String line) {
    switch (MachineMessage.parse(line)) {
      case MachineText(:final text):
        _write('$text\n');
      case MachineResponse(:final id, :final message):
        _requests.complete(id, message);
      case final MachineEvent event:
        _handleEvent(event);
    }
  }

  void _handleEvent(MachineEvent event) {
    switch (event.event) {
      case 'app.start':
        _appId = event.text('appId');
      case 'app.debugPort':
        final wsUri = event.text('wsUri');
        if (wsUri == null || _vmServiceUri != null) {
          return;
        }
        _vmServiceUri = wsUri;
        onDebugPort?.call(wsUri);
      case 'app.devTools':
        _devToolsUri = event.text('uri');
      case 'app.started':
        if (_started) {
          return;
        }
        _started = true;
        onStarted?.call();
      case 'app.log':
        _handleLog(event);
      case 'app.progress':
        final finished = event.params['finished'] == true;
        if (event.text('message') case final message? when !finished) {
          _write('$message\n');
        }
      case 'app.stop':
        if (event.text('error') case final error?) {
          _write('$error\n');
        }
      case 'daemon.logMessage':
        if (event.text('message') case final message?) {
          _write('$message\n');
        }
    }
  }

  void _handleLog(MachineEvent event) {
    final log = event.text('log');
    if (log == null) {
      return;
    }

    _write(switch (log.endsWith('\n')) {
      true => log,
      false => '$log\n',
    });
    if (event.text('stackTrace') case final stackTrace?) {
      _write('$stackTrace\n');
    }
    if (event.params['error'] == true) {
      _restartErrors?.add(log);
    }
  }
}

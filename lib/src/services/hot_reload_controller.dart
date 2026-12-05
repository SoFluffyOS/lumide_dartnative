import 'dart:async';

import 'package:lumide_dartnative/src/models/models.dart';

/// Sends `app.restart` for a reload or a full restart.
typedef AppRestartSender = Future<MachineResult> Function({
  required bool fullRestart,
});

/// Receives the outcome of every request that was sent, once. [quiet] when
/// the asker reads the result itself, such as an agent or a save, so there
/// is no one to tell beyond the output.
typedef AppRestartResultHandler = FutureOr<void> Function(
  MachineResult result, {
  required bool fullRestart,
  required bool quiet,
});

/// Serializes hot reloads and hot restarts of one app.
///
/// dn rejects a restart while another one runs, so requests run one at a
/// time. A reload asked for while another reload still waits to start joins
/// it instead of queueing a second one. [scheduleReload] debounces bursts
/// such as "Save All".
class HotReloadController {
  HotReloadController({
    required AppRestartSender send,
    AppRestartResultHandler? onResult,
    this.debounce = const Duration(milliseconds: 200),
  })  : _send = send,
        _onResult = onResult;

  final AppRestartSender _send;
  final AppRestartResultHandler? _onResult;
  final Duration debounce;

  Future<void> _tail = Future.value();
  Future<MachineResult>? _waitingReload;
  bool _isWaitingReloadQuiet = false;
  Timer? _debounceTimer;

  /// Reloads the app's code. A [quiet] reload stays quiet unless a reload
  /// that is not joins it.
  Future<MachineResult> reload({bool quiet = false}) {
    if (_waitingReload case final waiting?) {
      _isWaitingReloadQuiet = _isWaitingReloadQuiet && quiet;
      return waiting;
    }

    _isWaitingReloadQuiet = quiet;
    late final Future<MachineResult> reload;
    reload = _enqueue(
      fullRestart: false,
      start: () {
        if (identical(_waitingReload, reload)) {
          _waitingReload = null;
        }
        return _isWaitingReloadQuiet;
      },
    );
    _waitingReload = reload;
    return reload;
  }

  Future<MachineResult> restart({bool quiet = false}) {
    cancelScheduled();
    return _enqueue(fullRestart: true, start: () => quiet);
  }

  /// Reloads quietly once no further call arrives within [debounce].
  void scheduleReload() {
    _debounceTimer?.cancel();
    _debounceTimer = Timer(debounce, () {
      _debounceTimer = null;
      unawaited(reload(quiet: true));
    });
  }

  void cancelScheduled() {
    _debounceTimer?.cancel();
    _debounceTimer = null;
  }

  /// [start] runs as the request leaves the queue and tells whether it is
  /// quiet.
  Future<MachineResult> _enqueue({
    required bool fullRestart,
    required bool Function() start,
  }) {
    final previous = _tail;
    final completer = Completer<MachineResult>();
    _tail = completer.future.then<void>((_) {});
    unawaited(() async {
      await previous;
      final quiet = start();
      final result = await _sendSafely(fullRestart: fullRestart);
      try {
        await _onResult?.call(result, fullRestart: fullRestart, quiet: quiet);
      } catch (_) {
        // Reporting must never stall the queue.
      }
      completer.complete(result);
    }());
    return completer.future;
  }

  Future<MachineResult> _sendSafely({required bool fullRestart}) async {
    try {
      return await _send(fullRestart: fullRestart);
    } catch (error) {
      return MachineResult(code: -1, message: error.toString());
    }
  }
}

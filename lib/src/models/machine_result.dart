import 'dart:async';

/// The answer to a `dn run --machine` request.
///
/// [code] follows the tool's `OperationResult`: `0` means success. Errors,
/// such as "hot restart already in progress", have a non-zero code and the
/// error text as [message].
class MachineResult {
  const MachineResult({
    required this.code,
    required this.message,
    this.cancelled = false,
    this.errors = const [],
  });

  /// The request never got an answer because the app stopped first.
  const MachineResult.cancelled()
      : code = -1,
        message = 'The app is no longer running.',
        cancelled = true,
        errors = const [];

  final int code;
  final String message;
  final bool cancelled;

  /// The errors the app logged while the request ran, such as compile
  /// errors during a reload.
  final List<String> errors;

  bool get isSuccess => code == 0;

  MachineResult withErrors(List<String> errors) {
    return MachineResult(
      code: code,
      message: message,
      cancelled: cancelled,
      errors: List.unmodifiable(errors),
    );
  }

  factory MachineResult.fromResponse(Map<String, Object?> response) {
    if (response['error'] case final Object error) {
      return MachineResult(code: -1, message: error.toString());
    }

    return switch (response['result']) {
      {'code': final num code, 'message': final String message} =>
        MachineResult(code: code.toInt(), message: message),
      {'code': final num code} =>
        MachineResult(code: code.toInt(), message: ''),
      _ => const MachineResult(code: 0, message: ''),
    };
  }
}

/// Matches `dn run --machine` responses to the requests that caused them.
class MachineRequests {
  int _lastId = 0;
  final Map<int, Completer<MachineResult>> _pending = {};

  /// A new request id, and the result its response completes.
  (int, Future<MachineResult>) create() {
    final id = ++_lastId;
    final completer = Completer<MachineResult>();
    _pending[id] = completer;
    return (id, completer.future);
  }

  /// Completes the request [id] answers. False when it answers none.
  bool complete(int id, Map<String, Object?> response) {
    final completer = _pending.remove(id);
    if (completer == null) {
      return false;
    }

    completer.complete(MachineResult.fromResponse(response));
    return true;
  }

  /// Gives up on [id], such as when the request could not be written.
  void fail(int id, String message) {
    _pending.remove(id)?.complete(MachineResult(code: -1, message: message));
  }

  /// Ends every outstanding request as cancelled, such as when the process
  /// exits before answering.
  void cancelAll() {
    final pending = _pending.values.toList();
    _pending.clear();
    for (final completer in pending) {
      completer.complete(const MachineResult.cancelled());
    }
  }
}

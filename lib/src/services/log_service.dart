/// Writes the plugin's own log lines, which Lumide shows in the plugin's
/// output.
class LogService {
  LogService(this._log);

  final void Function(String) _log;

  void info(String message) => _log('[INFO] $message');

  void warn(String message) => _log('[WARN] $message');

  void error(String message, [Object? error, StackTrace? stackTrace]) {
    final details = switch ((error, stackTrace)) {
      (null, _) => '',
      (final error?, null) => ': $error',
      (final error?, final stackTrace?) => ': $error\n$stackTrace',
    };
    _log('[ERROR] $message$details');
  }
}

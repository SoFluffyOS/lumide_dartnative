import 'dart:async';
import 'dart:io' as io;

import 'package:lumide_api/lumide_api.dart';
import 'package:lumide_dartnative/src/constants.dart';
import 'package:lumide_dartnative/src/models/models.dart';
import 'package:lumide_dartnative/src/services/log_service.dart';
import 'package:path/path.dart' as path;

/// Finds the `dn` executable and reads its version.
///
/// The `dartnative.sdkPath` setting wins. Without it, `dn` is looked for
/// where the installer puts it (`~/zero/bin`), then on the `PATH`.
class SdkService {
  SdkService(
    this.context,
    this.logService, {
    Map<String, String>? environment,
    bool? isWindows,
    bool Function(String path)? fileExists,
    this.missingRecheck = const Duration(seconds: 30),
  })  : _environment = environment ?? io.Platform.environment,
        _isWindows = isWindows ?? io.Platform.isWindows,
        _fileExists = fileExists ?? _existsOnDisk;

  final LumideContext context;
  final LogService logService;
  final Map<String, String> _environment;
  final bool _isWindows;
  final bool Function(String path) _fileExists;

  /// How long a missing SDK is remembered before looking again, so
  /// installing it takes effect without restarting.
  final Duration missingRecheck;

  /// Called when the SDK is found, changes release, or goes missing.
  void Function(DnVersion? version)? onDidChangeVersion;

  Future<DnVersion?>? _version;
  DnVersion? _lastVersion;
  bool _knowsVersion = false;
  DateTime? _missingSince;

  path.Context get _paths => switch (_isWindows) {
        true => path.windows,
        false => path.posix,
      };

  String get _dnName => switch (_isWindows) {
        true => 'dn.bat',
        false => executableDn,
      };

  /// The `dn` to run: the path the setting or the installer gives, or `dn`
  /// for the one on the `PATH`.
  Future<String> executable() async {
    final setting = await _sdkPathSetting();
    for (final candidate in candidates(setting)) {
      if (_fileExists(candidate)) {
        return candidate;
      }
    }

    return executableDn;
  }

  /// Where `dn` may be, in order. [setting] is the SDK folder, its `bin`
  /// folder, or `dn` itself.
  List<String> candidates(String setting) {
    final configured = _expandHome(setting.trim());
    if (configured.isNotEmpty) {
      final isExecutable =
          _paths.basenameWithoutExtension(configured) == executableDn;
      return [
        if (isExecutable) configured,
        _paths.join(configured, 'bin', _dnName),
        _paths.join(configured, _dnName),
      ];
    }

    final home = _home;
    return [
      if (home != null) _paths.join(home, 'zero', 'bin', _dnName),
      if (_isWindows) _paths.join(r'C:\', 'zero', 'bin', _dnName),
    ];
  }

  /// The version found last, without looking again; null when unknown.
  DnVersion? get lastVersion => _lastVersion;

  /// The installed SDK's version, or null when there is none.
  Future<DnVersion?> version({bool refresh = false}) {
    final missingSince = _missingSince;
    final recheckMissing = missingSince != null &&
        DateTime.now().difference(missingSince) >= missingRecheck;
    if (refresh || recheckMissing) {
      _version = null;
    }

    return _version ??= _lookUpVersion();
  }

  /// Runs `dn` with [arguments] and waits for it to finish.
  Future<ProcessResult> run(
    List<String> arguments, {
    String? workingDirectory,
  }) async {
    return context.shell.run(
      await executable(),
      arguments,
      workingDirectory: workingDirectory,
    );
  }

  /// The message for a command that needs the SDK when it is missing.
  static const missingMessage =
      'The DartNative SDK was not found. Install it from '
      'dartnative.com/docs/getting-started/installation, or set '
      '"$confSdkPath" in Settings.';

  Future<DnVersion?> _lookUpVersion() async {
    final version = await _readVersion();
    _missingSince = switch (version) {
      null => DateTime.now(),
      _ => null,
    };

    final changed = !_knowsVersion || version != _lastVersion;
    _knowsVersion = true;
    _lastVersion = version;
    if (changed) {
      onDidChangeVersion?.call(version);
    }
    return version;
  }

  Future<DnVersion?> _readVersion() async {
    try {
      final result = await run(const ['--version']);
      final version = DnVersion.parse('${result.stdout}\n${result.stderr}');
      if (version == null) {
        logService.warn('DartNative SDK not found, or its version unreadable.');
      }
      return version;
    } catch (error) {
      logService.warn('DartNative SDK not found: $error');
      return null;
    }
  }

  Future<String> _sdkPathSetting() async {
    try {
      final value = await context.workspace.getConfiguration(confSdkPath);
      return switch (value) {
        final String text => text,
        _ => defaultSdkPath,
      };
    } catch (_) {
      return defaultSdkPath;
    }
  }

  String? get _home => switch (_isWindows) {
        true => _environment['USERPROFILE'],
        false => _environment['HOME'],
      };

  String _expandHome(String value) {
    final home = _home;
    final startsAtHome =
        value == '~' || value.startsWith('~/') || value.startsWith(r'~\');
    if (home == null || !startsAtHome) {
      return value;
    }

    return _paths.join(
        home, value.substring(1).replaceFirst(RegExp(r'^[/\\]'), ''));
  }

  static bool _existsOnDisk(String filePath) {
    try {
      return io.File(filePath).existsSync();
    } catch (_) {
      return false;
    }
  }
}

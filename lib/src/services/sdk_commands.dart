import 'dart:convert';
import 'dart:io' show File;

import 'package:lumide_api/lumide_api.dart';
import 'package:lumide_dartnative/src/constants.dart';
import 'package:lumide_dartnative/src/models/models.dart';
import 'package:lumide_dartnative/src/services/dn_runner.dart';
import 'package:lumide_dartnative/src/services/log_service.dart';
import 'package:lumide_dartnative/src/services/project_service.dart';
import 'package:lumide_dartnative/src/services/sdk_service.dart';
import 'package:path/path.dart' as path;

/// The SDK and package commands: doctor, releases, the license key, and
/// `dn pub` and `dn clean` on a project.
class SdkCommands {
  SdkCommands(
    this.context,
    this.sdkService,
    this.runner,
    this.projectService,
    this.logService, {
    bool Function(String path)? fileExists,
  }) : _fileExists = fileExists ?? ((file) => File(file).existsSync());

  final LumideContext context;
  final SdkService sdkService;
  final DnRunner runner;
  final ProjectService projectService;
  final LogService logService;
  final bool Function(String path) _fileExists;

  Future<void> doctor([Map<String, dynamic>? args]) async {
    if (!await _hasSdk()) {
      return;
    }

    await runner.run(const ['doctor', '-v'], title: 'Running dn doctor');
  }

  Future<void> upgrade([Map<String, dynamic>? args]) async {
    if (!await _hasSdk()) {
      return;
    }

    final upgraded = await runner.run(
      const ['upgrade'],
      title: 'Upgrading DartNative',
    );
    await _afterReleaseChange(upgraded);
  }

  Future<void> downgrade([Map<String, dynamic>? args]) async {
    if (!await _hasSdk()) {
      return;
    }

    final confirmed = await context.window.showConfirmDialog(
      'Go back to the DartNative release you used before?',
      title: 'Downgrade DartNative',
    );
    if (!confirmed) {
      return;
    }

    final downgraded = await runner.run(
      const ['downgrade', '--no-prompt'],
      title: 'Downgrading DartNative',
    );
    await _afterReleaseChange(downgraded);
  }

  /// Lists `dn releases` and switches to the one picked with `dn use`.
  Future<void> switchRelease([Map<String, dynamic>? args]) async {
    if (!await _hasSdk()) {
      return;
    }

    final result = await sdkService.run(const ['releases']);
    final releases = DnRelease.parseList(result.stdout);
    if (result.exitCode != 0 || releases.isEmpty) {
      await _error('Could not list the DartNative releases.');
      return;
    }

    final selected = await context.window.showQuickPick(
      [
        for (final release in releases)
          if (release.canSwitchTo)
            QuickPickItem(
              label: release.version,
              description: _describe(release),
              detail: release.reason,
              payload: release.version,
              icon: switch (release.inUse) {
                true => iconCheck,
                false => iconHistory,
              },
            ),
      ],
      placeholder: 'Switch to a DartNative release',
      position: positionOf(args),
    );
    final release = releases
        .where((release) => release.version == selected?.payload)
        .firstOrNull;
    if (release == null || release.inUse) {
      return;
    }

    final force = release.availability == DnReleaseAvailability.notRecommended;
    if (force) {
      final confirmed = await context.window.showConfirmDialog(
        '${release.version} is not recommended'
        '${_reasonSuffix(release)}. Switch to it anyway?',
        title: 'Switch DartNative Release',
      );
      if (!confirmed) {
        return;
      }
    }

    final switched = await runner.run(
      ['use', release.version, if (force) '--force'],
      title: 'Switching to DartNative ${release.version}',
    );
    await _afterReleaseChange(switched);
  }

  /// Asks for the license key and stores it with `dn config`, in dn's own
  /// settings. The key is never written to the output or the log.
  Future<void> setLicenseKey([Map<String, dynamic>? args]) async {
    final executable = await _confirmedExecutable();
    if (executable == null) {
      return;
    }

    final key = await context.window.showInputBox(
      prompt: 'DartNative license key',
      placeHolder: 'dnk_…',
      password: true,
    );
    final trimmed = key?.trim() ?? '';
    if (trimmed.isEmpty) {
      return;
    }

    final saved = await _configureLicenseKey(executable, trimmed);
    if (!saved) {
      return;
    }

    await context.window.showMessage(
      'License key saved.',
      title: pluginName,
    );
  }

  Future<void> clearLicenseKey([Map<String, dynamic>? args]) async {
    final executable = await _confirmedExecutable();
    if (executable == null) {
      return;
    }

    final confirmed = await context.window.showConfirmDialog(
      'Remove the DartNative license key from this computer?',
      title: 'Clear License Key',
    );
    if (!confirmed) {
      return;
    }

    if (await _configureLicenseKey(executable, '')) {
      await context.window.showMessage(
        'License key cleared.',
        title: pluginName,
      );
    }
  }

  /// Whether dn has a license key stored; null when it cannot tell.
  Future<bool?> hasLicenseKey() async {
    try {
      final result = await sdkService.run(const ['config', '--machine']);
      if (result.exitCode != 0) {
        return null;
      }

      return licenseKeyIsSet(result.stdout);
    } catch (_) {
      return null;
    }
  }

  /// Shows the free trial's state, `dn trial`, and whether a key is set.
  Future<void> trial([Map<String, dynamic>? args]) async {
    if (!await _hasSdk()) {
      return;
    }

    final hasKey = await hasLicenseKey();
    final output = await runner.channel();
    await output.appendLine(switch (hasKey) {
      true => 'A license key is set.',
      false => 'No license key is set.',
      null => 'Could not tell whether a license key is set.',
    });
    await runner.run(const ['trial'], title: 'Checking the trial');
  }

  Future<void> pubGet([Map<String, dynamic>? args]) =>
      _onPackage(args, const ['pub', 'get'], 'Getting packages');

  Future<void> pubUpgrade([Map<String, dynamic>? args]) =>
      _onPackage(args, const ['pub', 'upgrade'], 'Upgrading packages');

  Future<void> pubOutdated([Map<String, dynamic>? args]) =>
      _onPackage(args, const ['pub', 'outdated'], 'Checking packages');

  Future<void> clean([Map<String, dynamic>? args]) =>
      _onPackage(args, const ['clean'], 'Cleaning');

  /// Runs `dn pub get` in [packageRoot] without revealing the output, as
  /// after a `pubspec.yaml` save.
  Future<void> pubGetQuietly(String packageRoot) async {
    if (await sdkService.version() == null) {
      return;
    }

    await runner.run(
      const ['pub', 'get'],
      title: 'Getting packages',
      workingDirectory: packageRoot,
      quiet: true,
    );
  }

  /// Whether `dn config --machine` [output] says a license key is stored.
  static bool licenseKeyIsSet(String output) {
    final start = output.indexOf('{');
    if (start < 0) {
      return false;
    }

    try {
      final decoded = jsonDecode(output.substring(start));
      return switch (decoded) {
        {'license-key': final String key} => key.isNotEmpty,
        _ => false,
      };
    } on FormatException {
      return false;
    }
  }

  Future<void> _onPackage(
    Map<String, dynamic>? args,
    List<String> arguments,
    String title,
  ) async {
    if (!await _hasSdk()) {
      return;
    }

    final package = await projectService.pickPackage(args: args);
    if (package == null) {
      return;
    }

    await runner.run(
      arguments,
      title: '$title in ${package.name}',
      workingDirectory: package.root,
    );
  }

  /// Runs `dn config --license-key` with nothing echoed: neither the
  /// command nor dn's output.
  Future<bool> _configureLicenseKey(String executable, String key) async {
    try {
      final result = await context.shell.run(
        executable,
        ['config', '--license-key', key],
      );
      if (result.exitCode == 0) {
        return true;
      }

      logService.warn('dn config exited with ${result.exitCode}.');
    } catch (_) {
      logService.warn('Could not run dn config.');
    }
    await _error('Could not save the license key. Run "dn doctor" to check '
        'the SDK.');
    return false;
  }

  /// The SDK's `dn` as an absolute path known to exist, or null after
  /// telling the user. A command carrying a secret runs only then, so a
  /// failed start never reports its arguments.
  Future<String?> _confirmedExecutable() async {
    if (!await _hasSdk()) {
      return null;
    }

    final executable = await sdkService.executable();
    if (path.isAbsolute(executable) && _fileExists(executable)) {
      return executable;
    }

    await _error('Set "$confSdkPath" to your DartNative SDK to store a '
        'license key.');
    return null;
  }

  Future<bool> _hasSdk() async {
    if (await sdkService.version() != null) {
      return true;
    }

    await _error(SdkService.missingMessage);
    return false;
  }

  Future<void> _afterReleaseChange(bool changed) async {
    if (!changed) {
      return;
    }

    await sdkService.version(refresh: true);
  }

  Future<void> _error(String message) => context.window.showMessage(
        message,
        type: MessageType.error,
        title: pluginName,
      );

  static String _describe(DnRelease release) => [
        if (release.date case final date?) date,
        if (release.inUse) 'in use',
        if (release.isDowngradeTarget) 'downgrade returns here',
        if (release.availability == DnReleaseAvailability.notRecommended)
          'not recommended',
      ].join(' • ');

  static String _reasonSuffix(DnRelease release) => switch (release.reason) {
        final reason? when reason.isNotEmpty => ': $reason',
        _ => '',
      };
}

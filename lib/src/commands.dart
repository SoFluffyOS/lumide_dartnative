import 'package:lumide_dartnative/src/constants.dart';

/// Titles for every command the plugin registers, keyed by command id.
///
/// `plugin.yaml` must list the same commands with the same titles;
/// `test/commands_manifest_test.dart` enforces it.
const Map<String, String> dartNativeCommandTitles = {
  cmdRun: 'DartNative: Run',
  cmdDebug: 'DartNative: Debug',
  cmdStop: 'DartNative: Stop App',
  cmdHotReload: 'DartNative: Hot Reload',
  cmdHotRestart: 'DartNative: Hot Restart',
  cmdSelectDevice: 'DartNative: Select Device',
  cmdOpenDevTools: 'DartNative: Open DevTools',
  cmdTest: 'DartNative: Run Tests',
  cmdTestFile: 'DartNative: Run Tests in File',
  cmdRerunTests: 'DartNative: Rerun Tests',
  cmdStopTests: 'DartNative: Stop Tests',
  cmdPubGet: 'DartNative: Pub Get',
  cmdPubUpgrade: 'DartNative: Pub Upgrade',
  cmdPubOutdated: 'DartNative: Pub Outdated',
  cmdClean: 'DartNative: Clean',
  cmdDoctor: 'DartNative: Doctor',
  cmdUpgrade: 'DartNative: Upgrade SDK',
  cmdDowngrade: 'DartNative: Downgrade SDK',
  cmdSwitchRelease: 'DartNative: Switch Release',
  cmdSetLicenseKey: 'DartNative: Set License Key',
  cmdClearLicenseKey: 'DartNative: Clear License Key',
  cmdTrial: 'DartNative: Trial Status',
  cmdTools: 'DartNative: Tools Menu',
};

/// Title of a registered command, falling back to its id.
String dartNativeCommandTitle(String id) => dartNativeCommandTitles[id] ?? id;

/// The title of [id] without the `DartNative:` prefix, for menus.
String shortCommandTitle(String id) {
  final title = dartNativeCommandTitle(id);
  return title.substring(title.indexOf(':') + 1).trim();
}

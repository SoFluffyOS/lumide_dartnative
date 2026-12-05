import 'package:lumide_api/lumide_api.dart';
import 'package:lumide_dartnative/src/constants.dart';
import 'package:lumide_dartnative/src/models/models.dart';
import 'package:lumide_dartnative/src/services/device_service.dart';
import 'package:path/path.dart' as path;

/// The launch kinds DartNative apps have.
const runKinds = [LumideLaunchKind.run, LumideLaunchKind.debug];

/// The id of the build mode option of a run configuration.
const optionBuildMode = 'buildMode';

/// The launch configuration that runs [app] on the device picked in
/// [devices], in [mode].
LumideLaunchConfiguration appConfiguration(
  DartNativePackage app, {
  required DeviceService devices,
  required BuildMode mode,
  required bool isDebugging,
  String? workspaceFolder,
}) {
  final device = devices.selected;
  return LumideLaunchConfiguration(
    id: appConfigurationId(app.root),
    label: app.name,
    description: device?.name ?? 'No device selected',
    detail: mode.label,
    kinds: runKinds,
    iconPath: assetIconDartNative,
    noTint: true,
    deduplicationKey: path.normalize(app.root),
    workspaceFolder: workspaceFolder,
    options: [
      LumideLaunchOption(
        id: optionBuildMode,
        label: 'Build Mode',
        value: StringLaunchValue(mode.name),
        icon: iconLayers,
        enabled: !isDebugging,
        description: switch (isDebugging) {
          true => 'Locked while debugging',
          false => null,
        },
        choices: [
          for (final choice in BuildMode.values)
            LumideLaunchOptionChoice(value: choice.name, label: choice.label),
        ],
      ),
    ],
    arguments: {
      'app': app.root,
      'canLaunch': device != null,
      'targetLabel': app.name,
      'targetTooltip': app.root,
      'deviceLabel': devices.label,
      'deviceTooltip': devices.tooltip,
      'deviceIcon': devices.icon,
    },
  );
}

String appConfigurationId(String appRoot) => 'app:${path.normalize(appRoot)}';

/// The app folder a configuration names: `app` (or `cwd`, as `launch.json`
/// entries write it), absolute or relative to [workspaceFolder], with
/// `${workspaceFolder}` expanded. Null when it names none.
String? appRootOf(
  Map<String, Object?> arguments, {
  required String? workspaceFolder,
}) {
  final value = switch ((arguments['app'], arguments['cwd'])) {
    (final String app, _) when app.trim().isNotEmpty => app.trim(),
    (_, final String cwd) when cwd.trim().isNotEmpty => cwd.trim(),
    _ => null,
  };
  if (value == null) {
    return null;
  }

  final expanded = switch (workspaceFolder) {
    final folder? => value.replaceAll(r'${workspaceFolder}', folder),
    null => value,
  };
  if (path.isAbsolute(expanded) || workspaceFolder == null) {
    return path.normalize(expanded);
  }

  return path.normalize(path.join(workspaceFolder, expanded));
}

/// [devToolsUri] opened on the app at [vmServiceUri].
String devToolsUrl(String devToolsUri, String vmServiceUri) {
  final base = Uri.parse(devToolsUri);
  return base.replace(
    queryParameters: {...base.queryParameters, 'uri': vmServiceUri},
  ).toString();
}

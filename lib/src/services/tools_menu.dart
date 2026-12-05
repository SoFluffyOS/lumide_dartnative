import 'package:lumide_api/lumide_api.dart';
import 'package:lumide_dartnative/src/commands.dart';
import 'package:lumide_dartnative/src/constants.dart';
import 'package:lumide_dartnative/src/models/models.dart';

/// The DartNative tools as one quick pick, opened from the status bar.
class ToolsMenu {
  ToolsMenu(
    this.context, {
    required this.isRunning,
    this.selectedDeviceName = _unknown,
    this.sdkVersion = _unknown,
  });

  final LumideContext context;
  final bool Function() isRunning;
  final String? Function() selectedDeviceName;
  final String? Function() sdkVersion;

  static String? _unknown() => null;

  static const _divider = QuickPickItem(label: '', isSeparator: true);

  Future<void> show([Map<String, dynamic>? args]) async {
    final position = positionOf(args);
    final selected = await context.window.showQuickPick(
      _items(),
      placeholder: pluginName,
      position: position,
    );
    final command = selected?.payload;
    if (command is! String) {
      return;
    }

    await context.commands.executeCommand(
      command,
      switch (position) {
        final position? => {'position': position},
        null => null,
      },
    );
  }

  List<QuickPickItem> _items() {
    final groups = [
      [
        _item(cmdRun, iconPlay),
        _item(cmdDebug, iconBug),
        _item(cmdSelectDevice, iconSmartphone, detail: selectedDeviceName()),
      ],
      if (isRunning())
        [
          _item(cmdHotReload, iconZap),
          _item(cmdHotRestart, iconRefreshCw),
          _item(cmdOpenDevTools, iconGauge),
          _item(cmdStop, iconStop),
        ],
      [
        _item(cmdTest, iconFlask),
        _item(cmdPubGet, iconPackage),
        _item(cmdPubUpgrade, iconPackage),
        _item(cmdPubOutdated, iconPackage),
        _item(cmdClean, iconTrash),
      ],
      [
        _item(cmdDoctor, iconStethoscope),
        _item(cmdSwitchRelease, iconHistory, detail: sdkVersion()),
        _item(cmdUpgrade, iconUpgrade),
        _item(cmdDowngrade, iconDowngrade),
      ],
      [
        _item(cmdSetLicenseKey, iconKey),
        _item(cmdTrial, iconClock),
      ],
    ];

    return [
      for (final (index, group) in groups.indexed) ...[
        if (index > 0) _divider,
        ...group,
      ],
    ];
  }

  static QuickPickItem _item(String command, String icon, {String? detail}) =>
      QuickPickItem(
        label: shortCommandTitle(command),
        payload: command,
        icon: icon,
        detail: detail,
      );
}

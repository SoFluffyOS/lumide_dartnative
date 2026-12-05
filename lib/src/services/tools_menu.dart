import 'package:lumide_api/lumide_api.dart';
import 'package:lumide_dartnative/src/commands.dart';
import 'package:lumide_dartnative/src/constants.dart';

/// The DartNative tools as one quick pick, opened from the status bar.
class ToolsMenu {
  ToolsMenu(this.context, {required this.isRunning});

  final LumideContext context;
  final bool Function() isRunning;

  Future<void> show([Map<String, dynamic>? args]) async {
    final running = isRunning();
    final selected = await context.window.showQuickPick(
      [
        _item(cmdRun, iconPlay),
        _item(cmdDebug, iconBug),
        if (running) ...[
          _item(cmdHotReload, iconZap),
          _item(cmdHotRestart, iconRefreshCw),
          _item(cmdOpenDevTools, iconGauge),
          _item(cmdStop, iconStop),
        ],
        _item(cmdSelectDevice, iconSmartphone),
        _item(cmdTest, iconFlask),
        _item(cmdPubGet, iconPackage),
        _item(cmdPubUpgrade, iconPackage),
        _item(cmdClean, iconTrash),
        _item(cmdDoctor, iconStethoscope),
        _item(cmdSwitchRelease, iconHistory),
        _item(cmdUpgrade, iconUpgrade),
        _item(cmdDowngrade, iconDowngrade),
        _item(cmdSetLicenseKey, iconKey),
        _item(cmdTrial, iconClock),
      ],
      placeholder: pluginName,
      position: switch (args?['position']) {
        final Map position => position.cast<String, int>(),
        _ => null,
      },
    );
    final command = selected?.payload;
    if (command is! String) {
      return;
    }

    await context.commands.executeCommand(command);
  }

  static QuickPickItem _item(String command, String icon) => QuickPickItem(
        label: shortCommandTitle(command),
        payload: command,
        icon: icon,
      );
}

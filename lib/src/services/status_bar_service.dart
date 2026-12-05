import 'package:lumide_api/lumide_api.dart';
import 'package:lumide_dartnative/src/constants.dart';
import 'package:lumide_dartnative/src/models/models.dart';
import 'package:lumide_dartnative/src/services/plugin_files.dart';

/// The DartNative item in the status bar: the SDK version in its tooltip,
/// and the tools menu on click.
class StatusBarService {
  StatusBarService(this.context);

  final LumideContext context;

  static const String _itemId = 'dartnative.status';

  bool _created = false;
  bool _disposed = false;

  Future<void> update(DnVersion? version) async {
    if (_disposed) {
      return;
    }

    final tooltip = switch (version) {
      null => 'DartNative SDK not found',
      final installed => installed.label,
    };
    if (_created) {
      await context.statusBar.updateItem(
        _itemId,
        tooltip: tooltip,
        command: cmdTools,
      );
      return;
    }

    _created = true;
    await context.statusBar.createItem(
      id: _itemId,
      text: '',
      tooltip: tooltip,
      command: cmdTools,
      iconName: iconSmartphone,
      iconPath: await pluginFile(assetIconDartNativeSolid),
      alignment: 'right',
      priority: 96,
    );
  }

  Future<void> dispose() async {
    _disposed = true;
    if (!_created) {
      return;
    }

    _created = false;
    await context.statusBar.disposeItem(_itemId);
  }
}

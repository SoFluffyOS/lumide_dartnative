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
  Future<void> _updates = Future.value();

  /// Shows [version] in the item's tooltip, after the updates before it.
  /// When creating the item fails, the next update tries again.
  Future<void> update(DnVersion? version) {
    final next = _updates.then((_) => _update(version));
    _updates = next.catchError((Object _) {});
    return next;
  }

  Future<void> _update(DnVersion? version) async {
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
    _created = true;
  }

  Future<void> dispose() async {
    _disposed = true;
    await _updates;
    if (!_created) {
      return;
    }

    _created = false;
    await context.statusBar.disposeItem(_itemId);
  }
}

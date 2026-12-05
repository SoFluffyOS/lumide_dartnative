import 'dart:async';

import 'package:lumide_api/lumide_api.dart';
import 'package:lumide_dartnative/src/constants.dart';
import 'package:lumide_dartnative/src/models/models.dart';
import 'package:lumide_dartnative/src/services/log_service.dart';
import 'package:lumide_dartnative/src/services/sdk_service.dart';

/// The devices and simulators apps can run on, and the one picked.
class DeviceService {
  DeviceService(this.context, this.sdkService, this.logService);

  final LumideContext context;
  final SdkService sdkService;
  final LogService logService;

  /// Called when the list, the selection, or the scanning state changes.
  void Function()? onDidChange;

  List<DnDevice> _devices = const [];
  String? _selectedId;
  bool _scanning = false;
  bool _scanned = false;
  bool _disposed = false;
  Future<void>? _refreshing;
  Future<void>? _picking;

  static const _refreshPayload = '#refresh';

  List<DnDevice> get devices => _devices;

  DnDevice? get selected => byId(_selectedId);

  bool get hasScanned => _scanned;

  DnDevice? byId(String? id) {
    for (final device in _devices) {
      if (device.id == id) {
        return device;
      }
    }

    return null;
  }

  /// What the Run controls show for the device.
  String get label => switch ((_scanning, _scanned, selected)) {
        (true, _, _) => 'Scanning…',
        (_, _, final device?) => device.name,
        (_, true, null) => 'No Devices',
        _ => 'Select Device',
      };

  String get tooltip => switch ((_scanning, selected)) {
        (true, _) => 'Scanning for devices',
        (_, final device?) => '${device.name} • ${device.platformLabel}',
        _ => 'Select Device',
      };

  String get icon => iconSmartphone;

  /// Lists the devices again. Calls made while a scan runs share it.
  Future<void> refresh() {
    if (_disposed) {
      return Future.value();
    }

    return _refreshing ??= _refresh().whenComplete(() => _refreshing = null);
  }

  /// Lets the user pick a device from a quick pick at [position].
  Future<void> pick({Map<String, int>? position}) {
    if (_disposed) {
      return Future.value();
    }

    return _picking ??= _pick(position).whenComplete(() => _picking = null);
  }

  void dispose() {
    _disposed = true;
    onDidChange = null;
  }

  Future<void> _refresh() async {
    _scanning = true;
    _notify();
    try {
      final result = await sdkService.run(const ['devices', '--machine']);
      if (result.exitCode != 0) {
        logService.warn('dn devices failed: ${result.stderr.trim()}');
      }
      _devices = DnDevice.parseList(result.stdout)..sort(DnDevice.compare);
      final keepsSelection = byId(_selectedId) != null;
      if (!keepsSelection) {
        _selectedId = _devices.firstOrNull?.id;
      }
    } catch (error) {
      logService.warn('Could not list devices: $error');
    } finally {
      _scanning = false;
      _scanned = true;
      _notify();
    }
  }

  Future<void> _pick(Map<String, int>? position) async {
    if (!_scanned) {
      await refresh();
    }
    if (_disposed) {
      return;
    }

    final selected = await context.window.showQuickPick(
      [
        for (final device in _devices)
          QuickPickItem(
            label: device.name,
            description: device.platformLabel,
            detail: device.sdk,
            payload: device.id,
            icon: iconSmartphone,
          ),
        if (_devices.isNotEmpty)
          const QuickPickItem(label: '', isSeparator: true),
        const QuickPickItem(
          label: 'Refresh Devices',
          detail: 'Look for connected devices and running simulators',
          payload: _refreshPayload,
          icon: iconRefresh,
        ),
      ],
      placeholder: switch (_devices.isEmpty) {
        true => 'No devices found. Connect one or start a simulator.',
        false => 'Select a device',
      },
      position: position,
    );
    if (_disposed) {
      return;
    }

    switch (selected?.payload) {
      case _refreshPayload:
        await refresh();
        await _pick(position);
      case final String id when byId(id) != null:
        _selectedId = id;
        _notify();
    }
  }

  void _notify() {
    if (_disposed) {
      return;
    }

    onDidChange?.call();
  }
}

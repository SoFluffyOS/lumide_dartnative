import 'dart:async';

import 'package:lumide_api/lumide_api.dart';
import 'package:lumide_dartnative/src/commands.dart';
import 'package:lumide_dartnative/src/constants.dart';
import 'package:lumide_dartnative/src/models/models.dart';
import 'package:lumide_dartnative/src/services/services.dart';

/// The DartNative plugin: wires the services to Lumide when it activates.
class DartNativePlugin extends LumidePlugin {
  late LumideContext _context;
  late LogService logService;
  late ProcessHub processHub;
  late SdkService sdkService;
  late DnRunner runner;
  late ProjectService projectService;
  late DeviceService deviceService;
  late RunService runService;
  late TestRunService testRunService;
  late SdkCommands sdkCommands;
  late StatusBarService statusBarService;
  late ToolsMenu toolsMenu;
  late PubGetOnSave pubGetOnSave;
  final List<LumideDisposable> _listeners = [];
  bool _initialized = false;
  bool _deactivated = false;
  Future<void>? _refreshing;
  bool _refreshAgain = false;
  String? _sdkPathSetting;
  bool _sdkMissing = false;

  @override
  Future<void> onActivate(LumideContext context) async {
    _context = context;
    logService = LogService(log);
    processHub = ProcessHub(context.shell);
    sdkService = SdkService(context, logService);
    runner = DnRunner(context, sdkService, processHub, logService);
    projectService = ProjectService(context);
    deviceService = DeviceService(context, sdkService, logService);
    runService = RunService(
      context,
      projectService,
      sdkService,
      deviceService,
      processHub,
      logService,
    );
    testRunService = TestRunService(
      context,
      projectService,
      sdkService,
      processHub,
      logService,
    );
    sdkCommands = SdkCommands(
      context,
      sdkService,
      runner,
      projectService,
      logService,
    );
    statusBarService = StatusBarService(context);
    toolsMenu = ToolsMenu(
      context,
      isRunning: () => runService.runs.isNotEmpty,
      selectedDeviceName: () => deviceService.selected?.name,
      sdkVersion: () => sdkService.lastVersion?.release,
    );
    pubGetOnSave = PubGetOnSave(
      shouldRun: _shouldPubGetOnSave,
      pubGet: sdkCommands.pubGetQuietly,
    );
    _initialized = true;

    ProjectCreator(
      (arguments, {workingDirectory}) =>
          sdkService.run(arguments, workingDirectory: workingDirectory),
      sdkVersion: sdkService.version,
    ).register(context.projects);
    await _registerCommands(context);
    context.toolbar.onTap(_onToolbarTap);

    sdkService.onDidChangeVersion = _handleVersionChange;
    deviceService.onDidChange = () => unawaited(_refreshConfigurations());
    runService.onDidChange = () => unawaited(_refreshConfigurations());

    await projectService.refresh();
    await _setUpSafely('run controls', runService.init);
    _listeners.addAll([
      context.workspace.onDidSaveTextDocument(_handleSave),
      context.workspace.onDidChangeWorkspaceFolders((_) => _scheduleRefresh()),
      context.workspace.onDidChangeFiles(_handleFileChanges),
      context.workspace.onDidChangeConfiguration(_handleConfiguration),
    ]);

    if (projectService.packages.isEmpty) {
      logService.info('No DartNative project in this workspace.');
      return;
    }

    await _activateProjectFeatures();
    logService.info('DartNative plugin ready.');
  }

  /// The status bar item and the first device scan, once the workspace has
  /// a DartNative project.
  ///
  /// The SDK lookup is not awaited: the first `dn` run after an install or
  /// an upgrade downloads the SDK, which can outlast Lumide's wait for the
  /// plugin to start.
  Future<void> _activateProjectFeatures() async {
    if (_deactivated) {
      return;
    }

    unawaited(_updateStatusBar());
    if (await _scansDevicesOnStartup()) {
      unawaited(deviceService.refresh());
    }
  }

  Future<void> _registerCommands(LumideContext context) async {
    final callbacks = <String, Future<void> Function(Map<String, dynamic>?)>{
      cmdRun: runService.run,
      cmdDebug: runService.debug,
      cmdStop: runService.stop,
      cmdHotReload: runService.hotReload,
      cmdHotRestart: runService.hotRestart,
      cmdSelectDevice: (args) => deviceService.pick(position: positionOf(args)),
      cmdOpenDevTools: runService.openDevTools,
      cmdTest: testRunService.runAll,
      cmdTestFile: testRunService.runFile,
      cmdRerunTests: testRunService.rerun,
      cmdStopTests: testRunService.stop,
      cmdPubGet: sdkCommands.pubGet,
      cmdPubUpgrade: sdkCommands.pubUpgrade,
      cmdPubOutdated: sdkCommands.pubOutdated,
      cmdClean: sdkCommands.clean,
      cmdDoctor: sdkCommands.doctor,
      cmdUpgrade: sdkCommands.upgrade,
      cmdDowngrade: sdkCommands.downgrade,
      cmdSwitchRelease: sdkCommands.switchRelease,
      cmdSetLicenseKey: sdkCommands.setLicenseKey,
      cmdClearLicenseKey: sdkCommands.clearLicenseKey,
      cmdTrial: sdkCommands.trial,
      cmdTools: toolsMenu.show,
    };
    await Future.wait([
      for (final MapEntry(key: id, value: callback) in callbacks.entries)
        context.commands.registerCommand(
          id: id,
          title: dartNativeCommandTitle(id),
          category: pluginName,
          callback: ([args]) => _guard(id, () => callback(args)),
        ),
    ]);
  }

  void _onToolbarTap(String id, Map<String, int>? position) {
    unawaited(_guard(id, () => runService.handleToolbarTap(id, position)));
  }

  void _handleSave(String uri) {
    pubGetOnSave.handleSave(uri);
    unawaited(_guard(cmdHotReload, () => runService.handleSave(uri)));
  }

  Future<bool> _shouldPubGetOnSave(String packageRoot) async {
    if (projectService.packageAt(packageRoot) == null) {
      await projectService.refresh();
    }
    if (projectService.packageAt(packageRoot) == null) {
      return false;
    }

    try {
      final enabled = await _context.workspace.getConfiguration(
        confPubGetOnPubspecSave,
        scope: Uri.file(packageRoot).toString(),
      );
      return enabled as bool? ?? defaultPubGetOnPubspecSave;
    } catch (_) {
      return defaultPubGetOnPubspecSave;
    }
  }

  Future<bool> _scansDevicesOnStartup() async {
    try {
      final enabled =
          await _context.workspace.getConfiguration(confScanDevicesOnStartup);
      return enabled as bool? ?? defaultScanDevicesOnStartup;
    } catch (_) {
      return defaultScanDevicesOnStartup;
    }
  }

  /// Looks for the SDK again when its path setting changes.
  void _handleConfiguration(Map<String, Object?> settings) {
    if (!settings.containsKey(confSdkPath)) {
      return;
    }

    final value = '${settings[confSdkPath] ?? ''}';
    if (value == _sdkPathSetting) {
      return;
    }

    _sdkPathSetting = value;
    unawaited(sdkService.version(refresh: true));
  }

  /// Updates the status bar, and lists the devices again once a missing SDK
  /// is found, since the scan without it found none.
  void _handleVersionChange(DnVersion? version) {
    final sdkFound = _sdkMissing && version != null;
    _sdkMissing = version == null;
    unawaited(_updateStatusBar());
    if (sdkFound && deviceService.hasScanned) {
      unawaited(deviceService.refresh());
    }
  }

  Future<void> _updateStatusBar() async {
    if (_deactivated || projectService.packages.isEmpty) {
      return;
    }

    try {
      await statusBarService.update(await sdkService.version());
    } catch (error) {
      logService.warn('Could not update the status bar: $error');
    }
  }

  Future<void> _refreshConfigurations() async {
    if (_deactivated) {
      return;
    }

    try {
      await runService.refreshConfigurations();
    } catch (error) {
      logService.warn('Could not update the run configurations: $error');
    }
  }

  void _handleFileChanges(LumideFileChangeEvent event) {
    final projectFilesChanged = event.changes.any(
      (change) =>
          change.uri.endsWith(filePubspec) ||
          change.uri.endsWith(filePluginsLock),
    );
    if (event.isOverflow || projectFilesChanged) {
      _scheduleRefresh();
    }
  }

  /// Scans for projects again, at most once at a time.
  void _scheduleRefresh() {
    if (_deactivated) {
      return;
    }
    if (_refreshing != null) {
      _refreshAgain = true;
      return;
    }

    _refreshing = _refreshProjects().whenComplete(() {
      _refreshing = null;
      if (!_refreshAgain) {
        return;
      }

      _refreshAgain = false;
      _scheduleRefresh();
    });
  }

  Future<void> _refreshProjects() async {
    try {
      final hadProjects = projectService.packages.isNotEmpty;
      final packages = await projectService.refresh();
      await runService.refreshConfigurations();
      if (!hadProjects && packages.isNotEmpty) {
        await _activateProjectFeatures();
      }
    } catch (error, stackTrace) {
      logService.error(
        'Could not look for DartNative projects',
        error,
        stackTrace,
      );
    }
  }

  Future<void> _setUpSafely(String name, Future<void> Function() setUp) async {
    try {
      await setUp();
    } catch (error, stackTrace) {
      logService.error('Could not set up the $name', error, stackTrace);
    }
  }

  Future<void> _guard(String command, Future<void> Function() action) async {
    try {
      await action();
    } catch (error, stackTrace) {
      logService.error('$command failed', error, stackTrace);
      await _context.window.showMessage(
        '${dartNativeCommandTitle(command)} failed: $error',
        type: MessageType.error,
        title: pluginName,
      );
    }
  }

  @override
  Future<void> onDeactivate() async {
    if (!_initialized) {
      return;
    }

    _deactivated = true;
    runService.onDidChange = null;
    deviceService.onDidChange = null;
    sdkService.onDidChangeVersion = null;
    for (final listener in _listeners) {
      listener.dispose();
    }
    _listeners.clear();
    pubGetOnSave.dispose();
    await _refreshing;
    await Future.wait([
      _disposeSafely('run service', runService.dispose),
      _disposeSafely('test runs', testRunService.dispose),
      _disposeSafely('status bar', statusBarService.dispose),
    ]);
    deviceService.dispose();
    processHub.dispose();
  }

  Future<void> _disposeSafely(
    String name,
    Future<void> Function() dispose,
  ) async {
    try {
      await dispose();
    } catch (error, stackTrace) {
      logService.error('Failed to dispose $name', error, stackTrace);
    }
  }
}

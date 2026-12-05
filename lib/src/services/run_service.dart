import 'dart:async';

import 'package:lumide_api/lumide_api.dart';
import 'package:lumide_dartnative/src/constants.dart';
import 'package:lumide_dartnative/src/models/models.dart';
import 'package:lumide_dartnative/src/services/app_run.dart';
import 'package:lumide_dartnative/src/services/debug/debug.dart';
import 'package:lumide_dartnative/src/services/device_service.dart';
import 'package:lumide_dartnative/src/services/hot_reload_controller.dart';
import 'package:lumide_dartnative/src/services/log_service.dart';
import 'package:lumide_dartnative/src/services/output_writer.dart';
import 'package:lumide_dartnative/src/services/process_hub.dart';
import 'package:lumide_dartnative/src/services/project_service.dart';
import 'package:lumide_dartnative/src/services/run_configurations.dart';
import 'package:lumide_dartnative/src/services/sdk_service.dart';
import 'package:path/path.dart' as path;

/// Runs apps with `dn run` from Lumide's Run controls, the Command Palette
/// and `launch.json` entries of the `dartnative` provider, and hot reloads
/// them.
class RunService {
  RunService(
    this.context,
    this.projectService,
    this.sdkService,
    this.deviceService,
    this.processHub,
    this.logService,
  );

  final LumideContext context;
  final ProjectService projectService;
  final SdkService sdkService;
  final DeviceService deviceService;
  final ProcessHub processHub;
  final LogService logService;

  /// How long a running app has to stop on shutdown before its child
  /// processes are interrupted, and before everything is killed.
  static const shutdownEscalateAfter = Duration(milliseconds: 500);
  static const shutdownTimeout = Duration(milliseconds: 1500);

  /// Called when an app starts or stops.
  void Function()? onDidChange;

  final Map<String, _Run> _runs = {};

  /// Apps between the launch request and their process starting, with the
  /// launch that starts them.
  final Map<String, LumideLaunchEvent> _launching = {};

  /// Apps asked to stop while they were still starting.
  final Set<String> _stopRequested = {};
  final Map<String, Future<LumideOutputChannel>> _channels = {};
  BuildMode _mode = BuildMode.debug;
  bool _disposed = false;
  bool _showsReloadControls = false;

  late final DebugSessions _debugSessions = DebugSessions(
    context,
    onLaunch: debug,
    onStop: (debugger) async {
      if (_runs[debugger.appRoot] case final run?) {
        await _stop(run);
      }
    },
  );

  /// The apps running now.
  List<AppRun> get runs => [for (final run in _runs.values) run.app];

  bool get hasReloadableRun => _runs.values.any((run) => run.canReload);

  Future<void> init() async {
    _debugSessions.init();
    context.launch.onResolveConfigurations(_resolveConfigurations);
    context.launch.onConfigure(_configure);
    context.launch.onLaunch(_launch);
    context.launch.onReload(_reload);
    await context.launch.registerProvider(
      id: launchProviderDartNative,
      title: pluginName,
      workspacePatterns: const [filePubspec],
      kinds: runKinds,
      defaultKinds: runKinds,
      icon: iconSmartphone,
      iconPath: assetIconDartNativeSolid,
      configurationSchema: 'schemas/launch.schema.json',
      configurationSnippets: const [
        {
          'name': 'DartNative App',
          'kinds': ['run', 'debug'],
          'config': {'target': RunOptions.defaultTarget, 'mode': 'debug'},
        },
      ],
      priority: 60,
    );
    await refreshConfigurations();
  }

  /// Publishes a run configuration for every app.
  Future<void> refreshConfigurations() async {
    if (_disposed) {
      return;
    }

    final configurations = [
      for (final app in projectService.apps) await _configurationFor(app),
    ];
    await context.launch.updateConfigurations(
      launchProviderDartNative,
      configurations,
    );
  }

  Future<void> run([Map<String, dynamic>? args]) =>
      _start(LumideLaunchKind.run, args);

  Future<void> debug([Map<String, dynamic>? args]) =>
      _start(LumideLaunchKind.debug, args);

  Future<void> stop([Map<String, dynamic>? args]) async {
    _stopRequested.addAll(_launching.keys);
    if (_runs.isEmpty) {
      if (_launching.isEmpty) {
        await _say('No DartNative app is running.');
      }
      return;
    }

    if (await _pickRun('Stop which app?', position: positionOf(args))
        case final run?) {
      await _stop(run);
    }
  }

  Future<void> hotReload([Map<String, dynamic>? args]) =>
      _restartPicked(fullRestart: false, position: positionOf(args));

  Future<void> hotRestart([Map<String, dynamic>? args]) =>
      _restartPicked(fullRestart: true, position: positionOf(args));

  /// Runs the toolbar item [id] tapped at [position], so a picker it needs
  /// opens there. Items this service did not register are ignored.
  Future<void> handleToolbarTap(String id, Map<String, int>? position) {
    final args = {'position': position};
    return switch (id) {
      cmdHotReload => hotReload(args),
      cmdHotRestart => hotRestart(args),
      _ => Future<void>.value(),
    };
  }

  /// Opens DevTools in the browser, on a running app.
  Future<void> openDevTools([Map<String, dynamic>? args]) async {
    final run = await _pickRun(
      'Open DevTools on which app?',
      position: positionOf(args),
    );
    if (run == null) {
      await _sayIfNothingRuns();
      return;
    }

    final (devTools, vmService) = (run.app.devToolsUri, run.app.vmServiceUri);
    if (devTools == null || vmService == null) {
      await _say('DevTools is not available for ${run.app.label}.');
      return;
    }

    await context.window.openUrl(devToolsUrl(devTools, vmService));
  }

  /// Hot reloads the apps of the package holding the saved file, when
  /// `dartnative.hotReloadOnSave` is on.
  Future<void> handleSave(String uri) async {
    final filePath = filePathOf(uri);
    if (filePath == null || path.extension(filePath) != '.dart') {
      return;
    }

    for (final run in _runs.values.toList()) {
      final belongs = run.app.package.contains(filePath);
      if (!belongs || !run.canReload || !run.app.isStarted) {
        continue;
      }
      if (await _reloadsOnSave(run.app.package.root)) {
        run.reloads.scheduleReload();
      }
    }
  }

  /// Ends the running apps quickly, since Lumide gives a plugin only a few
  /// seconds to shut down.
  Future<void> dispose() async {
    _disposed = true;
    _stopRequested.addAll(_launching.keys);
    await Future.wait([
      for (final run in _runs.values.toList()) _shutDown(run),
    ]);
    await _syncReloadControls();
    try {
      await context.launch.unregisterProvider(launchProviderDartNative);
    } catch (_) {
      // Lumide already dropped the provider with the plugin.
    }
  }

  Future<void> _start(
    LumideLaunchKind kind,
    Map<String, dynamic>? args,
  ) async {
    final app = await projectService.pickPackage(args: args, appsOnly: true);
    if (app == null) {
      return;
    }

    await _launch(
      LumideLaunchRequest(
        providerId: launchProviderDartNative,
        kind: kind,
        configuration: await _configurationFor(app),
      ),
    );
  }

  Future<List<LumideLaunchConfiguration>> _resolveConfigurations(
    LumideLaunchResolveRequest request,
  ) async {
    if (projectService.packages.isEmpty) {
      await projectService.refresh();
    }

    final folder = request.workspaceFolder;
    return [
      for (final app in projectService.apps)
        if (folder == null || _belongsTo(app, folder))
          await _configurationFor(app),
    ];
  }

  Future<LumideLaunchConfiguration?> _configure(
    LumideLaunchConfigureRequest request,
  ) async {
    if (request.providerId != launchProviderDartNative) {
      return null;
    }

    final configuration = request.configuration;
    switch (request.actionId) {
      case 'device':
        await deviceService.pick(position: request.position);
      case optionBuildMode:
        _mode = BuildMode.byName(request.value) ?? _mode;
      case 'stop':
        await _stopConfiguration(configuration);
    }

    final app = switch (configuration) {
      final configuration? => projectService.packageAt(
          await _appRootFor(configuration) ?? '',
        ),
      null => null,
    };
    if (app == null) {
      return configuration;
    }

    return _configurationFor(app);
  }

  Future<void> _stopConfiguration(
    LumideLaunchConfiguration? configuration,
  ) async {
    if (configuration == null) {
      return;
    }

    // A configuration without an app is found by the launch it started.
    final key = _keyOf(await _appRootFor(configuration));
    bool startedBy(String appKey, LumideLaunchEvent event) =>
        appKey == key ||
        _isLaunchOf(
          event,
          configurationId: configuration.id,
          folder: configuration.workspaceFolder,
        );

    _stopRequested.addAll([
      for (final MapEntry(key: appKey, value: event) in _launching.entries)
        if (startedBy(appKey, event)) appKey,
    ]);
    final runs = [
      for (final MapEntry(key: appKey, value: run) in _runs.entries)
        if (startedBy(appKey, run.app.event)) run,
    ];
    await Future.wait(runs.map(_stop));
  }

  Future<void> _launch(LumideLaunchRequest request) async {
    if (request.providerId != launchProviderDartNative || _disposed) {
      return;
    }

    final configuration = request.configuration;
    final event = LumideLaunchEvent(
      providerId: launchProviderDartNative,
      kind: request.kind,
      configurationId: configuration.id,
      workspaceFolder: configuration.workspaceFolder,
    );

    final app = await _appFor(configuration);
    if (app == null) {
      await _endLaunch(event, message: 'No DartNative app to run.');
      return;
    }

    final options = RunOptions.fromConfig(
      configuration.arguments,
      defaultMode: _mode,
    );
    final device = await _deviceFor(options);
    if (device == null) {
      const message = 'No device to run on. Connect a device or start a '
          'simulator, then pick it in the Run controls.';
      await _say(message);
      await _endLaunch(event, message: message);
      return;
    }

    final key = path.normalize(app.root);
    if (_runs.containsKey(key) || _launching.containsKey(key)) {
      final message = '${app.name} is already running.';
      await _say(message);
      await _endLaunch(event, message: message);
      return;
    }

    final debug = request.kind == LumideLaunchKind.debug;
    if (debug && !_debugSessions.reserve()) {
      final debugged = _debugSessions.active?.name ?? 'the other app';
      final message = 'Stop debugging $debugged before debugging ${app.name}.';
      await _say(message);
      await _endLaunch(event, message: message);
      return;
    }

    // Held from here, before any await, so a second launch of the same app
    // is turned away instead of starting another process.
    _launching[key] = event;
    _stopRequested.remove(key);
    try {
      await _startApp(
        app,
        device,
        options,
        request,
        LumideLaunchEvent(
          providerId: event.providerId,
          kind: event.kind,
          configurationId: event.configurationId,
          workspaceFolder: event.workspaceFolder,
          deviceId: device.id,
        ),
        key: key,
        debug: debug,
      );
    } finally {
      _launching.remove(key);
      _stopRequested.remove(key);
      if (debug) {
        _debugSessions.cancelReservation();
      }
    }
  }

  Future<void> _startApp(
    DartNativePackage app,
    DnDevice device,
    RunOptions options,
    LumideLaunchRequest request,
    LumideLaunchEvent event, {
    required String key,
    required bool debug,
  }) async {
    final arguments = options.arguments(deviceId: device.id, debug: debug);
    final output = await _channelFor(app);
    await output.clear();
    if (request.revealOutput) {
      await output.show(preserveFocus: true);
    }
    await output.appendLine('> ${displayCommand(executableDn, arguments)}');
    if (_stopRequested.contains(key)) {
      await _endLaunch(event, message: '${app.name} was stopped.');
      return;
    }

    final HostProcess process;
    try {
      process = await processHub.spawn(
        await sdkService.executable(),
        arguments,
        workingDirectory: app.root,
      );
    } catch (error) {
      logService.error('Could not start ${app.name}', error);
      await output.appendLine('[ERROR] Could not start dn.');
      await context.window.showMessage(
        'Could not start ${app.name}. ${SdkService.missingMessage}',
        type: MessageType.error,
        title: pluginName,
      );
      await _endLaunch(event, exitCode: -1, message: '$error');
      return;
    }

    final debugger = switch (debug) {
      true => AppDebugger(
          context: context,
          sessionId: 'dartnative.debug:$key',
          name: app.name,
          appRoot: key,
          output: output,
          logService: logService,
        ),
      false => null,
    };
    final writer = OutputWriter(output);
    late final _Run run;
    final appRun = AppRun(
      package: app,
      device: device,
      kind: request.kind,
      mode: switch (debug) {
        true => BuildMode.debug,
        false => options.mode,
      },
      event: event,
      process: process,
      write: writer.add,
      onDebugPort: (wsUri) => unawaited(_attach(run, wsUri)),
      onStarted: _changed,
    );
    run = _Run(
      app: appRun,
      writer: writer,
      debugger: debugger,
      reloads: HotReloadController(
        send: ({required fullRestart}) =>
            appRun.restart(fullRestart: fullRestart),
        onResult: (result, {required fullRestart, required quiet}) =>
            _reportRestart(run, result, fullRestart: fullRestart, quiet: quiet),
      ),
    );
    _runs[key] = run;
    if (debugger != null) {
      _debugSessions.open(debugger);
    }

    // Output is read from the start, whatever happens below, so the process
    // never buffers it unread.
    final forwarding = appRun.forwardOutput().then((_) => writer.close());
    try {
      await debugger?.start();
      await context.launch.didStart(event);
    } catch (error) {
      logService.warn('Could not report the start of ${app.name}: $error');
    }
    _changed();
    unawaited(_watchExit(key, run, forwarding));
    if (_stopRequested.contains(key)) {
      await _stop(run);
    }
  }

  /// Connects the debugger, and tells Lumide where the app's VM service is.
  Future<void> _attach(_Run run, String wsUri) async {
    try {
      await context.launch.didAttach(
        LumideLaunchEvent(
          providerId: run.app.event.providerId,
          kind: run.app.event.kind,
          configurationId: run.app.event.configurationId,
          workspaceFolder: run.app.event.workspaceFolder,
          deviceId: run.app.device.id,
          vmServiceUri: wsUri,
        ),
      );
    } catch (_) {
      // An older Lumide; nothing depends on it.
    }
    await run.debugger?.attach(wsUri);
  }

  /// Reports the end of [run] once its process exits, whatever fails on the
  /// way, so Lumide and the debugger never wait on a gone app.
  Future<void> _watchExit(String key, _Run run, Future<void> forwarding) async {
    final exitCode = await run.app.process.exitCode;
    run.reloads.cancelScheduled();
    run.app.ended();
    try {
      await forwarding;
      final output = await _channelFor(run.app.package);
      await output.appendLine(
        '${run.app.package.name} stopped (exit code $exitCode).',
      );
    } catch (error) {
      logService.warn('Could not finish the output: $error');
    } finally {
      if (identical(_runs[key], run)) {
        _runs.remove(key);
      }
      if (run.debugger case final debugger?) {
        _debugSessions.close(debugger);
        await debugger.end(message: '${run.app.package.name} stopped.');
      }
      await _endLaunch(run.app.event, exitCode: exitCode);
      _changed();
    }
  }

  /// Stops [run], first letting go of it in the debugger, so an app paused
  /// on a breakpoint can shut down.
  Future<void> _stop(_Run run) async {
    run.reloads.cancelScheduled();
    await run.debugger?.release();
    await run.app.stop();
  }

  /// Ends the `dn run` process of [run] without asking the app first: the
  /// process ending stops the app too.
  Future<void> _shutDown(_Run run) async {
    run.reloads.cancelScheduled();
    await run.app.process.stop(
      escalateAfter: shutdownEscalateAfter,
      timeout: shutdownTimeout,
    );
  }

  Future<LumideLaunchReloadResult> _reload(
    LumideLaunchReloadRequest request,
  ) async {
    final run = _runs.values
        .where(
          (run) => _isLaunchOf(
            run.app.event,
            configurationId: request.configurationId,
            folder: request.workspaceFolder,
          ),
        )
        .firstOrNull;
    if (run == null) {
      return const LumideLaunchReloadResult(
        ok: false,
        message: 'The app is not running.',
      );
    }

    final result = switch (request.fullRestart) {
      true => await run.reloads.restart(quiet: true),
      false => await run.reloads.reload(quiet: true),
    };
    return LumideLaunchReloadResult(
      ok: result.isSuccess,
      message: result.message,
      errors: result.errors,
    );
  }

  Future<void> _restartPicked({
    required bool fullRestart,
    Map<String, int>? position,
  }) async {
    final reloadable = [
      for (final run in _runs.values)
        if (run.canReload) run,
    ];
    final run = switch (reloadable) {
      [] => null,
      [final only] => only,
      _ => await _pickRun(
          switch (fullRestart) {
            true => 'Hot restart which app?',
            false => 'Hot reload which app?',
          },
          among: reloadable,
          position: position,
        ),
    };
    if (run == null) {
      if (reloadable.isEmpty) {
        await _say('No DartNative app runs in debug mode.');
      }
      return;
    }

    switch (fullRestart) {
      case true:
        await run.reloads.restart();
      case false:
        await run.reloads.reload();
    }
  }

  Future<void> _reportRestart(
    _Run run,
    MachineResult result, {
    required bool fullRestart,
    required bool quiet,
  }) async {
    if (result.cancelled) {
      return;
    }

    final action = switch (fullRestart) {
      true => 'Hot restart',
      false => 'Hot reload',
    };
    if (result.isSuccess) {
      final message = switch (result.message) {
        '' => '$action done.',
        final message => message,
      };
      run.writer.add('$message\n');
      return;
    }

    final message = switch (result.message) {
      '' => '$action failed.',
      final detail => '$action failed: $detail',
    };
    run.writer.add('$message\n');
    if (quiet) {
      return;
    }

    await context.window.showMessage(
      '$message See the run output for details.',
      type: MessageType.error,
      title: pluginName,
    );
  }

  Future<_Run?> _pickRun(
    String placeholder, {
    List<_Run>? among,
    Map<String, int>? position,
  }) async {
    final candidates = among ?? _runs.values.toList();
    if (candidates.isEmpty) {
      return null;
    }
    if (candidates case [final only]) {
      return only;
    }

    final selected = await context.window.showQuickPick(
      [
        for (final run in candidates)
          QuickPickItem(
            label: run.app.package.name,
            description: run.app.device.name,
            payload: path.normalize(run.app.package.root),
            icon: iconSmartphone,
          ),
      ],
      placeholder: placeholder,
      position: position,
    );
    return _runs[selected?.payload];
  }

  Future<DartNativePackage?> _appFor(
    LumideLaunchConfiguration configuration,
  ) async {
    if (projectService.packages.isEmpty) {
      await projectService.refresh();
    }

    final root = await _appRootFor(configuration);
    if (root != null) {
      if (projectService.packageAt(root) case final app?) {
        return app;
      }
      await projectService.refresh();
      if (projectService.packageAt(root) case final app?) {
        return app;
      }
      await _say('No DartNative app in $root.');
      return null;
    }

    final folder = configuration.workspaceFolder;
    final inFolder = [
      for (final app in projectService.apps)
        if (folder == null || _belongsTo(app, folder)) app,
    ];
    if (inFolder case [final onlyApp]) {
      return onlyApp;
    }

    return projectService.pickPackage(appsOnly: true);
  }

  Future<DnDevice?> _deviceFor(RunOptions options) async {
    if (options.deviceId case final id?) {
      return deviceService.byId(id) ?? DnDevice(id: id, name: id);
    }
    // Looks again when nothing is picked, as after a scan that found
    // nothing or failed.
    if (deviceService.selected == null) {
      await deviceService.refresh();
    }

    return deviceService.selected;
  }

  Future<String?> _appRootFor(LumideLaunchConfiguration configuration) async {
    return appRootOf(
      configuration.arguments,
      workspaceFolder: configuration.workspaceFolder ??
          filePathOf(await context.workspace.getRootUri() ?? ''),
    );
  }

  Future<LumideLaunchConfiguration> _configurationFor(
    DartNativePackage app,
  ) async {
    return appConfiguration(
      app,
      devices: deviceService,
      mode: _mode,
      isDebugging: _debugSessions.active != null,
      workspaceFolder: await _workspaceFolderOf(app),
    );
  }

  Future<String?> _workspaceFolderOf(DartNativePackage app) async {
    try {
      final folder = await context.workspace.getWorkspaceFolder(
        Uri.file(app.root).toString(),
      );
      return filePathOf(folder?.uri ?? '');
    } catch (_) {
      return null;
    }
  }

  Future<bool> _reloadsOnSave(String appRoot) async {
    try {
      final enabled = await context.workspace.getConfiguration(
        confHotReloadOnSave,
        scope: Uri.file(appRoot).toString(),
      );
      return enabled as bool? ?? defaultHotReloadOnSave;
    } catch (_) {
      return defaultHotReloadOnSave;
    }
  }

  Future<LumideOutputChannel> _channelFor(DartNativePackage app) {
    final key = path.normalize(app.root);
    return _channels[key] ??= context.window
        .createOutputChannel('$channelRun: ${app.name}')
        .catchError((Object error) {
      _channels.remove(key);
      throw error;
    });
  }

  Future<void> _endLaunch(
    LumideLaunchEvent event, {
    int? exitCode,
    String? message,
  }) async {
    try {
      await context.launch.didEnd(
        LumideLaunchEvent(
          providerId: event.providerId,
          kind: event.kind,
          configurationId: event.configurationId,
          workspaceFolder: event.workspaceFolder,
          deviceId: event.deviceId,
          exitCode: exitCode,
          message: message,
        ),
      );
    } catch (error) {
      logService.warn('Could not report the end of a launch: $error');
    }
  }

  void _changed() {
    onDidChange?.call();
    unawaited(_syncReloadControls());
  }

  /// Shows Hot Reload and Hot Restart in the toolbar while an app that can
  /// reload runs.
  Future<void> _syncReloadControls() async {
    final show = hasReloadableRun && !_disposed;
    if (show == _showsReloadControls) {
      return;
    }

    _showsReloadControls = show;
    try {
      if (!show) {
        await context.toolbar.unregisterItem(cmdHotReload);
        await context.toolbar.unregisterItem(cmdHotRestart);
        return;
      }

      await context.toolbar.registerItem(
        id: cmdHotReload,
        icon: iconZap,
        tooltip: 'Hot Reload',
        alignment: ToolbarItemAlignment.right,
        priority: 100,
      );
      await context.toolbar.registerItem(
        id: cmdHotRestart,
        icon: iconRefreshCw,
        tooltip: 'Hot Restart',
        alignment: ToolbarItemAlignment.right,
        priority: 99,
      );
    } catch (error) {
      logService.warn('Could not update the toolbar: $error');
    }
  }

  Future<void> _sayIfNothingRuns() async {
    if (_runs.isEmpty) {
      await _say('No DartNative app is running.');
    }
  }

  Future<void> _say(String message) =>
      context.window.showMessage(message, title: pluginName);

  static String? _keyOf(String? root) => switch (root) {
        final root? => path.normalize(root),
        null => null,
      };

  /// Whether [event] launched the configuration [configurationId] of
  /// [folder].
  static bool _isLaunchOf(
    LumideLaunchEvent event, {
    required String configurationId,
    required String? folder,
  }) {
    if (event.configurationId != configurationId) {
      return false;
    }

    final launchFolder = event.workspaceFolder;
    if (folder == null || launchFolder == null) {
      return true;
    }

    return path.equals(folder, launchFolder);
  }

  /// Whether [app] is in [folder], or [folder] is inside [app].
  static bool _belongsTo(DartNativePackage app, String folder) =>
      app.contains(folder) || path.isWithin(folder, app.root);
}

class _Run {
  _Run({
    required this.app,
    required this.writer,
    required this.reloads,
    this.debugger,
  });

  final AppRun app;
  final OutputWriter writer;
  final HotReloadController reloads;
  final AppDebugger? debugger;

  bool get canReload => app.supportsHotReload && !app.process.hasExited;
}

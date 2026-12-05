import 'dart:async';

import 'package:lumide_api/lumide_api.dart';

/// The pubspec of a DartNative app, as `dn create` writes it.
const appPubspec = '''
name: my_app
environment:
  sdk: ^3.12.0
dependencies:
  dartnative: any
  dartnative_ios: any
  dartnative_android: any
dartnative:
  platforms: [ios, android]
''';

/// What `dn devices --machine` prints for a simulator and a phone.
const devicesJson = '''
[
  {"name": "iPhone 17", "id": "SIM-1", "isSupported": true,
   "targetPlatform": "ios", "emulator": true, "sdk": "iOS 26.1",
   "capabilities": {"startPaused": true}},
  {"name": "Test Phone", "id": "PHONE-1", "isSupported": true,
   "targetPlatform": "ios", "emulator": false, "sdk": "iOS 26.1",
   "capabilities": {"startPaused": false}}
]
''';

/// A Lumide host with the files in [files], answering the calls the
/// plugin's services make.
class FakeHost implements LumideContext {
  FakeHost({Map<String, String>? files})
      : files = files ?? {'/work/my_app/pubspec.yaml': appPubspec};

  final Map<String, String> files;

  @override
  late final FakeShell shell = FakeShell();
  @override
  late final FakeWindow window = FakeWindow();
  @override
  late final FakeLaunch launch = FakeLaunch();
  @override
  late final FakeWorkspace workspace = FakeWorkspace(this);
  @override
  late final FakeFileSystem fs = FakeFileSystem(this);
  @override
  late final FakeDebug debug = FakeDebug();
  @override
  late final FakeEditor editor = FakeEditor();
  @override
  late final FakeStatusBar statusBar = FakeStatusBar();
  @override
  late final FakeCommands commands = FakeCommands();
  @override
  late final FakeToolbar toolbar = FakeToolbar();
  @override
  late final FakeTests tests = FakeTests();
  @override
  late final FakeProjects projects = FakeProjects();

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class FakeShell implements LumideShell {
  int _nextPid = 100;
  final spawned = <List<String>>[];
  final signals = <(int, LumideProcessSignal?)>[];
  final ran = <List<String>>[];
  final written = <(int, String)>[];

  /// When set, spawns wait for it.
  Completer<void>? spawnGate;

  /// Runs with these arguments, joined by spaces, never finish.
  final hanging = <String>{};

  /// Answers to [run] by the arguments after the executable, joined by
  /// spaces, such as `devices --machine`.
  final answers = <String, ProcessResult>{
    '--version': const ProcessResult(
      exitCode: 0,
      stdout: 'DartNative 1.10.1 • channel stable • https://dartnative.com\n'
          'Tools • Dart 3.12.2 • DevTools 2.57.0\n',
      stderr: '',
    ),
    'devices --machine': const ProcessResult(
      exitCode: 0,
      stdout: devicesJson,
      stderr: '',
    ),
  };
  final _stdout = <void Function(int, String)>[];
  final _stderr = <void Function(int, String)>[];
  final _exit = <void Function(int, int)>[];

  void emitStdout(int pid, String data) {
    for (final listener in List.of(_stdout)) {
      listener(pid, data);
    }
  }

  void emitStderr(int pid, String data) {
    for (final listener in List.of(_stderr)) {
      listener(pid, data);
    }
  }

  void emitExit(int pid, int code) {
    for (final listener in List.of(_exit)) {
      listener(pid, code);
    }
  }

  @override
  Future<ProcessResult> run(
    String command,
    List<String> arguments, {
    String? workingDirectory,
    Map<String, String>? environment,
    String? stdin,
  }) async {
    ran.add([command, ...arguments]);
    if (hanging.contains(arguments.join(' '))) {
      return Completer<ProcessResult>().future;
    }

    return answers[arguments.join(' ')] ??
        const ProcessResult(exitCode: 0, stdout: '', stderr: '');
  }

  @override
  Future<int> spawn(
    String command,
    List<String> arguments, {
    String? workingDirectory,
    Map<String, String>? environment,
  }) async {
    spawned.add([command, ...arguments]);
    await spawnGate?.future;
    return _nextPid++;
  }

  @override
  Future<bool> writeStdin(int pid, String data) async {
    written.add((pid, data));
    return true;
  }

  @override
  Future<bool> kill(int pid, {LumideProcessSignal? signal}) async {
    signals.add((pid, signal));
    return true;
  }

  @override
  LumideDisposable onStdout(void Function(int pid, String data) callback) =>
      _listen(_stdout, callback);

  @override
  LumideDisposable onStderr(void Function(int pid, String data) callback) =>
      _listen(_stderr, callback);

  @override
  LumideDisposable onExit(void Function(int pid, int exitCode) callback) =>
      _listen(_exit, callback);

  LumideDisposable _listen<T>(List<T> listeners, T callback) {
    listeners.add(callback);
    return LumideDisposable(() => listeners.remove(callback));
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class FakeWindow implements LumideWindow {
  final messages = <String>[];
  final confirmations = <String>[];
  final openedUrls = <String>[];
  final channels = <FakeOutput>[];
  bool confirm = true;

  /// How long each write to an output channel takes, as for a busy host.
  Duration appendDelay = Duration.zero;

  /// Output channels to fail to create before creating them again.
  int failChannels = 0;

  /// The answer to the next input box.
  String? input;

  /// Picks the item with this payload in the next quick picks.
  Object? pick;
  final pickedFrom = <List<QuickPickItem>>[];
  final pickedAt = <Map<String, int>?>[];

  @override
  Future<bool> showConfirmDialog(String message, {String? title}) async {
    confirmations.add(message);
    return confirm;
  }

  @override
  Future<void> showMessage(
    String message, {
    MessageType type = MessageType.info,
    String? title,
  }) async =>
      messages.add(message);

  @override
  Future<String?> showInputBox({
    String? prompt,
    String? value,
    String? placeHolder,
    bool password = false,
    String? title,
  }) async =>
      input;

  @override
  Future<T> withProgress<T>({
    required String title,
    String? message,
    bool cancellable = false,
    required Future<T> Function(LumideProgress progress) task,
  }) =>
      task(FakeProgress());

  @override
  Future<bool> openUrl(String url) async {
    openedUrls.add(url);
    return true;
  }

  @override
  Future<LumideOutputChannel> createOutputChannel(
    String name, {
    int? maxEntries,
  }) async {
    if (failChannels > 0) {
      failChannels--;
      throw StateError('No output channel');
    }

    final channel = FakeOutput(name, appendDelay: appendDelay);
    channels.add(channel);
    return channel;
  }

  @override
  Future<QuickPickItem?> showQuickPick(
    List<QuickPickItem> items, {
    String? placeholder,
    bool matchOnDescription = true,
    bool matchOnDetail = true,
    Map<String, int>? position,
  }) async {
    pickedFrom.add(items);
    pickedAt.add(position);
    return items.where((item) => item.payload == pick).firstOrNull;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class FakeProgress implements LumideProgress {
  @override
  LumideDisposable onCancel(void Function() callback) =>
      LumideDisposable(() {});

  @override
  dynamic noSuchMethod(Invocation invocation) => Future<void>.value();
}

class FakeOutput implements LumideOutputChannel {
  FakeOutput(this.name, {this.appendDelay = Duration.zero});

  final String name;
  final Duration appendDelay;
  final text = StringBuffer();

  /// Writes that started and have not finished yet.
  int writing = 0;
  int mostWritingAtOnce = 0;

  @override
  String get id => name;

  @override
  Future<void> append(String value) async {
    writing++;
    if (writing > mostWritingAtOnce) {
      mostWritingAtOnce = writing;
    }
    await Future<void>.delayed(appendDelay);
    text.write(value);
    writing--;
  }

  @override
  Future<void> appendLine(String value) => append('$value\n');

  @override
  Future<void> appendLog(LumideLogRecord record) => appendLine(record.message);

  @override
  Future<void> clear() async => text.clear();

  @override
  Future<void> show({bool preserveFocus = false}) async {}

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class FakeLaunch implements LumideLaunch {
  final started = <LumideLaunchEvent>[];
  final attached = <LumideLaunchEvent>[];
  final ended = <LumideLaunchEvent>[];
  final configurations = <List<LumideLaunchConfiguration>>[];
  Future<void> Function(LumideLaunchRequest request)? launchHandler;
  Future<LumideLaunchConfiguration?> Function(
    LumideLaunchConfigureRequest request,
  )? configureHandler;
  Future<LumideLaunchReloadResult> Function(
    LumideLaunchReloadRequest request,
  )? reloadHandler;

  @override
  void onLaunch(Future<void> Function(LumideLaunchRequest request) callback) =>
      launchHandler = callback;

  @override
  void onConfigure(
    Future<LumideLaunchConfiguration?> Function(
      LumideLaunchConfigureRequest request,
    ) callback,
  ) =>
      configureHandler = callback;

  @override
  void onReload(
    Future<LumideLaunchReloadResult> Function(
      LumideLaunchReloadRequest request,
    ) callback,
  ) =>
      reloadHandler = callback;

  @override
  Future<void> didStart(LumideLaunchEvent event) async => started.add(event);

  @override
  Future<void> didAttach(LumideLaunchEvent event) async => attached.add(event);

  @override
  Future<void> didEnd(LumideLaunchEvent event) async => ended.add(event);

  @override
  Future<void> updateConfigurations(
    String providerId,
    List<LumideLaunchConfiguration> configurations,
  ) async =>
      this.configurations.add(configurations);

  @override
  dynamic noSuchMethod(Invocation invocation) => Future<void>.value();
}

class FakeWorkspace implements LumideWorkspace {
  FakeWorkspace(this._host);

  final FakeHost _host;
  final settings = <String, Object?>{};

  @override
  Future<List<String>> findFiles(
    String glob, {
    int? maxResults,
    String? folder,
  }) async =>
      [
        for (final file in _host.files.keys)
          if (file.endsWith('/pubspec.yaml')) Uri.file(file).toString(),
      ];

  @override
  Future<List<LumideWorkspaceFolder>> getWorkspaceFolders() async => const [];

  @override
  Future<Object?> getConfiguration(String section, {String? scope}) async =>
      settings[section];

  @override
  Future<LumideWorkspaceFolder?> getWorkspaceFolder(String uri) async => null;

  @override
  Future<String?> getRootUri() async => '/work';

  @override
  LumideDisposable onDidSaveTextDocument(void Function(String uri) callback) =>
      LumideDisposable(() {});

  @override
  LumideDisposable onDidChangeConfiguration(
    void Function(Map<String, Object?> settings) callback,
  ) =>
      LumideDisposable(() {});

  @override
  LumideDisposable onDidChangeWorkspaceFolders(
    void Function(LumideWorkspaceFoldersChangeEvent event) callback,
  ) =>
      LumideDisposable(() {});

  @override
  LumideDisposable onDidChangeFiles(
    void Function(LumideFileChangeEvent event) callback,
  ) =>
      LumideDisposable(() {});

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class FakeFileSystem implements LumideFileSystem {
  FakeFileSystem(this._host);

  final FakeHost _host;

  @override
  Future<String> readString(String path) async =>
      _host.files[path] ?? (throw StateError('No file $path'));

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class FakeDebug implements LumideDebug {
  @override
  dynamic noSuchMethod(Invocation invocation) => null;
}

class FakeEditor implements LumideEditor {
  String? activeDocumentUri;

  @override
  Future<String?> getActiveDocumentUri() async => activeDocumentUri;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class FakeCommands implements LumideCommands {
  final executed = <String>[];
  final executedArgs = <Map<String, dynamic>?>[];

  @override
  Future<bool> executeCommand(String id, [Map<String, dynamic>? args]) async {
    executed.add(id);
    executedArgs.add(args);
    return true;
  }

  final registered = <String>[];

  @override
  Future<void> registerCommand({
    required String id,
    required String title,
    String? category,
    required Future<void> Function([Map<String, dynamic>? args]) callback,
  }) async =>
      registered.add(id);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class FakeStatusBar implements LumideStatusBar {
  final items = <String, String?>{};

  /// The calls made, in order, such as `create dartnative.status`.
  final calls = <String>[];

  /// Item creations to fail before creating them again.
  int failCreates = 0;

  @override
  Future<void> createItem({
    required String id,
    required String text,
    String? tooltip,
    String? command,
    String? color,
    String? iconName,
    String? iconPath,
    String alignment = 'right',
    int priority = 0,
  }) async {
    calls.add('create $id');
    if (failCreates > 0) {
      failCreates--;
      throw StateError('No status bar');
    }

    items[id] = tooltip;
  }

  @override
  Future<void> updateItem(
    String id, {
    String? text,
    String? tooltip,
    String? command,
    String? color,
    String? iconName,
    String? iconPath,
  }) async {
    calls.add('update $id');
    items[id] = tooltip;
  }

  @override
  Future<void> disposeItem(String id) async => items.remove(id);

  @override
  dynamic noSuchMethod(Invocation invocation) => null;
}

class FakeToolbar implements LumideToolbar {
  final items = <String>{};

  @override
  Future<void> registerItem({
    required String id,
    required String icon,
    String? iconPath,
    String? label,
    String? tooltip,
    ToolbarItemAlignment alignment = ToolbarItemAlignment.right,
    int priority = 0,
  }) async =>
      items.add(id);

  @override
  Future<void> unregisterItem(String id) async => items.remove(id);

  @override
  LumideDisposable onTap(
    void Function(String id, Map<String, int> position) callback,
  ) =>
      LumideDisposable(() {});

  @override
  dynamic noSuchMethod(Invocation invocation) => null;
}

class FakeTests implements LumideTests {
  final runs = <FakeTestRun>[];

  @override
  Future<LumideTestRun> createRun({
    required String title,
    LumideOutputChannel? output,
    String? runCommand,
    String? debugCommand,
    String? stopCommand,
    String? requestId,
  }) async {
    final run = FakeTestRun('run-${runs.length + 1}', title);
    runs.add(run);
    return run;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class FakeTestRun implements LumideTestRun {
  FakeTestRun(this.id, this.title);

  @override
  final String id;
  final String title;
  final results = <LumideTestResult>[];
  String? summary;
  final ended = Completer<void>();

  @override
  Future<void> update(List<LumideTestResult> results) async =>
      this.results.addAll(results);

  @override
  Future<void> end({String? summary}) async {
    this.summary = summary;
    ended.complete();
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class FakeProjects implements LumideProjects {
  @override
  dynamic noSuchMethod(Invocation invocation) => null;
}

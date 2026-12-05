import 'package:lumide_api/lumide_api.dart';
import 'package:lumide_dartnative/src/constants.dart';
import 'package:lumide_dartnative/src/models/models.dart';
import 'package:path/path.dart' as path;

/// Finds the DartNative packages of every workspace folder.
class ProjectService {
  ProjectService(this.context);

  final LumideContext context;

  List<DartNativePackage> _packages = const [];
  int _generation = 0;

  List<DartNativePackage> get packages => _packages;

  /// The packages `dn run` starts.
  List<DartNativePackage> get apps => [
        for (final package in _packages)
          if (package.isApp) package,
      ];

  /// Scans the workspace again for DartNative packages.
  Future<List<DartNativePackage>> refresh() async {
    final generation = ++_generation;
    final pubspecs = await context.workspace.findFiles('**/$filePubspec');
    final folders = await _workspaceFolderPaths();
    final pubspecPaths = [
      for (final pubspec in pubspecs)
        if (filePathOf(pubspec) case final pubspecPath?
            when !isIgnoredPubspec(pubspecPath, folders))
          pubspecPath,
    ];

    final packages = <DartNativePackage>[];
    for (var start = 0; start < pubspecPaths.length; start += _readBatch) {
      final batch = pubspecPaths.skip(start).take(_readBatch);
      packages.addAll([
        for (final package in await Future.wait(batch.map(_readPackage)))
          if (package != null) package,
      ]);
    }
    packages.sort((first, second) => first.root.compareTo(second.root));

    if (generation == _generation) {
      _packages = packages;
    }
    return _packages;
  }

  /// The package whose root is [root], however the path is spelled.
  DartNativePackage? packageAt(String root) {
    for (final package in _packages) {
      if (path.equals(package.root, root)) {
        return package;
      }
    }

    return null;
  }

  /// The innermost package holding [filePath].
  DartNativePackage? packageFor(String filePath) =>
      _innermost(_packages, filePath);

  /// The package to act on: the one holding the file a menu was opened on,
  /// the only one, the one of the active document, or the user's pick.
  Future<DartNativePackage?> pickPackage({
    Map<String, dynamic>? args,
    bool appsOnly = false,
    String placeholder = 'Select a DartNative project',
  }) async {
    if (_packages.isEmpty) {
      await refresh();
    }

    final candidates = switch (appsOnly) {
      true => apps,
      false => _packages,
    };
    if (candidates.isEmpty) {
      await context.window.showMessage(
        switch (appsOnly) {
          true => 'No DartNative app found in this workspace.',
          false => 'No DartNative project found in this workspace.',
        },
        type: MessageType.warning,
        title: pluginName,
      );
      return null;
    }

    if (pathFromMenuContext(args) case final menuPath?) {
      if (_innermost(candidates, menuPath) case final package?) {
        return package;
      }
    }
    if (candidates case [final onlyPackage]) {
      return onlyPackage;
    }
    if (await _activeDocumentPath() case final activePath?) {
      if (_innermost(candidates, activePath) case final package?) {
        return package;
      }
    }

    final selected = await context.window.showQuickPick(
      [
        for (final package in candidates)
          QuickPickItem(
            label: package.name,
            description: package.root,
            payload: package.root,
            icon: iconPackage,
          ),
      ],
      placeholder: placeholder,
      position: positionOf(args),
    );
    final root = selected?.payload;
    if (root is! String) {
      return null;
    }

    return packageAt(root);
  }

  /// The path a context menu action was invoked on.
  String? pathFromMenuContext(Map<String, dynamic>? args) {
    final menuContext = _mapValue(args, 'context');
    if (menuContext == null) {
      return null;
    }

    for (final candidate in [
      _mapValue(menuContext, 'file'),
      _mapValue(_mapValue(menuContext, 'tab'), 'file'),
      _mapValue(menuContext, 'primary'),
    ]) {
      if (_pathValue(candidate) case final candidatePath?) {
        return candidatePath;
      }
    }

    if (menuContext['selectedPaths'] case [final String first, ...]
        when first.isNotEmpty) {
      return first;
    }
    return null;
  }

  DartNativePackage? _innermost(
    List<DartNativePackage> candidates,
    String filePath,
  ) {
    DartNativePackage? match;
    for (final package in candidates) {
      if (!package.contains(filePath)) {
        continue;
      }
      if (match == null || package.root.length > match.root.length) {
        match = package;
      }
    }
    return match;
  }

  Future<String?> _activeDocumentPath() async {
    try {
      final uri = await context.editor.getActiveDocumentUri();
      if (uri == null) {
        return null;
      }

      return filePathOf(uri);
    } catch (_) {
      return null;
    }
  }

  static Map<String, dynamic>? _mapValue(Map? source, String key) {
    return switch (source?[key]) {
      final Map<String, dynamic> value => value,
      final Map value => Map<String, dynamic>.from(value),
      _ => null,
    };
  }

  static String? _pathValue(Map<String, dynamic>? map) {
    if (map == null) {
      return null;
    }
    if (map['path'] case final String filePath when filePath.isNotEmpty) {
      return filePath;
    }
    if (map['uri'] case final String uri when uri.isNotEmpty) {
      return filePathOf(uri);
    }

    return null;
  }

  Future<DartNativePackage?> _readPackage(String pubspecPath) async {
    try {
      final text = await context.fs.readString(pubspecPath);
      return DartNativePackage.parse(path.dirname(pubspecPath), text);
    } catch (_) {
      return null;
    }
  }

  Future<List<String>> _workspaceFolderPaths() async {
    try {
      final folders = await context.workspace.getWorkspaceFolders();
      return [
        for (final folder in folders)
          if (filePathOf(folder.uri) case final folderPath?) folderPath,
      ];
    } catch (_) {
      return const [];
    }
  }

  /// Whether [pubspecPath] is a copy in build output or tool caches. Only
  /// the part inside its workspace folder counts, so a workspace that
  /// itself lives under a `build` folder is still scanned.
  static bool isIgnoredPubspec(String pubspecPath, List<String> folders) {
    var relative = pubspecPath;
    for (final folder in folders) {
      if (!path.isWithin(folder, pubspecPath)) {
        continue;
      }
      relative = path.relative(pubspecPath, from: folder);
      break;
    }
    return path.split(relative).any(_ignoredSegments.contains);
  }

  static const _ignoredSegments = {
    '.dart_tool',
    'build',
    '.symlinks',
    'Pods',
    '.pub-cache',
  };

  /// How many pubspecs are read at once.
  static const _readBatch = 16;
}

/// The native path of a `file:` URI, or [uriOrPath] itself when it is
/// already a path. Null for other schemes and empty values.
String? filePathOf(String uriOrPath) {
  if (uriOrPath.isEmpty) {
    return null;
  }

  final uri = Uri.tryParse(uriOrPath);
  if (uri == null || !uri.hasScheme || uri.scheme.length == 1) {
    return uriOrPath;
  }
  if (uri.scheme != 'file') {
    return null;
  }

  return uri.toFilePath();
}

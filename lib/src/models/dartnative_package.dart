import 'package:path/path.dart' as path;
import 'package:yaml/yaml.dart';

/// A package that uses DartNative: its `pubspec.yaml` depends on
/// `dartnative`, or has a `dartnative:` section.
class DartNativePackage {
  const DartNativePackage({
    required this.name,
    required this.root,
    required this.isApp,
  });

  /// The package name, such as `my_app`.
  final String name;

  /// Native path of the folder holding the package's `pubspec.yaml`.
  final String root;

  /// Whether it is an app that `dn run` starts: it depends on the iOS or
  /// Android bindings. Packages and plugins depend on `dartnative` alone;
  /// a plugin's example app is an app.
  final bool isApp;

  static const _bindings = {'dartnative_ios', 'dartnative_android'};

  bool contains(String filePath) =>
      path.equals(root, filePath) || path.isWithin(root, filePath);

  /// The package [pubspec] describes, a `pubspec.yaml` in [root], or null
  /// when it does not use DartNative.
  static DartNativePackage? parse(String root, String pubspec) {
    final Object? document;
    try {
      document = loadYaml(pubspec);
    } on YamlException {
      return null;
    }
    if (document is! Map) {
      return null;
    }

    final name = document['name'];
    if (name is! String || name.isEmpty) {
      return null;
    }

    final dependencies = {
      ..._names(document['dependencies']),
      ..._names(document['dev_dependencies']),
    };
    final usesDartNative = dependencies.contains('dartnative') ||
        document.containsKey('dartnative');
    if (!usesDartNative) {
      return null;
    }

    return DartNativePackage(
      name: name,
      root: root,
      isApp: dependencies.any(_bindings.contains),
    );
  }

  static Set<String> _names(Object? section) {
    if (section is! Map) {
      return const {};
    }

    return {
      for (final key in section.keys)
        if (key is String) key,
    };
  }
}

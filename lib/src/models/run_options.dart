/// How `dn run` builds the app.
enum BuildMode {
  debug('Debug'),
  profile('Profile'),
  release('Release');

  const BuildMode(this.label);

  final String label;

  /// Only debug builds hot reload and stop on breakpoints.
  bool get supportsHotReload => this == debug;

  static BuildMode? byName(Object? name) {
    for (final mode in values) {
      if (mode.name == name) {
        return mode;
      }
    }

    return null;
  }
}

/// The options of one `dn run`, from a launch configuration.
///
/// A `launch.json` entry of the `dartnative` provider can set `target`,
/// `mode`, `flavor`, `deviceId`, `dartDefines` (a map) and `args` (more
/// `dn run` arguments).
class RunOptions {
  const RunOptions({
    this.target = defaultTarget,
    this.mode = BuildMode.debug,
    this.flavor,
    this.deviceId,
    this.dartDefines = const {},
    this.extraArguments = const [],
  });

  static const defaultTarget = 'lib/main.dart';

  /// The entry point, relative to the app or absolute.
  final String target;
  final BuildMode mode;
  final String? flavor;

  /// A device the configuration names, over the one picked in Lumide.
  final String? deviceId;
  final Map<String, String> dartDefines;
  final List<String> extraArguments;

  /// The defines that carry a license, whose values never show.
  static const secretDefines = {'DN_LICENSE_KEY', 'DART_NATIVE_LICENSE_TOKEN'};

  factory RunOptions.fromConfig(
    Map<String, Object?> config, {
    BuildMode defaultMode = BuildMode.debug,
  }) {
    return RunOptions(
      target: _text(config['target']) ?? defaultTarget,
      mode: BuildMode.byName(config['mode']) ?? defaultMode,
      flavor: _text(config['flavor']),
      deviceId: _text(config['deviceId']),
      dartDefines: switch (config['dartDefines']) {
        final Map defines => {
            for (final MapEntry(:key, :value) in defines.entries)
              if (key is String && key.isNotEmpty) key: '${value ?? ''}',
          },
        _ => const {},
      },
      extraArguments: switch (config['args']) {
        final List arguments => [
            for (final argument in arguments)
              if (argument != null) '$argument',
          ],
        _ => const [],
      },
    );
  }

  /// `dn run` arguments for [deviceId]. A debug launch always builds in
  /// debug mode, the only one with a debugger.
  List<String> arguments({required String deviceId, required bool debug}) {
    final buildMode = switch (debug) {
      true => BuildMode.debug,
      false => mode,
    };
    return [
      'run',
      '--machine',
      '-d',
      deviceId,
      '--${buildMode.name}',
      '-t',
      target,
      if (flavor case final flavor?) ...['--flavor', flavor],
      for (final MapEntry(:key, :value) in dartDefines.entries)
        '--dart-define=$key=$value',
      ...extraArguments,
    ];
  }

  static String? _text(Object? value) => switch (value) {
        final String text when text.trim().isNotEmpty => text.trim(),
        _ => null,
      };
}

/// [arguments] as one line to show, with license values masked.
String displayCommand(String executable, List<String> arguments) {
  final shown = [
    for (final (index, argument) in arguments.indexed)
      switch (index > 0 && _secretFlags.contains(arguments[index - 1])) {
        true => '••••',
        false => _masked(argument),
      },
  ];
  return '$executable ${shown.join(' ')}';
}

const _secretFlags = {'--license-key', '--license-token'};

String _masked(String argument) {
  for (final define in RunOptions.secretDefines) {
    final prefix = '--dart-define=$define=';
    if (argument.startsWith(prefix)) {
      return '$prefix••••';
    }
  }
  if (argument.startsWith('--license-key=') ||
      argument.startsWith('--license-token=')) {
    return '${argument.substring(0, argument.indexOf('=') + 1)}••••';
  }

  return argument;
}

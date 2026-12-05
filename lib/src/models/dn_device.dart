import 'dart:convert';

/// A device or simulator `dn devices --machine` lists.
class DnDevice {
  const DnDevice({
    required this.id,
    required this.name,
    this.targetPlatform = '',
    this.sdk,
    this.isEmulator = false,
    this.isSupported = true,
    this.canStartPaused = false,
  });

  final String id;
  final String name;

  /// Such as `ios` or `android-arm64`.
  final String targetPlatform;

  /// The OS it runs, such as `iOS 26.6 23G71`.
  final String? sdk;

  /// Whether it is a simulator or an emulator.
  final bool isEmulator;
  final bool isSupported;

  /// Whether an app can start on it paused, waiting for the debugger.
  final bool canStartPaused;

  bool get isIos => targetPlatform.startsWith('ios');

  bool get isAndroid => targetPlatform.startsWith('android');

  /// The platform as people say it, such as `iOS Simulator`.
  String get platformLabel {
    final platform = switch ((isIos, isAndroid)) {
      (true, _) => 'iOS',
      (_, true) => 'Android',
      _ => targetPlatform,
    };
    if (!isEmulator) {
      return platform;
    }

    return switch ((isIos, isAndroid)) {
      (true, _) => '$platform Simulator',
      (_, true) => '$platform Emulator',
      _ => platform,
    };
  }

  static DnDevice? fromJson(Object? json) {
    if (json is! Map) {
      return null;
    }

    final id = json['id'];
    final name = json['name'];
    if (id is! String || id.isEmpty) {
      return null;
    }

    final capabilities = switch (json['capabilities']) {
      final Map capabilities => capabilities,
      _ => const {},
    };
    return DnDevice(
      id: id,
      name: switch (name) {
        final String name when name.isNotEmpty => name,
        _ => id,
      },
      targetPlatform: json['targetPlatform']?.toString() ?? '',
      sdk: json['sdk']?.toString(),
      isEmulator: json['emulator'] == true,
      isSupported: json['isSupported'] != false,
      canStartPaused: capabilities['startPaused'] == true,
    );
  }

  /// The supported devices in [output], `dn devices --machine`'s output.
  /// Text around the JSON, such as notes dn prints first, is ignored.
  static List<DnDevice> parseList(String output) {
    final start = output.indexOf('[');
    final end = output.lastIndexOf(']');
    if (start < 0 || end < start) {
      return const [];
    }

    final Object? decoded;
    try {
      decoded = jsonDecode(output.substring(start, end + 1));
    } on FormatException {
      return const [];
    }
    if (decoded is! List) {
      return const [];
    }

    return [
      for (final entry in decoded)
        if (fromJson(entry) case final device? when device.isSupported) device,
    ];
  }

  /// Physical devices first, then simulators and emulators, each by name.
  static int compare(DnDevice first, DnDevice second) {
    if (first.isEmulator != second.isEmulator) {
      return switch (first.isEmulator) {
        true => 1,
        false => -1,
      };
    }

    return first.name.toLowerCase().compareTo(second.name.toLowerCase());
  }
}

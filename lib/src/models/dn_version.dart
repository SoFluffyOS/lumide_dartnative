/// What `dn --version` says about the installed SDK.
class DnVersion {
  const DnVersion({this.release, this.channel, this.dartVersion});

  /// The DartNative release, such as `1.10.1`; null before the SDK knows it,
  /// which is the case until its first `dn pub get`.
  final String? release;

  /// The release channel, such as `stable`.
  final String? channel;

  /// The Dart SDK the release comes with, such as `3.12.2`.
  final String? dartVersion;

  static final _header = RegExp(
    r'^(?:DartNative|Flutter)(?: (\S+))? • (?:framework edition \S+ • )?channel (\S+)',
    multiLine: true,
  );
  static final _dart = RegExp(r'^Tools • Dart (\S+)', multiLine: true);

  /// The version in [output], `dn --version`'s output; null when it holds
  /// none, such as when dn failed.
  static DnVersion? parse(String output) {
    final header = _header.firstMatch(output);
    if (header == null) {
      return null;
    }

    return DnVersion(
      release: header.group(1),
      channel: header.group(2),
      dartVersion: _dart.firstMatch(output)?.group(1),
    );
  }

  /// How the version reads in the status bar's tooltip.
  String get label {
    final name = switch (release) {
      final release? => 'DartNative $release',
      null => 'DartNative',
    };
    return switch (dartVersion) {
      final dart? => '$name • Dart $dart',
      null => name,
    };
  }

  @override
  String toString() => release ?? 'unknown';

  @override
  bool operator ==(Object other) =>
      other is DnVersion &&
      other.release == release &&
      other.channel == channel &&
      other.dartVersion == dartVersion;

  @override
  int get hashCode => Object.hash(release, channel, dartVersion);
}

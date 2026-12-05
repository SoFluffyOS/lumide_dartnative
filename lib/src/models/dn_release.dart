/// Whether a release can be switched to.
enum DnReleaseAvailability {
  available,

  /// Withdrawn: `dn use` asks for `--force`.
  notRecommended,

  /// Its files are gone; it cannot be switched to.
  retired,
}

/// One row of `dn releases`.
class DnRelease {
  const DnRelease({
    required this.version,
    required this.availability,
    this.date,
    this.reason,
    this.inUse = false,
    this.isDowngradeTarget = false,
  });

  /// The release number, such as `1.10.1`.
  final String version;
  final DnReleaseAvailability availability;

  /// The release day as `dn releases` prints it, such as `2026-12-01`.
  final String? date;

  /// Why a release is not recommended, when dn says.
  final String? reason;

  /// Whether this SDK runs this release now.
  final bool inUse;

  /// Whether `dn downgrade` goes back to this release.
  final bool isDowngradeTarget;

  bool get canSwitchTo => availability != DnReleaseAvailability.retired;

  static final _row = RegExp(
    r'^(\d+\.\d+\.\d+\S*)\s+(?:(\d{4}-\d{2}-\d{2})\s+)?(.+?)\s*$',
  );
  static const _inUseMark = '← in use';
  static const _downgradeMark = '← "dn downgrade" returns here';
  static const _notRecommended = 'not recommended';

  /// The releases in [output], `dn releases`' table, newest first as dn
  /// lists them. Lines that are not rows, such as the header or an offline
  /// note, are skipped.
  static List<DnRelease> parseList(String output) {
    return [
      for (final line in output.split('\n'))
        if (_parseRow(line.trimRight()) case final release?) release,
    ];
  }

  static DnRelease? _parseRow(String line) {
    final match = _row.firstMatch(line);
    if (match == null) {
      return null;
    }

    final version = match.group(1) ?? '';
    var state = match.group(3) ?? '';
    final inUse = state.endsWith(_inUseMark);
    final isDowngradeTarget = state.endsWith(_downgradeMark);
    if (inUse) {
      state = state.substring(0, state.length - _inUseMark.length).trim();
    }
    if (isDowngradeTarget) {
      state = state.substring(0, state.length - _downgradeMark.length).trim();
    }

    final availability = switch (state) {
      'available' => DnReleaseAvailability.available,
      'no longer available' => DnReleaseAvailability.retired,
      _ when state.startsWith(_notRecommended) =>
        DnReleaseAvailability.notRecommended,
      _ => null,
    };
    if (availability == null) {
      return null;
    }

    final reason = switch (state.indexOf(':')) {
      -1 => null,
      final colon => state.substring(colon + 1).trim(),
    };
    return DnRelease(
      version: version,
      availability: availability,
      date: match.group(2),
      reason: switch (reason) {
        '' => null,
        _ => reason,
      },
      inUse: inUse,
      isDowngradeTarget: isDowngradeTarget,
    );
  }
}

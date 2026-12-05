import 'package:lumide_dartnative/lumide_dartnative.dart';
import 'package:test/test.dart';

void main() {
  const output = '''
Release  Date        State
1.10.1   2026-12-01  available  ← in use
1.10.0   2026-11-22  not recommended: crashes on Android 12  ← "dn downgrade" returns here
1.9.0    2026-11-20  available
1.1.0    2026-10-03  no longer available

To switch: dn use <release>
''';

  test('reads each row of dn releases', () {
    final releases = DnRelease.parseList(output);

    expect([for (final release in releases) release.version],
        ['1.10.1', '1.10.0', '1.9.0', '1.1.0']);
  });

  test('marks the release in use and the downgrade target', () {
    final [inUse, previous, ...] = DnRelease.parseList(output);

    expect(inUse.inUse, isTrue);
    expect(inUse.availability, DnReleaseAvailability.available);
    expect(inUse.date, '2026-12-01');
    expect(previous.isDowngradeTarget, isTrue);
    expect(previous.inUse, isFalse);
  });

  test('keeps the reason a release is not recommended', () {
    final previous = DnRelease.parseList(output)[1];

    expect(previous.availability, DnReleaseAvailability.notRecommended);
    expect(previous.reason, 'crashes on Android 12');
    expect(previous.canSwitchTo, isTrue);
  });

  test('cannot switch to a release that is no longer available', () {
    final retired = DnRelease.parseList(output).last;

    expect(retired.availability, DnReleaseAvailability.retired);
    expect(retired.canSwitchTo, isFalse);
  });

  test('skips text that is not a row', () {
    expect(DnRelease.parseList('Could not reach the release server.'), isEmpty);
  });
}

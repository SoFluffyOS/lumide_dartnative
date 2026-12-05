import 'package:lumide_dartnative/lumide_dartnative.dart';
import 'package:test/test.dart';

void main() {
  test('reads the release, channel and Dart version', () {
    final version = DnVersion.parse(
      'DartNative 1.10.1 • channel stable • https://dartnative.com\n'
      'Framework • revision 0123abcd (5 days ago)\n'
      'Tools • Dart 3.12.2 • DevTools 2.57.0\n',
    );

    expect(version?.release, '1.10.1');
    expect(version?.channel, 'stable');
    expect(version?.dartVersion, '3.12.2');
    expect(version?.label, 'DartNative 1.10.1 • Dart 3.12.2');
  });

  test('reads a header without a release number', () {
    final version = DnVersion.parse('DartNative • channel main • unknown');

    expect(version?.release, isNull);
    expect(version?.channel, 'main');
    expect(version?.label, 'DartNative');
  });

  test('is null for output that is not a version', () {
    expect(DnVersion.parse('zsh: command not found: dn'), isNull);
    expect(DnVersion.parse(''), isNull);
  });
}

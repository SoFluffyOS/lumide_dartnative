import 'package:lumide_dartnative/lumide_dartnative.dart';
import 'package:test/test.dart';

void main() {
  test('builds dn run arguments from a launch configuration', () {
    final options = RunOptions.fromConfig({
      'target': 'lib/main_dev.dart',
      'mode': 'profile',
      'flavor': 'dev',
      'dartDefines': {'API': 'https://example.com'},
      'args': ['--verbose'],
    });

    expect(options.arguments(deviceId: 'SIM-1', debug: false), [
      'run',
      '--machine',
      '-d',
      'SIM-1',
      '--profile',
      '-t',
      'lib/main_dev.dart',
      '--flavor',
      'dev',
      '--dart-define=API=https://example.com',
      '--verbose',
    ]);
  });

  test('debugging always builds in debug mode', () {
    final options = RunOptions.fromConfig({'mode': 'release'});

    expect(
      options.arguments(deviceId: 'SIM-1', debug: true),
      contains('--debug'),
    );
  });

  test('falls back to the default mode and entry point', () {
    final options = RunOptions.fromConfig(
      {'target': '  ', 'mode': 'fast'},
      defaultMode: BuildMode.profile,
    );

    expect(options.target, RunOptions.defaultTarget);
    expect(options.mode, BuildMode.profile);
    expect(options.deviceId, isNull);
  });

  test('only debug builds hot reload', () {
    expect(BuildMode.debug.supportsHotReload, isTrue);
    expect(BuildMode.profile.supportsHotReload, isFalse);
    expect(BuildMode.release.supportsHotReload, isFalse);
  });

  group('displayCommand', () {
    test('masks license defines', () {
      final shown = displayCommand('dn', [
        'run',
        '--dart-define=DN_LICENSE_KEY=dnk_secret',
        '--dart-define=DART_NATIVE_LICENSE_TOKEN=token',
        '--dart-define=API=public',
      ]);

      expect(shown, isNot(contains('secret')));
      expect(shown, isNot(contains('=token')));
      expect(shown, contains('--dart-define=API=public'));
    });

    test('masks a license key given as a flag, either way', () {
      final shown = displayCommand('dn', [
        'config',
        '--license-key',
        'dnk_secret',
        '--license-token=other_secret',
      ]);

      expect(shown, isNot(contains('secret')));
      expect(shown, startsWith('dn config --license-key ••••'));
    });
  });
}

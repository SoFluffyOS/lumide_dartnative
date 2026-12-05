import 'package:lumide_dartnative/lumide_dartnative.dart';
import 'package:test/test.dart';

import 'support/fake_host.dart';

void main() {
  SdkService service(
    FakeHost host, {
    bool isWindows = false,
    Set<String> existing = const {},
    Map<String, String> environment = const {'HOME': '/Users/me'},
  }) =>
      SdkService(
        host,
        LogService((_) {}),
        environment: environment,
        isWindows: isWindows,
        fileExists: existing.contains,
      );

  test('looks in the installer folder by default', () {
    expect(service(FakeHost()).candidates(''), ['/Users/me/zero/bin/dn']);
  });

  test('takes the setting as the SDK, its bin folder or dn itself', () {
    final sdk = service(FakeHost());

    expect(sdk.candidates('/opt/zero'), [
      '/opt/zero/bin/dn',
      '/opt/zero/dn',
    ]);
    expect(sdk.candidates('/opt/zero/bin/dn'), [
      '/opt/zero/bin/dn',
      '/opt/zero/bin/dn/bin/dn',
      '/opt/zero/bin/dn/dn',
    ]);
    expect(sdk.candidates('~/sdks/zero').first, '/Users/me/sdks/zero/bin/dn');
  });

  test('runs dn.bat on Windows', () {
    final sdk = service(
      FakeHost(),
      isWindows: true,
      environment: const {'USERPROFILE': r'C:\Users\me'},
    );

    expect(sdk.candidates(''), [
      r'C:\Users\me\zero\bin\dn.bat',
      r'C:\zero\bin\dn.bat',
    ]);
  });

  test('uses the first dn that exists, else the one on the PATH', () async {
    final host = FakeHost();

    expect(await service(host).executable(), 'dn');
    expect(
      await service(host, existing: {'/Users/me/zero/bin/dn'}).executable(),
      '/Users/me/zero/bin/dn',
    );

    host.workspace.settings[confSdkPath] = '/opt/zero';
    expect(
      await service(
        host,
        existing: {'/Users/me/zero/bin/dn', '/opt/zero/bin/dn'},
      ).executable(),
      '/opt/zero/bin/dn',
    );
  });

  test('reads the version once and reports changes', () async {
    final host = FakeHost();
    final sdk = service(host);
    final reported = <DnVersion?>[];
    sdk.onDidChangeVersion = reported.add;

    final version = await sdk.version();
    await sdk.version();

    expect(version?.release, '1.10.1');
    expect(reported, [version]);
    expect(
      host.shell.ran.where((command) => command.last == '--version'),
      hasLength(1),
    );
  });

  test('is null when dn is missing', () async {
    final host = FakeHost();
    host.shell.answers.remove('--version');

    expect(await service(host).version(), isNull);
  });
}

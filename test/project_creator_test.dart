import 'package:lumide_api/lumide_api.dart';
import 'package:lumide_dartnative/lumide_dartnative.dart';
import 'package:test/test.dart';

void main() {
  late List<(List<String>, String?)> ran;
  late ProcessResult result;
  late DnVersion? version;
  late Object? startError;
  late ProjectCreator creator;

  setUp(() {
    ran = [];
    result = const ProcessResult(exitCode: 0, stdout: 'All done!', stderr: '');
    version = DnVersion.parse('DartNative 1.10.1 • channel stable');
    startError = null;
    creator = ProjectCreator(
      (arguments, {workingDirectory}) async {
        if (startError case final error?) {
          throw error;
        }

        ran.add((arguments, workingDirectory));
        return result;
      },
      sdkVersion: () async => version,
    );
  });

  Matcher throwsMissingSdk() => throwsA(
        isA<Exception>().having(
          (error) => '$error',
          'message',
          'Exception: ${SdkService.missingMessage}',
        ),
      );

  LumideProjectCreateRequest request(String templateId) =>
      LumideProjectCreateRequest(
        templateId: templateId,
        name: 'my_app',
        parent: '/work',
        path: '/work/my_app',
      );

  test('runs dn create in the parent folder and opens the entry file',
      () async {
    final creation = await creator.create(request('dartnative.app'));

    final (arguments, folder) = ran.single;
    expect(arguments.take(3), ['create', '--template', 'app']);
    expect(arguments.last, 'my_app');
    expect(folder, '/work');
    expect(creation.openFiles, ['lib/main.dart']);
  });

  test('a failure shows the last lines dn printed', () async {
    result = const ProcessResult(
      exitCode: 1,
      stdout: '',
      stderr: 'one\ntwo\nthree\nfour\nfive\n',
    );

    expect(
      () => creator.create(request('dartnative.package')),
      throwsA(
        isA<Exception>().having(
          (error) => '$error',
          'message',
          allOf(contains('two\nthree\nfour\nfive'), isNot(contains('one'))),
        ),
      ),
    );
  });

  test('without the SDK, says how to install it and never runs dn', () async {
    version = null;

    await expectLater(
      creator.create(request('dartnative.app')),
      throwsMissingSdk(),
    );
    expect(ran, isEmpty);
  });

  test('a dn that cannot start is reported as a missing SDK', () async {
    startError = Exception('No such file or directory');

    await expectLater(
      creator.create(request('dartnative.app')),
      throwsMissingSdk(),
    );
  });

  test('rejects a template it does not know', () {
    expect(() => creator.create(request('flutter.app')), throwsException);
  });
}

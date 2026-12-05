import 'package:lumide_api/lumide_api.dart';
import 'package:lumide_dartnative/lumide_dartnative.dart';
import 'package:test/test.dart';

void main() {
  LumideProjectCreateRequest request(
    String templateId, {
    Map<String, Object?> values = const {},
  }) =>
      LumideProjectCreateRequest(
        templateId: templateId,
        name: 'my_app',
        parent: '/work',
        path: '/work/my_app',
        values: values,
      );

  test('an app takes its platforms, organization and description', () {
    final arguments = DartNativeProjectTemplate.app.createArgs(
      request(
        'dartnative.app',
        values: {
          'platforms': ['ios'],
          'org': 'com.example',
          'description': 'A test app',
          'pub': false,
        },
      ),
    );

    expect(arguments, [
      'create',
      '--template',
      'app',
      '--platforms',
      'ios',
      '--org',
      'com.example',
      '--description',
      'A test app',
      '--no-pub',
      '--project-name',
      'my_app',
      'my_app',
    ]);
  });

  test('a package ignores platform fields', () {
    final arguments = DartNativeProjectTemplate.package.createArgs(
      request(
        'dartnative.package',
        values: {
          'platforms': ['ios'],
          'org': 'com.example',
        },
      ),
    );

    expect(arguments, isNot(contains('--platforms')));
    expect(arguments, isNot(contains('--org')));
    expect(arguments, isNot(contains('--no-pub')));
  });

  test('finds templates by id', () {
    expect(
      DartNativeProjectTemplate.byId('dartnative.empty'),
      DartNativeProjectTemplate.empty,
    );
    expect(DartNativeProjectTemplate.byId('flutter.app'), isNull);
  });

  test('opens main.dart in apps and the library in packages', () {
    expect(DartNativeProjectTemplate.app.entryFile('x'), 'lib/main.dart');
    expect(DartNativeProjectTemplate.plugin.entryFile('x'), 'lib/x.dart');
  });
}

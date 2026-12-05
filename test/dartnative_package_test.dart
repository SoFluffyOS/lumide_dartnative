import 'package:lumide_dartnative/lumide_dartnative.dart';
import 'package:test/test.dart';

import 'support/fake_host.dart';

void main() {
  test('an app depends on a platform package', () {
    final package = DartNativePackage.parse('/work/my_app', appPubspec);

    expect(package?.name, 'my_app');
    expect(package?.isApp, isTrue);
  });

  test('a package depending on dartnative alone is not an app', () {
    final package = DartNativePackage.parse('/work/my_pkg', '''
name: my_pkg
dependencies:
  dartnative: any
''');

    expect(package?.isApp, isFalse);
  });

  test('a Flutter or plain Dart package is not a DartNative one', () {
    expect(
      DartNativePackage.parse('/work/flutter_app', '''
name: flutter_app
dependencies:
  flutter:
    sdk: flutter
'''),
      isNull,
    );
    expect(DartNativePackage.parse('/work/tool', 'name: tool\n'), isNull);
  });

  test('a broken pubspec is no package', () {
    expect(DartNativePackage.parse('/work/broken', 'name: [oops'), isNull);
  });
}

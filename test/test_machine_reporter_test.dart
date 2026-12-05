import 'package:lumide_api/lumide_api.dart';
import 'package:lumide_dartnative/lumide_dartnative.dart';
import 'package:test/test.dart';

import 'support/test_output.dart';

void main() {
  late List<String> output;
  late TestMachineReporter reporter;

  setUp(() {
    output = [];
    reporter = TestMachineReporter(
      projectRoot: '/work/my_app',
      onOutput: output.add,
    );
    testMachineOutput.split('\n').forEach(reporter.addLine);
    reporter.finish();
  });

  LumideTestResult? latest(String label) => reporter
      .takePending()
      .where((result) => result.label == label)
      .lastOrNull;

  test('reports passing and failing tests', () {
    final results = reporter.takePending();
    final states = {
      for (final result in results) result.label: result.state,
    };

    expect(states['adds one'], LumideTestState.passed);
    expect(states['subtracts one'], LumideTestState.failed);
    expect(reporter.summary, '1 passed, 1 failed');
    expect(reporter.hasFailures, isTrue);
  });

  test('hides the loading test', () {
    expect(latest('loading /work/my_app/test/app_test.dart'), isNull);
  });

  test('prints and failures go to the output', () {
    expect(output.join('\n'), contains('checking'));
    expect(output.join('\n'), contains('Expected: <1>'));
  });

  test('ignores the tool events dn prints between results', () {
    expect(output.join('\n'), isNot(contains('test.startedProcess')));
  });

  test('can run a reported test again by its id', () {
    final failed = latest('subtracts one');
    final target = switch (failed) {
      final result? => reporter.targetOf(result.id),
      null => null,
    };

    expect(target?.file, '/work/my_app/test/app_test.dart');
    expect(target?.name, 'subtracts one');
  });
}

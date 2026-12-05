import 'package:lumide_dartnative/lumide_dartnative.dart';
import 'package:test/test.dart';

void main() {
  group('positionOf', () {
    test('reads whole numbers', () {
      expect(
        positionOf({
          'position': {'x': 120, 'y': 48},
        }),
        {'x': 120, 'y': 48},
      );
    });

    test('truncates fractions to ints', () {
      expect(
        positionOf({
          'position': {'x': 120.9, 'y': 48.2},
        }),
        {'x': 120, 'y': 48},
      );
    });

    test('is null without arguments or a position', () {
      expect(positionOf(null), isNull);
      expect(positionOf(const {}), isNull);
      expect(positionOf({'position': null}), isNull);
    });

    test('is null for a malformed position', () {
      expect(positionOf({'position': 'top'}), isNull);
      expect(
        positionOf({
          'position': {'x': 1},
        }),
        isNull,
      );
      expect(
        positionOf({
          'position': {'x': '1', 'y': 2},
        }),
        isNull,
      );
      expect(
        positionOf({
          'position': {'x': double.nan, 'y': 2},
        }),
        isNull,
      );
    });
  });
}

import 'package:lumide_dartnative/lumide_dartnative.dart';
import 'package:test/test.dart';

void main() {
  test('joins lines split across chunks', () {
    final buffer = LineBuffer();

    expect(buffer.add('[{"event":'), isEmpty);
    expect(buffer.add('"app.start"}]\nnext'), ['[{"event":"app.start"}]']);
    expect(buffer.add(' line\r\n'), ['next line']);
  });

  test('returns every line a chunk completes', () {
    expect(LineBuffer().add('a\nb\nc\n'), ['a', 'b', 'c']);
  });

  test('gives the last partial line when the output ends', () {
    final buffer = LineBuffer()..add('last');

    expect(buffer.close(), ['last']);
    expect(buffer.close(), isEmpty);
  });

  test('cuts a line that never ends', () {
    final buffer = LineBuffer(maxLineLength: 4)..add('abcdefgh');

    expect(buffer.add('\n'), ['abcd']);
  });
}

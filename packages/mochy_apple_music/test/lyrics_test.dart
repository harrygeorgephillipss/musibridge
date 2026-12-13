import 'package:flutter_test/flutter_test.dart';
import 'package:mochy_apple_music/mochy_apple_music.dart';

void main() {
  test('parses synced TTML and finds the current line', () {
    final l = parseTtmlLyrics('''
<tt xmlns="http://www.w3.org/ns/ttml"><body><div>
  <p begin="00:00:05.000" end="00:00:08.500">Second line</p>
  <p begin="1.5s" end="4s">First   line</p>
  <p begin="1:02.250">Third</p>
</div></body></tt>''')!;
    expect(l.synced, isTrue);
    expect(l.lines.map((e) => e.text), ['First line', 'Second line', 'Third']);
    expect(l.lineAt(Duration.zero), -1);
    expect(l.lineAt(const Duration(seconds: 6)), 1);
    expect(l.lineAt(const Duration(minutes: 5)), 2);
    expect(l.lines.last.start, const Duration(minutes: 1, seconds: 2, milliseconds: 250));
  });

  test('missing timing makes lyrics unsynchronised instead of inventing it', () {
    final l = parseTtmlLyrics('<tt><body><div><p begin="1s">A</p><p>B</p></div></body></tt>')!;
    expect(l.synced, isFalse);
    expect(l.lines.every((x) => x.start == null), isTrue);
    expect(l.lineAt(const Duration(seconds: 3)), -1);
  });

  test('invalid documents return null', () {
    expect(parseTtmlLyrics('not xml'), isNull);
    expect(parseTtmlLyrics('<tt/>'), isNull);
  });

  test('clock formats', () {
    expect(parseTtmlTime('750ms'), const Duration(milliseconds: 750));
    expect(parseTtmlTime('00:01:02.5'), const Duration(minutes: 1, seconds: 2, milliseconds: 500));
    expect(parseTtmlTime('bogus'), isNull);
  });
}

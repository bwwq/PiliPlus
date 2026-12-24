import 'package:PiliPlus/pages/sponsor_block/ai_skip.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('accepts an API base or a full chat endpoint', () {
    const endpoint = 'https://example.org/v1/chat/completions';
    for (final base in ['https://example.org/v1/', endpoint]) {
      expect(AiSkipConfig({'baseUrl': base}).endpoint.toString(), endpoint);
    }
    expect(AiSkipConfig({}).enabled, isFalse);
    expect(AiSkipConfig({'baseUrl': 'bad'}).endpoint, isNull);
  });

  test('splits long subtitles without splitting an emoji', () {
    final chunks = AiSkip.chunks([
      (from: 5.0, text: '1234🙂5'),
    ], limit: 11).toList();
    expect(chunks, ['[5.0] 1234', '[5.0] 🙂5']);
  });

  test('validates model output and merges duplicate or adjacent segments', () {
    final raw = AiSkip.parse(
      'response {"segments":['
      '{"category":"sponsor","start":5,"end":13,"confidence":0.9},'
      '{"category":"sponsor","start":11,"end":20,"confidence":"0.9"},'
      '{"category":"sponsor","start":21,"end":27,"confidence":0.8},'
      '{"category":"selfpromo","start":70,"end":120,"confidence":1}]}',
    );
    expect(AiSkip.normalize(raw, 100000, AiSkipConfig({})), [
      (start: 5000, end: 27000, category: 'sponsor'),
      (start: 70000, end: 100000, category: 'selfpromo'),
    ]);
    expect(AiSkip.normalize(raw, 100000, AiSkipConfig({'selfPromo': false})), hasLength(1));
    expect(() => AiSkip.parse('no data'), throwsFormatException);
  });

  test('discards short, uncertain, unknown or whole-video skips', () {
    const ad = {'category': 'sponsor', 'start': 0, 'end': 30, 'confidence': 1};
    expect(AiSkip.normalize([
      {...ad, 'end': 10},
      {...ad, 'confidence': 0.2},
      {...ad, 'category': 'intro'},
      {...ad, 'end': 9999},
      {...ad, 'start': 'NaN'},
    ], 120000, AiSkipConfig({})), isEmpty);
  });
}

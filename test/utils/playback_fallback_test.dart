import 'package:PiliPlus/plugin/pl_player/models/playback_fallback.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const initial = (video: 'video1', audio: 'audio1');
  const urls = (
    video: ['video1', 'video2'],
    audio: ['audio1', 'audio2'],
  );
  var reloads = 0;
  setUp(() => reloads = 0);

  PlaybackFallback queue({PlaybackUrls sources = urls, PlaybackUrls? fresh}) =>
      PlaybackFallback(
        sources,
        isCurrent: () => true,
        onSelected: (_, _) {},
        reload: () async {
          reloads++;
          return fresh;
        },
      );

  test('recognizes mpv transport failures without retrying codec errors', () {
    for (final error in [
      'Failed to open http://example.com/video',
      'Can not open external file https://example.com/audio',
      'Failed to open edl://!no_chapters',
      'tcp: ffurl_read returned 0xffffff99',
      'https: HTTP error 403 Forbidden',
      'tcp: Failed to resolve hostname example.com',
      'tcp: Connection timed out',
    ]) {
      expect(isPlaybackNetworkError(error), isTrue, reason: error);
    }
    expect(isPlaybackNetworkError('Could not open codec'), isFalse);
    expect(isPlaybackNetworkError('Failed to open file.mkv'), isFalse);
  });

  test('replaces the failed track and keeps the other one', () async {
    final fallback = queue();
    final next = await fallback.next(initial, 'Failed to open audio1', audioOnly: false);
    expect(next, (video: 'video1', audio: 'audio2'));
    expect(
      await fallback.next(next!, 'Failed to open video1', audioOnly: false),
      (video: 'video2', audio: 'audio2'),
    );
    expect(reloads, 0);
  });

  test('EDL errors exhaust distinct pairs before reloading only once', () async {
    final fallback = queue(fresh: (video: ['fresh'], audio: ['newAudio']));
    var current = initial;
    final tried = {current};
    while (true) {
      final next = await fallback.next(current, '403 Forbidden', audioOnly: false);
      if (next == null) break;
      expect(tried.add(next), isTrue);
      current = next;
    }
    expect(tried, {
      initial,
      (video: 'video1', audio: 'audio2'),
      (video: 'video2', audio: 'audio1'),
      (video: 'video2', audio: 'audio2'),
      (video: 'fresh', audio: 'newAudio'),
    });
    expect(reloads, 1);
  });

  test('audio-only mode does not retry the same audio under a new video', () async {
    final fallback = queue(fresh: (video: ['fresh'], audio: ['audio1', 'audio3']));
    final next = await fallback.next(initial, 'timeout', audioOnly: true);
    expect(next, (video: 'video1', audio: 'audio2'));
    final fresh = await fallback.next(next!, 'timeout', audioOnly: true);
    expect(fresh?.audio, 'audio3');
    expect(await fallback.next(fresh!, 'timeout', audioOnly: true), isNull);
    expect(reloads, 1);
  });

  test('a refresh returning the same single URL cannot loop', () async {
    const same = (video: ['video1'], audio: ['']);
    const single = (video: 'video1', audio: '');
    final fallback = queue(sources: same, fresh: same);
    for (var i = 0; i < 3; i++) {
      expect(await fallback.next(single, '403', audioOnly: false), isNull);
    }
    expect(reloads, 1);
  });

  test('limits attempts even for long backup lists', () async {
    final fallback = queue(
      sources: (video: List.generate(50, (i) => 'url$i'), audio: ['']),
      fresh: (video: List.generate(50, (i) => 'new$i'), audio: ['']),
    );
    var current = (video: 'url0', audio: '');
    for (var i = 0; i < 9; i++) {
      current = (await fallback.next(current, '403', audioOnly: false))!;
    }
    expect(await fallback.next(current, '403', audioOnly: false), isNull);
    expect(reloads, 1);
  });
}

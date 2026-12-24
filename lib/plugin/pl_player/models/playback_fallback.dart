bool isPlaybackNetworkError(String message) {
  final text = message.toLowerCase();
  return text.startsWith('failed to open http') ||
      text.startsWith('failed to open edl://') ||
      text.startsWith('can not open external file http') ||
      text.startsWith('tcp: ffurl_read returned ') ||
      text.contains('http error 403') ||
      text.contains('403 forbidden') ||
      text.contains('failed to resolve hostname') ||
      text.contains('connection timed out') ||
      text.contains('connection refused') ||
      text.contains('network is unreachable');
}

typedef PlaybackUrls = ({List<String> video, List<String> audio});
typedef PlaybackPair = ({String video, String audio});

/// One queue per playback request. mpv can report a failure for a specific
/// DASH track or just report the whole EDL as unplayable.
class PlaybackFallback {
  PlaybackFallback(
    this._urls, {
    required this.reload,
    required this.isCurrent,
    required this.onSelected,
  });

  PlaybackUrls _urls;
  PlaybackUrls get urls => _urls;
  final Future<PlaybackUrls?> Function() reload;
  final bool Function() isCurrent;
  final void Function(PlaybackPair, PlaybackUrls) onSelected;
  final _tried = <PlaybackPair>{};
  bool _reloaded = false;
  // Bound attempts even when a response includes many backups.
  int _remaining = 6;

  Iterable<PlaybackPair> _alternatives(
    PlaybackPair current,
    String error,
    bool audioOnly,
  ) sync* {
    final video = _urls.video;
    final audio = _urls.audio;
    final hasAudio = current.audio.isNotEmpty;
    final failedVideo = error.contains(current.video);
    final failedAudio = hasAudio && error.contains(current.audio);
    if (hasAudio && (audioOnly || (failedAudio && !failedVideo))) {
      for (final url in audio) {
        yield (video: current.video, audio: url);
      }
      return;
    }
    if (failedVideo && !failedAudio) {
      for (final url in video) {
        yield (video: url, audio: current.audio);
      }
      return;
    }
    // Unknown failing track. Try each backup with the preferred counterpart
    // and then try both together, without building a Cartesian product.
    for (var i = 0; i < video.length || i < audio.length; i++) {
      if (i < video.length) yield (video: video[i], audio: audio.first);
      if (i < audio.length) yield (video: video.first, audio: audio[i]);
      if (i < video.length && i < audio.length) {
        yield (video: video[i], audio: audio[i]);
      }
    }
  }

  Future<PlaybackPair?> next(
    PlaybackPair current,
    String error, {
    required bool audioOnly,
  }) async {
    _tried.add(current);
    PlaybackPair? choose(String failure) {
      final onlyAudio = audioOnly && current.audio.isNotEmpty;
      for (final pair in _alternatives(current, failure, onlyAudio)) {
        if (onlyAudio && _tried.any((tried) => tried.audio == pair.audio)) {
          continue;
        }
        if (_tried.add(pair)) {
          _remaining--;
          return pair;
        }
      }
      return null;
    }

    if (_remaining > 0) {
      final next = choose(error);
      if (next != null) return next;
    }
    if (_reloaded) return null;
    _reloaded = true;
    final fresh = await reload();
    if (fresh == null) return null;
    _urls = fresh;
    _remaining = 3;
    return choose('');
  }
}

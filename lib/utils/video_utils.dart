import 'package:PiliPlus/common/constants.dart';
import 'package:PiliPlus/http/browser_ua.dart';
import 'package:PiliPlus/http/constants.dart';
import 'package:PiliPlus/models/common/video/base_quality.dart';
import 'package:PiliPlus/models/common/video/cdn_type.dart';
import 'package:PiliPlus/models/common/video/video_decode_type.dart';
import 'package:PiliPlus/models/video/play/url.dart'
    show AudioItem, VideoItem, FormatItem;
import 'package:PiliPlus/models_new/live/live_room_play_info/codec.dart';
import 'package:PiliPlus/utils/extension/iterable_ext.dart';
import 'package:PiliPlus/utils/storage_pref.dart';

(String userAgent, String? referer) playerHeaders(bool grpc) {
  if (grpc) return const (Constants.userAgentApp, null);
  return const (BrowserUa.pc, HttpString.baseUrl);
}

abstract final class VideoUtils {
  static CDNService cdnService = Pref.defaultCDNService;
  static String? liveCdnUrl = Pref.liveCdnUrl;
  static bool disableAudioCDN = Pref.disableAudioCDN;

  static final _mirrorHost = RegExp(
    r'^(?:upos-\w+-(?!302)\w+|(?:upos|proxy)-tf-[\w-]+)\.bilivideo\.(?:com|cn|net)$',
  );

  static bool _canReplaceAsUpos(Uri uri) {
    if (!uri.path.startsWith('/upgcxcode/') ||
        uri.host == 'akamaized.net' ||
        uri.host.endsWith('.akamaized.net')) {
      return false;
    }
    final query = uri.queryParameters;
    for (final name in query['uparams']?.split(',') ?? const <String>[]) {
      if (name.isNotEmpty && (query[name]?.isNotEmpty != true)) return false;
    }
    return true;
  }

  static String _replaceCdnHost(Uri uri, String host) =>
      uri.replace(scheme: 'https', host: host, port: 443).toString();

  static String getCdnUrl(
    Iterable<String> urls, {
    CDNService? defaultCDNService,
    bool isAudio = false,
  }) => getCdnUrls(
    urls,
    defaultCDNService: defaultCDNService,
    isAudio: isAudio,
  ).first;

  /// Keep the API's original URLs as direct fallbacks. In particular, neither
  /// Akamai nor /v1/resource signatures can be moved to a different host.
  static List<String> getCdnUrls(
    Iterable<String> urls, {
    CDNService? defaultCDNService,
    bool isAudio = false,
  }) {
    final service = defaultCDNService ?? cdnService;
    final originals = urls.where((url) => url.isNotEmpty).toSet();
    if (service == CDNService.baseUrl) return originals.toList();

    final directAudio = isAudio && disableAudioCDN;
    if (service == CDNService.akamai && !directAudio) {
      return {
        ...originals.where((url) => Uri.tryParse(url)?.host == service.host),
        ...originals,
      }.toList();
    }

    // Linked sets keep the first URL within each tier and remove duplicates
    // when several mirrors become identical after host replacement.
    final mirrors = <String>{};
    final mcdnMirrors = <String>{};
    final otherUpos = <String>{};
    for (final url in originals) {
      final uri = Uri.tryParse(url);
      if (uri == null ||
          !uri.hasAuthority ||
          (uri.scheme != 'http' && uri.scheme != 'https') ||
          !_canReplaceAsUpos(uri)) {
        continue;
      }
      final mirror = _mirrorHost.hasMatch(uri.host);
      if (mirror && uri.queryParameters['os'] != 'mcdn') {
        mirrors.add(
          directAudio || service == CDNService.backupUrl
              ? url
              : _replaceCdnHost(uri, service.host!),
        );
      } else if (!directAudio) {
        (mirror ? mcdnMirrors : otherUpos).add(
          _replaceCdnHost(uri, service.host ?? CDNService.ali.host!),
        );
      }
    }
    return {...mirrors, ...mcdnMirrors, ...otherUpos, ...originals}.toList();
  }

  static String getLiveCdnUrl(CodecItem e, {int index = 0}) {
    final urlInfo = e.urlInfo.getOrFirst(index);
    return (liveCdnUrl ?? urlInfo.host) + e.baseUrl + urlInfo.extra;
  }

  static VideoDecodeFormatType selectCodec(
    Iterable<String> codecs,
    List<VideoDecodeFormatType> preferCodecs,
  ) {
    if (preferCodecs.isNotEmpty) {
      int bestIndex = preferCodecs.length;
      for (final e in codecs) {
        for (int i = 0; i < bestIndex; i++) {
          if (preferCodecs[i].codes.any(e.startsWith)) {
            bestIndex = i;
            if (bestIndex == 0) {
              return preferCodecs[0];
            }
            break;
          }
        }
      }
      if (bestIndex < preferCodecs.length) {
        return preferCodecs[bestIndex];
      }
    }
    return VideoDecodeFormatType.fromString(codecs.first);
  }

  static int _findAvailableVideoQuality(
    List<VideoItem> videoList,
    List<int>? acceptQuality,
    int preferQuality,
  ) {
    final highestVideoQa = videoList.first.id;
    if (preferQuality >= highestVideoQa) {
      return highestVideoQa;
    }

    if (acceptQuality != null && acceptQuality.isNotEmpty) {
      return acceptQuality.findTargetMedia((e) => e, preferQuality);
    }

    return videoList.findTargetMedia((e) => e.id, preferQuality).quality.code;
  }

  static (
    int targetQuality,
    FormatItem targetFormat,
    VideoDecodeFormatType targetDecode,
    VideoItem targetVideo,
  )
  findTargetVideo(
    List<VideoItem> videoList,
    int preferQuality,
    List<int>? acceptQuality,
    List<FormatItem> supportFormats,
    List<VideoDecodeFormatType> preferCodecs,
  ) {
    assert(videoList.isNotEmpty);

    final targetQuality = _findAvailableVideoQuality(
      videoList,
      acceptQuality,
      preferQuality,
    );

    final targetFormat = supportFormats.firstWhere(
      (e) => e.quality == targetQuality,
      orElse: () => supportFormats.first,
    );

    final targetDecode = VideoUtils.selectCodec(
      targetFormat.codecs!,
      preferCodecs,
    );

    final targetQaVideoList = videoList
        .where((e) => e.id == targetQuality)
        .toList();

    final targetVideo = targetQaVideoList.firstWhere(
      (e) => targetDecode.codes.any(e.codecs!.startsWith),
      orElse: () => targetQaVideoList.first,
    );

    return (targetVideo.id, targetFormat, targetDecode, targetVideo);
  }

  static AudioItem findTargetAudio(
    List<AudioItem> audioList,
    int preferQuality,
  ) {
    assert(audioList.isNotEmpty);

    final preferredRank = AudioQuality.fromCode(preferQuality).rank;
    return audioList.findTargetMedia(
      (audio) => AudioQuality.fromCode(audio.id).rank,
      preferredRank,
    );
  }
}

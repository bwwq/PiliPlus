import 'package:PiliPlus/models/common/video/cdn_type.dart';
import 'package:PiliPlus/utils/video_utils.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const cosov =
      'https://upos-sz-mirrorcosov.bilivideo.com/upgcxcode/01/video.m4s'
      '?os=cosovbv&upsig=cosov-signature';
  const akamai =
      'https://upos-hz-mirrorakam.akamaized.net/upgcxcode/01/video.m4s'
      '?os=akam&upsig=akamai-signature&hdnts=exp%3D123~hmac%3Dabc&x=one%2btwo';
  const mcdn = 'https://example.mcdn.bilivideo.cn:4483/v1/resource/video.m4s';

  setUp(() {
    VideoUtils.cdnService = CDNService.akamai;
    VideoUtils.disableAudioCDN = false;
  });

  test('Akamai selects its signed backup without changing any bytes', () {
    expect(VideoUtils.getCdnUrl([cosov, akamai]), akamai);
  });

  test('Akamai keeps a signed primary URL', () {
    expect(VideoUtils.getCdnUrl([akamai, cosov]), akamai);
  });

  test('Akamai finds its backup after a relay URL', () {
    expect(VideoUtils.getCdnUrl([mcdn, cosov, akamai]), akamai);
  });

  test('missing Akamai backup preserves the original primary URL', () {
    expect(VideoUtils.getCdnUrl([cosov]), cosov);
    expect(VideoUtils.getCdnUrl([mcdn, cosov]), mcdn);
  });

  test('Akamai selects the signed audio backup too', () {
    expect(VideoUtils.getCdnUrl([cosov, akamai], isAudio: true), akamai);
  });

  test('disabled audio CDN still keeps the original audio mirror', () {
    VideoUtils.disableAudioCDN = true;
    expect(VideoUtils.getCdnUrl([cosov, akamai], isAudio: true), cosov);
    expect(VideoUtils.getCdnUrl([cosov, akamai]), akamai);
  });

  test('base and backup selection retain their existing behavior', () {
    expect(
      VideoUtils.getCdnUrl([
        mcdn,
        cosov,
        akamai,
      ], defaultCDNService: CDNService.baseUrl),
      mcdn,
    );
    expect(
      VideoUtils.getCdnUrl([
        mcdn,
        cosov,
        akamai,
      ], defaultCDNService: CDNService.backupUrl),
      cosov,
    );
  });

  test('other configured mirrors retain their existing behavior', () {
    expect(
      VideoUtils.getCdnUrl([cosov, akamai], defaultCDNService: CDNService.ali),
      Uri.parse(cosov).replace(host: CDNService.ali.host).toString(),
    );
  });

  group('domestic CDN', () {
    const edge =
        'http://a.edge.mountaintoys.cn:4483/upgcxcode/01/30280.m4s'
        '?os=mcdn&uparams=trid%2Cos&trid=first';
    const relay =
        'https://b.edge.mountaintoys.cn:8082/v1/resource/upgcxcode/01/30280.m4s'
        '?os=mcdn&uparams=trid,os';
    const ali =
        'https://upos-sz-mirrorali.bilivideo.com/upgcxcode/01/30280.m4s'
        '?os=mcdn&uparams=trid%2Cos&trid=first';
    const mirror =
        'http://upos-sz-mirrorcoso1.bilivideo.com:4483/upgcxcode/01/30280.m4s'
        '?os=mcdn&trid=mirror';

    setUp(() => VideoUtils.cdnService = CDNService.ali);

    test('rewrites only root paths and normalizes HTTP and port', () {
      expect(VideoUtils.getCdnUrl([edge]), ali);
      expect(
        VideoUtils.getCdnUrl([mirror.replaceFirst('mcdn', 'cos')]),
        'https://upos-sz-mirrorali.bilivideo.com/upgcxcode/01/30280.m4s'
        '?os=cos&trid=mirror',
      );
      expect(VideoUtils.getCdnUrls([relay, edge]), [ali, relay, edge]);
      expect(VideoUtils.getCdnUrl([edge, relay]), ali);
    });

    test('never sends nested paths to a mirror or proxy', () {
      for (final url in [
        relay,
        '$relay&trid=present',
        relay.replaceFirst('b.edge.mountaintoys.cn', 'a.mcdn.bilivideo.cn'),
        relay.replaceFirst('b.edge.mountaintoys.cn', '192.0.2.1'),
        'https://example.com/path?url=/upgcxcode/a',
      ]) {
        expect(VideoUtils.getCdnUrls([url]), [url]);
      }
    });

    test('validates every declared field, including on standard mirrors', () {
      for (final url in [
        edge.replaceFirst('&trid=first', ''),
        edge.replaceFirst('first', ''),
        edge.replaceFirst('trid%2Cos', 'trid%2Cos%2Cdeadline'),
        '$cosov&uparams=trid',
      ]) {
        expect(VideoUtils.getCdnUrls([url]), [url]);
      }
      expect(
        VideoUtils.getCdnUrl([edge.replaceFirst('trid%2Cos', ',trid,,os,')]),
        ali.replaceFirst('trid%2Cos', ',trid,,os,'),
      );
    });

    test('keeps stable priorities and deduplicates rewritten URLs', () {
      final second = edge.replaceFirst('first', 'second');
      final redirected = edge.replaceFirst(
        'a.edge.mountaintoys.cn',
        'upos-sz-302.bilivideo.com',
      );
      final cached = edge.replaceFirst(
        'a.edge.mountaintoys.cn',
        'cn-hk-eq-bcache-01.bilivideo.com',
      );
      expect(VideoUtils.getCdnUrl([edge, second]), ali);
      expect(VideoUtils.getCdnUrls([edge, redirected, cached, edge]), [
        ali,
        edge,
        redirected,
        cached,
      ]);
      expect(
        VideoUtils.getCdnUrl([
          edge,
          mirror,
          mirror.replaceFirst('trid=mirror', 'trid=later'),
          second,
        ]),
        'https://upos-sz-mirrorali.bilivideo.com/upgcxcode/01/30280.m4s'
        '?os=mcdn&trid=mirror',
      );
      expect(
        VideoUtils.getCdnUrl([mirror, cosov, edge]),
        VideoUtils.getCdnUrl([cosov]),
      );
    });

    test('defers Akamai without changing signed bytes', () {
      expect(
        VideoUtils.getCdnUrl([akamai, cosov]),
        VideoUtils.getCdnUrl([cosov]),
      );
      expect(VideoUtils.getCdnUrls([akamai, edge]), [ali, akamai, edge]);
      expect(VideoUtils.getCdnUrl([akamai]), akamai);
      final alternative = akamai.replaceFirst('mirrorakam', 'other');
      expect(VideoUtils.getCdnUrl([alternative]), alternative);
    });

    test('disabled audio only selects original URLs in all modes', () {
      VideoUtils.disableAudioCDN = true;
      for (final service in [
        CDNService.ali,
        CDNService.backupUrl,
        CDNService.akamai,
      ]) {
        expect(
          VideoUtils.getCdnUrls(
            [relay, edge, mirror],
            defaultCDNService: service,
            isAudio: true,
          ),
          [relay, edge, mirror],
        );
        expect(
          VideoUtils.getCdnUrl(
            [edge, cosov],
            defaultCDNService: service,
            isAudio: true,
          ),
          cosov,
        );
      }
      expect(VideoUtils.getCdnUrl([edge]), ali);
    });
  });

  test('Akamai hostname must match exactly', () {
    const lookalike =
        'https://upos-hz-mirrorakam.akamaized.net.example.com/video.m4s';
    expect(VideoUtils.getCdnUrl([cosov, lookalike, akamai]), akamai);
    expect(VideoUtils.getCdnUrl([cosov, lookalike]), cosov);
  });
}

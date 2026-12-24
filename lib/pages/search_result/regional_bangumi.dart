import 'package:PiliPlus/grpc/space.dart';
import 'package:PiliPlus/models/search/result.dart';
import 'package:PiliPlus/utils/em.dart';
import 'package:fixnum/fixnum.dart';
import 'package:flutter/services.dart';

/// A regional edition can share a title with the mainland release.
class RegionalBangumi extends SearchPgcItemModel {
  RegionalBangumi._({
    required String name,
    required String region,
    required this.aid,
    required this.episodeId,
    required this.number,
    required super.seasonId,
    required super.cover,
  }) : super(
         title: [(isEm: false, text: name)],
         seasonTypeName: region,
         indexShow: '哔哩哔哩番剧出差',
       );

  final int aid;
  final int? episodeId;
  final int? number;

  static final _label = RegExp(
    r'[（(【\[]\s*(?:僅限|仅限|限)\s*(港澳[台臺]|港澳|[台臺][灣湾]?|香港|澳門|澳门)(?:地[區区])?\s*[）)】\]]',
  );
  static final _prefix = RegExp(r'^(?:【[^】]*】\s*)+');
  static final _episode = RegExp(r'(?:^|\s)(?:第\s*)?(\d+)(?:話|话|集)?(?:\s|$)');
  static final _link = RegExp(r'(?:^|/)(ep|ss)/?(\d+)(?:[/?#]|$)');

  static RegionalBangumi? fromArchive({
    required String rawTitle,
    required int aid,
    required String cover,
    required String redirect,
    required String uri,
  }) {
    final text = Em.regTitle(rawTitle).map((part) => part.text).join();
    final label = _label.firstMatch(text);
    if (label == null || aid <= 0) return null;
    final name = text.substring(0, label.start).replaceFirst(_prefix, '').trim();
    if (name.isEmpty) return null;
    final suffix = text.substring(label.end).trim();
    final link = _link.firstMatch(redirect) ?? _link.firstMatch(uri);
    final id = int.tryParse(link?[2] ?? '');
    return RegionalBangumi._(
      name: name,
      region: _region(label[1]!),
      aid: aid,
      cover: cover,
      number: int.tryParse(_episode.firstMatch(suffix)?[1] ?? ''),
      episodeId: link?[1] == 'ep' ? id : null,
      seasonId: link?[1] == 'ss' ? id : null,
    );
  }

  // Episode titles can switch naming conventions within one season.
  static String _seasonKey(String text) {
    const roman = ['i', 'ii', 'iii', 'iv', 'v', 'vi', 'vii', 'viii', 'ix', 'x'];
    const chinese = '一二三四五六七八九十';
    final name = text.toLowerCase().trim()
        .replaceFirst(_prefix, '')
        .replaceFirstMapped(RegExp(r'第\s*([一二三四五六七八九十]|\d+)\s*季$'), (m) {
          final n = m[1]!;
          return '#${int.tryParse(n) ?? chinese.indexOf(n) + 1}';
        })
        .replaceFirstMapped(RegExp(r'\s+([ivx]+)$'), (m) {
          final i = roman.indexOf(m[1]!);
          return i < 0 ? m[0]! : '#${i + 1}';
        });
    return name.replaceAll(RegExp(r'\s+'), '');
  }

  static String _region(String label) =>
      label.replaceAll('臺', '台').replaceAll('灣', '湾').replaceAll('門', '门');

  static List<RegionalBangumi> group(Iterable<RegionalBangumi> hits) {
    final groups = <(String, String?), RegionalBangumi>{};
    for (final item in hits) {
      final key = (_seasonKey(item.title.first.text), item.seasonTypeName);
      final old = groups[key];
      if (old == null || (item.number ?? 99999) < (old.number ?? 99999)) {
        groups[key] = item;
      }
    }
    return groups.values.toList();
  }

  static List<SearchPgcItemModel> merge(
    List<SearchPgcItemModel>? original,
    List<RegionalBangumi> extra,
  ) {
    final native = original ?? const <SearchPgcItemModel>[];
    final ids = native.map((item) => item.seasonId).nonNulls.toSet();
    final titles = <(String, String)>{};
    for (final item in native) {
      final title = item.title.map((part) => part.text).join();
      final label = _label.firstMatch(title);
      if (label != null) {
        titles.add((_seasonKey(title.substring(0, label.start)), _region(label[1]!)));
      }
    }
    final added = extra.where((item) {
      if (item.seasonId != null && !ids.add(item.seasonId!)) return false;
      return !titles.contains((_seasonKey(item.title.first.text), item.seasonTypeName));
    });
    return [...added, ...native];
  }

  static const _converter = MethodChannel('piliplus/search');

  static Future<List<RegionalBangumi>> search(String keyword) async {
    final query = keyword.trim();
    if (query.isEmpty || query.length > 100 ||
        RegExp(r'^(?:av\d+|BV\w{10}|https?://)', caseSensitive: false).hasMatch(query)) {
      return [];
    }
    final hits = <RegionalBangumi>[];
    try {
      String? traditional;
      if (RegExp(r'[\u3400-\u9fff]').hasMatch(query)) {
        try {
          traditional = await _converter.invokeMethod<String>('traditional', query);
        } on PlatformException {
          // Conversion isn't required for the original search.
        } on MissingPluginException {
          // No Android ICU on other platforms.
        }
      }
      for (final term in {if (traditional?.isNotEmpty == true) traditional!, query}) {
        const size = 20;
        for (var page = 1; page <= 3; page++) {
          final result = await SpaceGrpc.searchArchive(
            mid: Int64(11783021),
            pn: page,
            ps: Int64(size),
            keyword: term,
          ).timeout(const Duration(seconds: 4));
          final data = result.dataOrNull;
          if (data == null || data.archives.isEmpty) break;
          for (final row in data.archives) {
            if (row.isPugv || !row.hasArchive()) continue;
            final arc = row.archive;
            final hit = fromArchive(
              rawTitle: arc.title,
              aid: arc.aid.toInt(),
              cover: arc.pic,
              redirect: arc.redirectUrl,
              uri: row.uri,
            );
            if (hit != null) hits.add(hit);
          }
          if (page * size >= data.total.toInt()) break;
        }
        if (hits.isNotEmpty) break;
      }
    } catch (_) {
      // This auxiliary request must never hide normal Bilibili results.
    }
    return group(hits);
  }
}

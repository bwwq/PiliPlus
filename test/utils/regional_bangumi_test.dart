import 'package:PiliPlus/models/search/result.dart';
import 'package:PiliPlus/pages/search_result/regional_bangumi.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  RegionalBangumi? hit(String title, {String redirect = '', String uri = ''}) =>
      RegionalBangumi.fromArchive(
        rawTitle: title,
        aid: 123,
        cover: 'cover',
        redirect: redirect,
        uri: uri,
      );

  test('keeps the season name, removes markup and groups numbered uploads', () {
    final last = hit(
      '【7月/完結】<em class="keyword">OVERLORD</em> 第四季（僅限港澳台地區）13',
      redirect: 'https://www.bilibili.com/bangumi/play/ep1234?from=space',
    )!;
    final first = hit(
      '【7月】OVERLORD 第四季（僅限港澳臺地區）01',
      uri: 'bilibili://pgc/season/ep/101',
    )!;
    final other = hit('OVERLORD 第三季（僅限港澳台地區）02')!;
    expect(last.title.single.text, 'OVERLORD 第四季');
    expect(last.episodeId, 1234);
    expect(first.episodeId, 101);
    expect(first.seasonTypeName, '港澳台');
    expect(RegionalBangumi.group([last, first, other]), [first, other]);
  });

  test('groups numeral aliases without dropping other seasons', () {
    final fourth = hit('OVERLORD 第四季（僅限港澳台地區）02')!;
    final alias = hit('OVERLORD IV（僅限港澳台地區）01')!;
    final third = hit('OVERLORD III（僅限港澳台地區）01')!;
    final first = hit('OVERLORD（僅限港澳台地區）01')!;
    expect(RegionalBangumi.group([fourth, alias, third, first]), [alias, third, first]);
    final native = SearchPgcItemModel.fromJson({
      'title': 'OVERLORD 第4季（僅限港澳台地區）',
    });
    expect(RegionalBangumi.merge([native], [first, alias]), [first, native]);
  });

  test('keeps other regions and excludes unrelated uploads', () {
    expect(hit('OVERLORD 第四季 13'), isNull);
    expect(hit('只有预告（台湾）'), isNull);
    expect(hit('（僅限港澳台地區）01'), isNull);
    expect(hit('咒術迴戰（僅限台灣地區）01')!.seasonTypeName, '台湾');
    expect(hit('咒术回战(仅限港澳地区) 第1话')!.number, 1);
  });

  test('retains the mainland edition and removes an identical season', () {
    final item = hit('作品名（僅限港澳台地區）02', redirect: '/bangumi/play/ss777')!;
    final mainland = SearchPgcItemModel.fromJson({'title': '作品名', 'season_id': 2});
    final same = SearchPgcItemModel.fromJson({'title': '作品名', 'season_id': 777});
    expect(item.seasonId, 777);
    expect(RegionalBangumi.merge([mainland], [item]), [item, mainland]);
    expect(RegionalBangumi.merge([same], [item]), [same]);
    expect(RegionalBangumi.merge(null, [item]), [item]);
    expect(RegionalBangumi.merge([mainland], []), [mainland]);
  });
}

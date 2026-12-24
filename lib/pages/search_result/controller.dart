import 'package:PiliPlus/models/common/search/search_type.dart';
import 'package:PiliPlus/models/search/result.dart';
import 'package:PiliPlus/pages/search_result/regional_bangumi.dart';
import 'package:get/get.dart';

class SearchResultController extends GetxController {
  String keyword = Get.parameters['keyword'] ?? '';

  RxList<int> count = List.filled(SearchType.actives.length, -1).obs;

  // One lookup shared by the two tabs. Native results render immediately.
  final regional = <RegionalBangumi>[].obs;
  List<SearchPgcItemModel>? firstPage;

  @override
  void onInit() {
    super.onInit();
    RegionalBangumi.search(keyword).then((items) {
      if (!isClosed && items.isNotEmpty) regional.assignAll(items);
    });
  }

  int countFor(SearchType type) {
    final total = count[type.index];
    if (type != SearchType.media_bangumi || total < 0 || regional.isEmpty) {
      return total;
    }
    final items = firstPage;
    return total + RegionalBangumi.merge(items, regional).length - (items?.length ?? 0);
  }

  RxInt toTopIndex = (-1).obs;

  @override
  void onClose() {
    toTopIndex.close();
    super.onClose();
  }
}

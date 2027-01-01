import 'package:flutter/foundation.dart';

class FinancialFilters {
  static final revision = ValueNotifier<int>(0);
  static String? siteId;
  static DateTime? from;
  static DateTime? to;

  static void apply(String? site, DateTime? start, DateTime? end) {
    siteId = site;
    from = start;
    to = end;
    revision.value++;
  }
}

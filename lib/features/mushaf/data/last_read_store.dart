// يحفظ آخر صفحة اتفتحت في المصحف في ملف صغير على الموبايل (بدون قاعدة
// بيانات ولا إنترنت)، ويرجّعها لما التطبيق يتفتح تاني.

import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';

class LastReadStore {
  static const _fileName = 'last_read_page.txt';

  static Future<File> _file() async {
    final dir = await getApplicationSupportDirectory();
    return File('${dir.path}/$_fileName');
  }

  /// آخر صفحة محفوظة (1 إلى 604)، أو null لو مفيش.
  static Future<int?> load() async {
    try {
      final file = await _file();
      if (!await file.exists()) return null;
      final page = int.tryParse((await file.readAsString()).trim());
      if (page == null || page < 1 || page > 604) return null;
      return page;
    } catch (e) {
      debugPrint('LastReadStore.load failed: $e');
      return null;
    }
  }

  static Future<void> save(int page) async {
    if (page < 1 || page > 604) return;
    try {
      final file = await _file();
      await file.writeAsString('$page', flush: true);
    } catch (e) {
      debugPrint('LastReadStore.save failed: $e');
    }
  }
}

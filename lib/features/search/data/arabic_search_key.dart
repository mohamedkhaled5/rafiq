/// مفتاح البحث بالعربي في Dart خالص، من غير أي نداء للمحرك.
///
/// [ArabicSearchKey.normalize] و [ArabicSearchKey.looseKey] بيرجّعوا نفس البايتات
/// بالظبط اللي [QvpEngine.normalize] و [QvpEngine.looseKey] بيرجّعوها لكل كلمة في
/// المصحف؛ `test/arabic_search_key_test.dart` بيتأكد من ده على 604 صفحة.
///
/// السبب إنهم هنا: بناء فهرس البحث كان بينادي المحرك (FFI) مرتين لكل كلمة، يعني
/// 154,864 نداء لـ 77,432 كلمة، وده اللي كان بيوقّف التطبيق. الحساب ده كله في Dart
/// بقى، فبيتنقل لعزل (isolate) من غير أي تكلفة FFI.
library;

/// مفاتيح البحث بالعربي، نسخة Dart من دوال المحرك.
///
/// * [normalize]: بيشيل العلامات والتشكيل، ويوحّد صور الحروف (أ إ آ ٱ ← ا،
///   ى ئ ← ي، ؤ ← و، ة ← ه)، ويحوّل الأرقام العربية لأرقام إنجليزي، ويحوّل أي
///   مسافة أو سطر جديد لمسافة واحدة، ويقص اللي في الأول والآخر.
/// * [looseKey]: نفس [normalize] وبعدها بيشيل الهمزة المفردة (ء) والألف (ا)،
///   علشان «الرحمان» توصل لـ «الرحمن».
///
/// ملاحظة: [ArabicNorm.plain] مش نفس الحاجة، لأنه بيشيل الألف كلها
/// (ا أ إ آ ٱ) فمش بيرجّع نفس المفتاح.
abstract final class ArabicSearchKey {
  /// علامات وحركات وعلامات تنسيق بتتشال من النص (142 حرف).
  static bool isMark(int u) {
    if (u < 0x0600) {
      // 0x200B..0x200F و 0x2060..0x2064 تحت 0x2065
      if (u < 0x200B) return false;
      if (u <= 0x200F) return true;
      if (u >= 0x2060 && u <= 0x2064) return true;
      return false;
    }
    if (u <= 0x0605) return true; // 0x0600..0x0605
    if (u >= 0x060E && u <= 0x061A) return true;
    if (u == 0x061C) return true;
    if (u == 0x0640) return true; // تطويل
    if (u >= 0x064B && u <= 0x065F) return true; // تشكيل وتنوين
    if (u == 0x0670) return true; // ألف خنجرية
    if (u >= 0x06D6 && u <= 0x06ED) return true; // علامات وقف
    if (u == 0x06FD || u == 0x06FE) return true;
    if (u >= 0x08D3 && u <= 0x08FF) return true;
    if (u >= 0xFBB2 && u <= 0xFBC1) return true;
    if (u == 0xFDFD) return true;
    if (u == 0xFEFF) return true; // BOM
    return false;
  }

  /// المسافات اللي بتتحوّل لمسافة واحدة (24 حرف).
  static bool isSpace(int u) {
    if (u == 0x20 || (u >= 0x09 && u <= 0x0D)) return true;
    if (u == 0x85 || u == 0xA0 || u == 0x1680) return true;
    if (u >= 0x2000 && u <= 0x200A) return true;
    if (u == 0x2028 || u == 0x2029 || u == 0x202F) return true;
    if (u == 0x205F || u == 0x3000) return true;
    return false;
  }

  /// صورة الحرف الموحّدة، أو 0 لو الحرف بيتشال (BOM).
  static int fold(int u) {
    switch (u) {
      case 0x0622: // آ
      case 0x0623: // أ
      case 0x0625: // إ
      case 0x0671: // ٱ
        return 0x0627; // ا
      case 0x0624: // ؤ
        return 0x0648; // و
      case 0x0626: // ئ
        return 0x064A; // ي
      case 0x0629: // ة
        return 0x0647; // ه
      case 0x0649: // ى
        return 0x064A; // ي
      case 0xFEFF:
        return 0;
    }
    if (u >= 0x0660 && u <= 0x0669) return 0x30 + (u - 0x0660);
    if (u >= 0x06F0 && u <= 0x06F9) return 0x30 + (u - 0x06F0);
    return u;
  }

  /// مفتاح البحث العادي: من غير تشكيل، بحروف موحّدة، وبمسافات واحدة.
  static String normalize(String s) {
    final out = StringBuffer();
    var lastSpace = true; // بيقص المسافة اللي في الأول
    for (var i = 0; i < s.length; i++) {
      final u = s.codeUnitAt(i);
      if (isSpace(u)) {
        if (!lastSpace) {
          out.writeCharCode(0x20);
          lastSpace = true;
        }
        continue;
      }
      if (isMark(u)) continue;
      final f = fold(u);
      if (f == 0) continue;
      out.writeCharCode(f);
      lastSpace = false;
    }
    final text = out.toString();
    // المسافة اللي في الآخر بتتشال (مش ممكن يكون فيه أكتر من واحدة بعد الدمج).
    return text.isNotEmpty && text.codeUnitAt(text.length - 1) == 0x20
        ? text.substring(0, text.length - 1)
        : text;
  }

  /// مفتاح البحث الواسع: [normalize] وبعدها شيل الهمزة المفردة والألف.
  ///
  /// الشيل بعد دمج المسافات، فممكن تفضل مسافتين ورا بعض (زي المحرك بالظبط).
  static String looseKey(String s) {
    final normalized = normalize(s);
    final out = StringBuffer();
    for (var i = 0; i < normalized.length; i++) {
      final u = normalized.codeUnitAt(i);
      if (u == 0x0621 || u == 0x0627) continue; // ء ا
      out.writeCharCode(u);
    }
    return out.toString();
  }
}

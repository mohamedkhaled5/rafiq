// تطبيع النص العربي للبحث فقط (بيشيل التشكيل والفروق الإملائية البسيطة).
// النص المعروض للمستخدم بيفضل زي ما هو بالظبط، ومفيش أي تعديل على الآيات.

class NormText {
  const NormText(this.text, this.map);

  /// النص بعد التطبيع.
  final String text;

  /// لكل حرف في [text]، مكانه في النص الأصلي.
  final List<int> map;
}

class ArabicNorm {
  /// تطبيع بدون خريطة (أسرع، للفهرسة).
  static String plain(String s) => full(s).text;

  static NormText full(String s) {
    final out = StringBuffer();
    final map = <int>[];
    var lastSpace = true;
    for (var i = 0; i < s.length; i++) {
      var u = s.codeUnitAt(i);
      if (u == 0x20 || u == 0x0A || u == 0x0D || u == 0x09 || u == 0xA0) {
        if (!lastSpace) {
          out.writeCharCode(0x20);
          map.add(i);
          lastSpace = true;
        }
        continue;
      }
      switch (u) {
        case 0x0623: // أ
        case 0x0625: // إ
        case 0x0622: // آ
        case 0x0671: // ٱ
        case 0x0627: // ا
        case 0x0621: // ء
        case 0x0640: // ـ
          continue;
        case 0x0649: // ى
        case 0x0626: // ئ
          u = 0x064A;
        case 0x0629: // ة
          u = 0x0647;
        case 0x0624: // ؤ
          u = 0x0648;
      }
      if (u >= 0x0621 && u <= 0x064A) {
        out.writeCharCode(u);
        map.add(i);
        lastSpace = false;
      }
    }
    return NormText(out.toString(), map);
  }
}

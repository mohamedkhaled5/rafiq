import 'package:flutter/services.dart';
import 'package:qvp_flutter/qvp_flutter.dart';

/// سورة في المصحف: رقمها واسمها وعدد آياتها وأول صفحة فيها.
class MushafSurahInfo {
  const MushafSurahInfo({
    required this.number,
    required this.name,
    required this.ayahCount,
    required this.page,
    required this.place,
    required this.latin,
    required this.english,
  });

  final int number, ayahCount, page;

  /// الاسم بالعربي من غير كلمة «سُورَة» اللي قبله.
  final String name;

  /// 'makkah' أو 'madinah' أو فاضي.
  final String place;
  final String latin, english;
}

/// فهرس المصحف: السور والأجزاء وحدود الصفحات، من `assets/mushaf/pages/atlas.qva`.
///
/// الملف ده صغير وبيتحلّل مرة واحدة، ومفيهوش أي كلمة من المصحف. الشاشات اللي
/// محتاجة أسماء السور أو أرقام الأجزاء أو حدود الصفحات بتقرا من هنا، فمش
/// بتحمّل 604 ملف كلمات (77,432 كلمة) علشان تعرف اسم سورة.
class MushafAtlas {
  MushafAtlas._(this.surahs, this._juzOf, this._juzStart, this._pageFirst, this._pageLast, this._pagesOfJuz, this._surahsOfPage);

  /// كل السور مرتبة برقمها (114).
  final List<MushafSurahInfo> surahs;

  final Map<int, int> _juzOf; // سورة*1000+آية -> جزء
  final Map<int, (int, int)> _juzStart; // جزء -> (سورة، آية) أول آية فيه
  final Map<int, (int, int)> _pageFirst; // صفحة -> (سورة، آية) أول آية
  final Map<int, (int, int)> _pageLast; // صفحة -> (سورة، آية) آخر آية
  final Map<int, List<int>> _pagesOfJuz; // جزء -> [أول صفحة، آخر صفحة]
  final Map<int, List<MushafSurahInfo>> _surahsOfPage;

  static Future<MushafAtlas>? _loading;

  static Future<MushafAtlas> load() {
    return _loading ??= _load().then<MushafAtlas>(
      (value) => value,
      onError: (Object error, StackTrace stack) {
        // لا نحتفظ بفشل للأبد: النداء اللي بعده بيحاول تاني.
        _loading = null;
        Error.throwWithStackTrace(error, stack);
      },
    );
  }

  /// أول وآخر آية في الصفحة، أو null لو الصفحة مش موجودة.
  (int, int)? firstAyahOfPage(int page) => _pageFirst[page];
  (int, int)? lastAyahOfPage(int page) => _pageLast[page];

  /// رقم الجزء اللي فيه الآية، أو 0 لو مش معروف.
  int juzOf(int surah, int ayah) => _juzOf[surah * 1000 + ayah] ?? 0;

  /// الجزء لكل آية، مفتاحه `سورة * 1000 + آية`.
  Map<int, int> get juzByAyah => Map<int, int>.unmodifiable(_juzOf);

  /// أول آية في الجزء، أو null.
  (int, int)? firstAyahOfJuz(int juz) => _juzStart[juz];

  /// أول وآخر صفحة في الجزء، أو null.
  List<int>? pagesOfJuz(int juz) => _pagesOfJuz[juz];

  /// السور اللي بتظهر في الصفحة، بترتيبها.
  List<MushafSurahInfo> surahsOfPage(int page) => _surahsOfPage[page] ?? const [];

  /// سورة برقمها، أو null.
  MushafSurahInfo? surah(int number) =>
      number >= 1 && number <= surahs.length ? surahs[number - 1] : null;

  /// "سُورَةُ البَقَرَةِ" -> "البَقَرَةِ"، علشان «سورة X» ميقولش «سورة» مرتين.
  static String _plainName(String name) {
    final noMarks = name.replaceAll(
      RegExp('[\u0610-\u061A\u064B-\u065F\u0670\u06D6-\u06ED]'),
      '',
    );
    if (noMarks.startsWith('سورة ')) {
      final space = name.indexOf(' ');
      if (space > 0 && space < name.length - 1) {
        return name.substring(space + 1).trim();
      }
    }
    return name.trim();
  }

  static Future<MushafAtlas> _load() async {
    final data = await rootBundle.load('assets/mushaf/pages/atlas.qva');
    final engine = QvpEngine.open();
    QvpAtlas? atlas;
    try {
      atlas = engine.loadAtlas(
        data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes),
      );
      final raw = atlas.surahs();
      final surahs = <MushafSurahInfo>[
        for (final s in raw)
          MushafSurahInfo(
            number: s.number,
            name: _plainName(s.arabic),
            ayahCount: s.ayahCount,
            page: s.page,
            place: s.place,
            latin: s.latin,
            english: s.english,
          ),
      ]..sort((a, b) => a.number.compareTo(b.number));

      final juzOf = <int, int>{};
      for (final s in raw) {
        for (var a = 1; a <= s.ayahCount; a++) {
          juzOf[s.number * 1000 + a] = atlas.juzOf(s.number, a) ?? 0;
        }
      }

      final first = <int, (int, int)>{};
      final last = <int, (int, int)>{};
      final surahsOfPage = <int, List<MushafSurahInfo>>{};
      for (var page = 1; page <= atlas.pages; page++) {
        final range = atlas.pageRange(page);
        if (range == null) continue;
        first[page] = range.first;
        last[page] = range.last;
        surahsOfPage[page] = [
          for (var n = range.first.$1; n <= range.last.$1; n++)
            if (n >= 1 && n <= surahs.length) surahs[n - 1],
        ];
      }

      final pagesOfJuz = <int, List<int>>{};
      final juzStart = <int, (int, int)>{};
      for (var juz = 1; juz <= 30; juz++) {
        final pages = atlas.pagesOfJuz(juz);
        if (pages != null && pages.length >= 2) pagesOfJuz[juz] = pages;
        final start = atlas.juz(juz);
        if (start != null) juzStart[juz] = (start.surah, start.ayah);
      }

      return MushafAtlas._(surahs, juzOf, juzStart, first, last, pagesOfJuz, surahsOfPage);
    } finally {
      atlas?.dispose();
      engine.dispose();
    }
  }
}

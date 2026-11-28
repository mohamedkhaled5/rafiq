// خريطة المصحف للورد: أرقام الآيات والصفحات من بيانات المصحف اللي في التطبيق
// (OfflineQuranData). بنقرا أرقام بس، ومفيش نص بيتغيّر.

import 'package:rafiq/features/quran/data/offline_quran_data.dart';
import 'package:rafiq/features/quran/domain/entities/quran_entities.dart';
import 'package:rafiq/features/wird/data/wird_models.dart';

class WirdQuran {
  WirdQuran._(this.surahs, this._pageOf, this._firstOfSurah, this._lastOfPage);

  final List<Surah> surahs;
  final List<int> _pageOf; // index = رقم الآية العام (1..6236)
  final List<int> _firstOfSurah; // index = رقم السورة (1..114)
  final List<int> _lastOfPage; // index = رقم الصفحة (1..604)

  static Future<WirdQuran>? _loading;

  static Future<WirdQuran> load() {
    return _loading ??= _load().then<WirdQuran>(
      (v) => v,
      onError: (Object e, StackTrace st) {
        _loading = null;
        Error.throwWithStackTrace(e, st);
      },
    );
  }

  static Future<WirdQuran> _load() async {
    final data = await OfflineQuranData.load();
    final pageOf = List<int>.filled(wirdTotalAyahs + 2, 1);
    final firstOfSurah = List<int>.filled(116, 1);
    final lastOfPage = List<int>.filled(wirdTotalPages + 2, 0);
    var lastSurah = 0;
    for (final a in data.ayahs) {
      if (a.number < 1 || a.number > wirdTotalAyahs) continue;
      pageOf[a.number] = a.page;
      if (a.surahNumber != lastSurah) {
        firstOfSurah[a.surahNumber] = a.number;
        lastSurah = a.surahNumber;
      }
      if (a.page >= 1 && a.page <= wirdTotalPages && a.number > lastOfPage[a.page]) {
        lastOfPage[a.page] = a.number;
      }
    }
    // صفحة مفيهاش بداية آية: ناخد آخر آية من اللي قبلها.
    for (var p = 1; p <= wirdTotalPages; p++) {
      if (lastOfPage[p] == 0) lastOfPage[p] = p == 1 ? 1 : lastOfPage[p - 1];
    }
    return WirdQuran._(data.surahs, pageOf, firstOfSurah, lastOfPage);
  }

  int pageOfAyah(int global) => _pageOf[global.clamp(1, wirdTotalAyahs)];

  /// آخر آية بدأت في الصفحة دي.
  int lastAyahOfPage(int page) => _lastOfPage[page.clamp(1, wirdTotalPages)];

  /// الآية دي هي آخر آية بدأت في صفحتها؟
  bool endsPage(int global) {
    if (global >= wirdTotalAyahs) return true;
    return _pageOf[global + 1] != _pageOf[global];
  }

  int globalOf(int surah, int ayah) => _firstOfSurah[surah.clamp(1, 114)] + ayah - 1;

  Surah surahByNumber(int n) => surahs[(n.clamp(1, 114)) - 1];

  /// (سورة، آية) من الرقم العام.
  (int, int) surahAyahOf(int global) {
    var s = 114;
    for (var i = 1; i <= 114; i++) {
      if (_firstOfSurah[i] > global) {
        s = i - 1;
        break;
      }
    }
    if (s < 1) s = 1;
    return (s, global - _firstOfSurah[s] + 1);
  }

  String labelOf(int global) {
    final (s, a) = surahAyahOf(global);
    return 'سورة ${surahByNumber(s).name} آية $a';
  }
}

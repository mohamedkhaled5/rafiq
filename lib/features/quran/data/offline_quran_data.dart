import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:rafiq/features/quran/data/mushaf_atlas.dart';
import 'package:rafiq/features/quran/data/mushaf_words.dart';
import 'package:rafiq/features/quran/domain/entities/quran_entities.dart';

/// Quran data for the exams, built from the Mushaf files bundled in the app
/// (the 604 words.json files and atlas.qva). No internet needed.
///
/// The ayah text is the same text the Mushaf search shows: the words of the
/// ayah (rasm_uthmani) joined with a space, nothing changed. The surah and
/// ayah boundaries come from the word keys (surah:ayah:word), and the juz of
/// each ayah and the surah names come from the atlas.
class OfflineQuranData {
  OfflineQuranData._(this.surahs, this.ayahs);

  final List<Surah> surahs;

  /// All 6236 ayahs in Mushaf order. [QuranAyah.number] is the global number.
  final List<QuranAyah> ayahs;

  static Future<OfflineQuranData>? _loading;

  static Future<OfflineQuranData> load() {
    return _loading ??= _load().then<OfflineQuranData>(
      (value) => value,
      onError: (Object error, StackTrace stack) {
        // Do not keep a failed load forever: the next call tries again.
        _loading = null;
        Error.throwWithStackTrace(error, stack);
      },
    );
  }

  static Future<OfflineQuranData> _load() async {
    // فهرس المصحف (السور والأجزاء) ملف صغير، وكلمات المصحف بتتحلّل مرة واحدة في
    // عزلة. مش بنلمس فهرس البحث هنا خالص، علشان فتح الفهرس أو الاختبارات أو
    // التحميلات ميبنيش 77,432 كلمة من غير داعي.
    final atlas = await MushafAtlas.load();
    final data = await MushafWordData.load();
    final atlasSurahs = atlas.surahs;

    final surahNames = {for (final s in atlasSurahs) s.number: s.name};

    // Group the words into ayahs (the words are in Mushaf order).
    final ayahs = <QuranAyah>[];
    var global = 0;
    int? lastKey;
    for (final w in data.words) {
      final key = w.surah * 1000 + w.ayah;
      if (key == lastKey) continue; // later words of the same ayah
      lastKey = key;
      global++;
      ayahs.add(QuranAyah(
        number: global,
        numberInSurah: w.ayah,
        surahNumber: w.surah,
        surahName: surahNames[w.surah] ?? '',
        text: data.textOf(w.surah, w.ayah), // the whole ayah, unchanged
        juz: atlas.juzOf(w.surah, w.ayah),
        page: w.page,
        hizbQuarter: 0,
        manzil: 0,
        ruku: 0,
        sajda: false,
      ));
    }

    // Safety check: the bundled data must be the full Quran with the same
    // number of ayahs per surah as the atlas. Otherwise stop with a clear error.
    final counts = <int, int>{};
    for (final a in ayahs) {
      counts[a.surahNumber] = (counts[a.surahNumber] ?? 0) + 1;
    }
    var ok = ayahs.length == 6236 && atlasSurahs.length == 114;
    for (final s in atlasSurahs) {
      if (counts[s.number] != s.ayahCount) ok = false;
    }
    if (!ok) {
      throw StateError('بيانات المصحف المحلية غير مكتملة (${ayahs.length} آية). تأكد من ملفات assets/mushaf/pages.');
    }

    final surahs = [
      for (final s in atlasSurahs)
        Surah(
          number: s.number,
          name: surahNames[s.number] ?? '',
          englishName: s.latin,
          englishNameTranslation: s.english,
          numberOfAyahs: s.ayahCount,
          revelationType: s.place == 'makkah' ? 'Meccan' : (s.place == 'madinah' ? 'Medinan' : ''),
        ),
    ]..sort((a, b) => a.number.compareTo(b.number));
    return OfflineQuranData._(surahs, ayahs);
  }
}

/// The exam screens' Quran calls (surahs, one surah, one juz, a range of
/// surahs, a range of pages), answered from the bundled Mushaf data instead of
/// the internet.
class OfflineExamQuran {
  Future<List<Surah>> getSurahs() async => (await OfflineQuranData.load()).surahs;

  Future<List<QuranAyah>> getSurah(int number) async {
    final data = await OfflineQuranData.load();
    final list = data.ayahs.where((a) => a.surahNumber == number).toList();
    if (list.isEmpty) throw StateError('السورة $number غير موجودة في بيانات المصحف.');
    return list;
  }

  Future<List<QuranAyah>> getJuz(int number) async {
    final data = await OfflineQuranData.load();
    final list = data.ayahs.where((a) => a.juz == number).toList();
    if (list.isEmpty) throw StateError('الجزء $number غير موجود في بيانات المصحف.');
    return list;
  }

  /// كل آيات المصحف بالترتيب. تُستخدم لحساب عدد الآيات في النطاق قبل الإنشاء.
  Future<List<QuranAyah>> getAyahs() async => (await OfflineQuranData.load()).ayahs;

  /// من أول سورة إلى آخر سورة (شاملة الطرفين)، بالترتيب.
  Future<List<QuranAyah>> getSurahRange(int fromSurah, int toSurah) async {
    final data = await OfflineQuranData.load();
    final first = fromSurah <= toSurah ? fromSurah : toSurah;
    final last = fromSurah <= toSurah ? toSurah : fromSurah;
    final list = data.ayahs
        .where((a) => a.surahNumber >= first && a.surahNumber <= last)
        .toList();
    if (list.isEmpty) throw StateError('نطاق السور غير موجود في بيانات المصحف.');
    return list;
  }

  /// آيات الصفحات من صفحة إلى صفحة. الصفحة هنا هي صفحة بداية الآية (نفس
  /// ترقيم المصحف الذي يعرضه التطبيق، 1 إلى 604).
  Future<List<QuranAyah>> getPageRange(int fromPage, int toPage) async {
    final data = await OfflineQuranData.load();
    final first = fromPage <= toPage ? fromPage : toPage;
    final last = fromPage <= toPage ? toPage : fromPage;
    final list = data.ayahs
        .where((a) => a.page >= first && a.page <= last)
        .toList();
    if (list.isEmpty) throw StateError('نطاق الصفحات غير موجود في بيانات المصحف.');
    return list;
  }
}

final examQuranRepositoryProvider = Provider<OfflineExamQuran>((ref) => OfflineExamQuran());

final examSurahsProvider = FutureProvider<List<Surah>>((ref) => ref.watch(examQuranRepositoryProvider).getSurahs());

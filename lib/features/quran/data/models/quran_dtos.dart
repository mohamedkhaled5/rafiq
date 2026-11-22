import 'package:rafiq/features/quran/domain/entities/quran_entities.dart';

class SurahDto {
  static Surah fromJson(Map<String, dynamic> j) => Surah(
    number: (j['number'] as num).toInt(),
    name: j['name'] as String? ?? '',
    englishName: j['englishName'] as String? ?? '',
    englishNameTranslation: j['englishNameTranslation'] as String? ?? '',
    numberOfAyahs: (j['numberOfAyahs'] as num).toInt(),
    revelationType: j['revelationType'] as String? ?? '',
  );
}

class AyahDto {
  /// Some AlQuran Cloud endpoints (notably /surah/{number}/{edition})
  /// omit the nested `surah` object from each ayah. In that case the caller
  /// must provide the parent surah metadata.
  static QuranAyah fromJson(
    Map<String, dynamic> j, {
    int? fallbackSurahNumber,
    String? fallbackSurahName,
  }) {
    final rawSurah = j['surah'];
    final Map<String, dynamic>? surah =
        rawSurah is Map ? Map<String, dynamic>.from(rawSurah) : null;

    final rawSurahNumber = surah?['number'] ?? fallbackSurahNumber;
    if (rawSurahNumber is! num) {
      throw FormatException(
        'بيانات السورة غير موجودة في استجابة الآية '
        '(ayah number: ${j['number']}).',
      );
    }

    final rawAyahNumber = j['number'];
    final rawNumberInSurah = j['numberInSurah'];
    if (rawAyahNumber is! num || rawNumberInSurah is! num) {
      throw FormatException(
        'بيانات رقم الآية غير مكتملة في استجابة AlQuran Cloud.',
      );
    }

    return QuranAyah(
      number: rawAyahNumber.toInt(),
      numberInSurah: rawNumberInSurah.toInt(),
      surahNumber: rawSurahNumber.toInt(),
      surahName: surah?['name'] as String? ?? fallbackSurahName ?? '',
      text: j['text'] as String? ?? '',
      juz: (j['juz'] as num?)?.toInt() ?? 0,
      page: (j['page'] as num?)?.toInt() ?? 0,
      hizbQuarter: (j['hizbQuarter'] as num?)?.toInt() ?? 0,
      manzil: (j['manzil'] as num?)?.toInt() ?? 0,
      ruku: (j['ruku'] as num?)?.toInt() ?? 0,
      sajda: j['sajda'] == true || j['sajda'] is Map,
    );
  }
}

class EditionDto {
  static QuranEdition fromJson(Map<String, dynamic> j) => QuranEdition(
    identifier: j['identifier'] as String? ?? '',
    name: j['name'] as String? ?? '',
    englishName: j['englishName'] as String? ?? '',
    language: j['language'] as String? ?? '',
    format: j['format'] as String? ?? '',
    type: j['type'] as String? ?? '',
    direction: j['direction'] as String? ?? 'ltr',
  );
}

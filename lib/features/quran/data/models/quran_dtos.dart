import 'package:rafiq/features/quran/domain/entities/quran_entities.dart';

class SurahDto {
  static Surah fromJson(Map<String, dynamic> j) => Surah(
    number: (j['number'] as num).toInt(), name: j['name'] as String? ?? '',
    englishName: j['englishName'] as String? ?? '',
    englishNameTranslation: j['englishNameTranslation'] as String? ?? '',
    numberOfAyahs: (j['numberOfAyahs'] as num).toInt(),
    revelationType: j['revelationType'] as String? ?? '',
  );
}

class AyahDto {
  static QuranAyah fromJson(Map<String, dynamic> j) {
    final surah = Map<String, dynamic>.from(j['surah'] as Map);
    return QuranAyah(
      number: (j['number'] as num).toInt(),
      numberInSurah: (j['numberInSurah'] as num).toInt(),
      surahNumber: (surah['number'] as num).toInt(),
      surahName: surah['name'] as String? ?? '',
      text: j['text'] as String? ?? '',
      juz: (j['juz'] as num?)?.toInt() ?? 0,
      page: (j['page'] as num?)?.toInt() ?? 0,
      hizbQuarter: (j['hizbQuarter'] as num?)?.toInt() ?? 0,
      manzil: (j['manzil'] as num?)?.toInt() ?? 0,
      ruku: (j['ruku'] as num?)?.toInt() ?? 0,
      sajda: j['sajda'] == true || (j['sajda'] is Map),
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

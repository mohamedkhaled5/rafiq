class Surah {
  const Surah({required this.number, required this.name, required this.englishName,
    required this.englishNameTranslation, required this.numberOfAyahs, required this.revelationType});
  final int number;
  final String name, englishName, englishNameTranslation, revelationType;
  final int numberOfAyahs;
}

class QuranAyah {
  const QuranAyah({required this.number, required this.numberInSurah,
    required this.surahNumber, required this.surahName, required this.text,
    required this.juz, required this.page, required this.hizbQuarter,
    required this.manzil, required this.ruku, required this.sajda});
  final int number; // Global Quran ayah number.
  final int numberInSurah;
  final int surahNumber;
  final String surahName;
  final String text; // Display this string unchanged.
  final int juz, page, hizbQuarter, manzil, ruku;
  final bool sajda;
}

class QuranEdition {
  const QuranEdition({required this.identifier, required this.name,
    required this.englishName, required this.language, required this.format,
    required this.type, required this.direction});
  final String identifier, name, englishName, language, format, type, direction;
}

class QuranSearchResult {
  const QuranSearchResult({required this.count, required this.matches});
  final int count;
  final List<QuranAyah> matches;
}

import 'package:rafiq/features/quran/domain/entities/quran_entities.dart';

class QuranIntegrity {
  static const expectedSurahs = 114;
  static const expectedAyahs = 6236;

  static void validateSurahs(List<Surah> surahs) {
    if (surahs.length != expectedSurahs) {
      throw FormatException('Expected $expectedSurahs surahs; received ${surahs.length}');
    }
    final numbers = surahs.map((s) => s.number).toSet();
    if (numbers.length != expectedSurahs || !numbers.contains(1) || !numbers.contains(114)) {
      throw const FormatException('Surah numbering is incomplete or duplicated');
    }
  }

  static void validateGlobalAyahNumbers(List<QuranAyah> ayahs) {
    final numbers = ayahs.map((a) => a.number).toList()..sort();
    if (numbers.toSet().length != numbers.length) {
      throw const FormatException('Duplicate global ayah number detected');
    }
    for (var i = 1; i < numbers.length; i++) {
      if (numbers[i] != numbers[i - 1] + 1) {
        throw const FormatException('Global ayah sequence has a gap');
      }
    }
  }
}

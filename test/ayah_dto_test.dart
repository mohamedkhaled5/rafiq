import 'package:flutter_test/flutter_test.dart';
import 'package:rafiq/features/quran/data/models/quran_dtos.dart';

void main() {
  group('AyahDto', () {
    test('parses a surah endpoint ayah without nested surah object', () {
      final ayah = AyahDto.fromJson(
        {
          'number': 1,
          'text': 'بِسْمِ اللَّهِ الرَّحْمَٰنِ الرَّحِيمِ',
          'numberInSurah': 1,
          'juz': 1,
          'manzil': 1,
          'page': 1,
          'ruku': 1,
          'hizbQuarter': 1,
          'sajda': false,
        },
        fallbackSurahNumber: 1,
        fallbackSurahName: 'سُورَةُ الْفَاتِحَةِ',
      );

      expect(ayah.surahNumber, 1);
      expect(ayah.surahName, 'سُورَةُ الْفَاتِحَةِ');
      expect(ayah.numberInSurah, 1);
      expect(ayah.text, 'بِسْمِ اللَّهِ الرَّحْمَٰنِ الرَّحِيمِ');
    });

    test('uses nested surah metadata when it exists', () {
      final ayah = AyahDto.fromJson({
        'number': 8,
        'numberInSurah': 2,
        'text': 'نَصٌّ',
        'surah': {'number': 2, 'name': 'البقرة'},
      });

      expect(ayah.surahNumber, 2);
      expect(ayah.surahName, 'البقرة');
    });
  });
}

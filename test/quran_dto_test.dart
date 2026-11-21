import 'package:flutter_test/flutter_test.dart';
import 'package:rafiq/features/quran/data/models/quran_dtos.dart';

void main() {
  test('parses global and in-surah ayah numbers separately', () {
    final ayah = AyahDto.fromJson({
      'number': 262, 'numberInSurah': 255, 'text': 'آية',
      'surah': {'number': 2, 'name': 'البقرة'},
      'juz': 3, 'page': 42, 'hizbQuarter': 5, 'manzil': 1, 'ruku': 34,
      'sajda': false,
    });
    expect(ayah.number, 262);
    expect(ayah.numberInSurah, 255);
    expect(ayah.surahNumber, 2);
  });
}

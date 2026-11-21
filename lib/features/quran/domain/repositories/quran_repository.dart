import 'package:rafiq/features/quran/domain/entities/quran_entities.dart';

abstract interface class QuranRepository {
  Future<List<Surah>> getSurahs();
  Future<List<QuranAyah>> getSurah(int number, {String edition = 'quran-uthmani'});
  Future<List<QuranAyah>> getPage(int number, {String edition = 'quran-uthmani'});
  Future<List<QuranAyah>> getJuz(int number, {String edition = 'quran-uthmani'});
  Future<QuranAyah> getAyah(int globalNumber, {String edition = 'quran-uthmani'});
  Future<List<QuranEdition>> getEditions({String? format, String? language, String? type});
  Future<QuranSearchResult> search(
    String word, {
    String surah = 'all',
    String languageOrEdition = 'ar',
  });
  Future<QuranAyah> getRandomAyah({String? edition});
}

class AlQuranEndpoints {
  static const surahs = '/surah';
  static const editions = '/edition';
  static const meta = '/meta';
  static const randomAyah = '/ayah/random';
  static const quran = '/quran';

  static String surah(int n, [String? edition]) => '/surah/$n${edition == null ? '' : '/$edition'}';
  static String surahEditions(int n, List<String> ids) => '/surah/$n/editions/${ids.join(',')}';
  static String ayah(int n, [String? edition]) => '/ayah/$n${edition == null ? '' : '/$edition'}';
  static String ayahEditions(int n, List<String> ids) => '/ayah/$n/editions/${ids.join(',')}';
  static String page(int n, [String? edition]) => '/page/$n${edition == null ? '' : '/$edition'}';
  static String juz(int n, [String? edition]) => '/juz/$n${edition == null ? '' : '/$edition'}';
  static String hizbQuarter(int n, [String? edition]) => '/hizbQuarter/$n${edition == null ? '' : '/$edition'}';
  static String manzil(int n, [String? edition]) => '/manzil/$n${edition == null ? '' : '/$edition'}';
  static String ruku(int n, [String? edition]) => '/ruku/$n${edition == null ? '' : '/$edition'}';
  static String sajda([String? edition]) => '/sajda${edition == null ? '' : '/$edition'}';
  static String editionsByType(String type) => '/edition/type/${Uri.encodeComponent(type)}';
  static String editionsByFormat(String format) => '/edition/format/${Uri.encodeComponent(format)}';
  static String editionsByLanguage(String language) => '/edition/language/${Uri.encodeComponent(language)}';

  // Search's final segment accepts a language code or an edition identifier.
  // Encode the word as a path segment; do not alter Quran text returned by the API.
  static String search(String word, {String surah = 'all', String languageOrEdition = 'ar'}) =>
      '/search/${Uri.encodeComponent(word)}/$surah/${Uri.encodeComponent(languageOrEdition)}';
  static String quranEdition(String edition) => '/quran/${Uri.encodeComponent(edition)}';
}

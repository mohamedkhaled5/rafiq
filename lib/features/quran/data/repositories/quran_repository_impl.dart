import 'package:rafiq/features/quran/domain/entities/quran_entities.dart';
import 'package:rafiq/features/quran/domain/repositories/quran_repository.dart';
import 'package:rafiq/features/quran/data/models/quran_dtos.dart';
import 'package:rafiq/features/quran/data/remote/alquran_cloud/alquran_cloud_client.dart';
import 'package:rafiq/features/quran/data/remote/alquran_cloud/alquran_endpoints.dart';

class QuranRepositoryImpl implements QuranRepository {
  QuranRepositoryImpl(this.api);
  final AlQuranCloudClient api;

  @override
  Future<List<Surah>> getSurahs() async {
    final list = await api.data(AlQuranEndpoints.surahs) as List;
    return list.map((e) => SurahDto.fromJson(Map<String, dynamic>.from(e as Map))).toList();
  }

  List<QuranAyah> _ayahs(dynamic data) {
    final raw = data is Map ? data['ayahs'] : data;
    if (raw is! List) throw const FormatException('Ayah list missing from API response');
    return raw.map((e) => AyahDto.fromJson(Map<String, dynamic>.from(e as Map))).toList();
  }

  @override
  Future<List<QuranAyah>> getSurah(int number, {String edition = 'quran-uthmani'}) async =>
      _ayahs(await api.data(AlQuranEndpoints.surah(number, edition)));

  @override
  Future<List<QuranAyah>> getPage(int number, {String edition = 'quran-uthmani'}) async =>
      _ayahs(await api.data(AlQuranEndpoints.page(number, edition)));

  @override
  Future<List<QuranAyah>> getJuz(int number, {String edition = 'quran-uthmani'}) async =>
      _ayahs(await api.data(AlQuranEndpoints.juz(number, edition)));

  @override
  Future<QuranAyah> getAyah(int globalNumber, {String edition = 'quran-uthmani'}) async =>
      AyahDto.fromJson(Map<String, dynamic>.from(await api.data(AlQuranEndpoints.ayah(globalNumber, edition)) as Map));

  @override
  Future<List<QuranEdition>> getEditions({String? format, String? language, String? type}) async {
    final path = format != null ? AlQuranEndpoints.editionsByFormat(format)
      : language != null ? AlQuranEndpoints.editionsByLanguage(language)
      : type != null ? AlQuranEndpoints.editionsByType(type) : AlQuranEndpoints.editions;
    final list = await api.data(path) as List;
    return list.map((e) => EditionDto.fromJson(Map<String, dynamic>.from(e as Map))).toList();
  }

  @override
  Future<QuranSearchResult> search(String word, {String surah = 'all', String languageOrEdition = 'ar'}) async {
    final data = Map<String, dynamic>.from(await api.data(
      AlQuranEndpoints.search(word, surah: surah, languageOrEdition: languageOrEdition)) as Map);
    final matches = (data['matches'] as List)
      .map((e) => AyahDto.fromJson(Map<String, dynamic>.from(e as Map))).toList();
    return QuranSearchResult(count: (data['count'] as num).toInt(), matches: matches);
  }

  @override
  Future<QuranAyah> getRandomAyah({String? edition}) async {
    final path = edition == null ? AlQuranEndpoints.randomAyah : '${AlQuranEndpoints.randomAyah}/$edition';
    return AyahDto.fromJson(Map<String, dynamic>.from(await api.data(path) as Map));
  }
}

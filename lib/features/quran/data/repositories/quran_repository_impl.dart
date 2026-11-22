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
    final list = await api.data(AlQuranEndpoints.surahs);
    if (list is! List) {
      throw const FormatException('قائمة السور غير موجودة في استجابة API.');
    }
    return list
        .map((e) => SurahDto.fromJson(Map<String, dynamic>.from(e as Map)))
        .toList();
  }

  List<QuranAyah> _ayahs(
    dynamic data, {
    int? fallbackSurahNumber,
    String? fallbackSurahName,
  }) {
    final dynamic raw;
    int? parentNumber = fallbackSurahNumber;
    String? parentName = fallbackSurahName;

    if (data is Map) {
      raw = data['ayahs'];
      final apiSurahNumber = data['number'];
      if (apiSurahNumber is num) {
        parentNumber ??= apiSurahNumber.toInt();
      }
      final apiSurahName = data['name'];
      if (apiSurahName is String && apiSurahName.isNotEmpty) {
        parentName ??= apiSurahName;
      }
    } else {
      raw = data;
    }

    if (raw is! List) {
      throw const FormatException(
        'قائمة الآيات غير موجودة في استجابة AlQuran Cloud.',
      );
    }

    return raw.map((item) {
      if (item is! Map) {
        throw const FormatException('عنصر الآية ليس كائن JSON صالحًا.');
      }
      return AyahDto.fromJson(
        Map<String, dynamic>.from(item),
        fallbackSurahNumber: parentNumber,
        fallbackSurahName: parentName,
      );
    }).toList();
  }

  @override
  Future<List<QuranAyah>> getSurah(
    int number, {
    String edition = 'quran-uthmani',
  }) async {
    final data = await api.data(AlQuranEndpoints.surah(number, edition));
    return _ayahs(
      data,
      fallbackSurahNumber: number,
    );
  }

  @override
  Future<List<QuranAyah>> getPage(
    int number, {
    String edition = 'quran-uthmani',
  }) async =>
      _ayahs(await api.data(AlQuranEndpoints.page(number, edition)));

  @override
  Future<List<QuranAyah>> getJuz(
    int number, {
    String edition = 'quran-uthmani',
  }) async =>
      _ayahs(await api.data(AlQuranEndpoints.juz(number, edition)));

  @override
  Future<QuranAyah> getAyah(
    int globalNumber, {
    String edition = 'quran-uthmani',
  }) async {
    final data = await api.data(
      AlQuranEndpoints.ayah(globalNumber, edition),
    );
    if (data is! Map) {
      throw const FormatException('بيانات الآية غير موجودة في استجابة API.');
    }
    return AyahDto.fromJson(Map<String, dynamic>.from(data));
  }

  @override
  Future<List<QuranEdition>> getEditions({
    String? format,
    String? language,
    String? type,
  }) async {
    final path = format != null
        ? AlQuranEndpoints.editionsByFormat(format)
        : language != null
            ? AlQuranEndpoints.editionsByLanguage(language)
            : type != null
                ? AlQuranEndpoints.editionsByType(type)
                : AlQuranEndpoints.editions;

    final list = await api.data(path);
    if (list is! List) {
      throw const FormatException('قائمة الإصدارات غير موجودة في استجابة API.');
    }
    return list
        .map((e) => EditionDto.fromJson(Map<String, dynamic>.from(e as Map)))
        .toList();
  }

  @override
  Future<QuranSearchResult> search(
    String word, {
    String surah = 'all',
    String languageOrEdition = 'ar',
  }) async {
    final data = await api.data(
      AlQuranEndpoints.search(
        word,
        surah: surah,
        languageOrEdition: languageOrEdition,
      ),
    );
    if (data is! Map || data['matches'] is! List || data['count'] is! num) {
      throw const FormatException('استجابة البحث غير مكتملة.');
    }

    final matches = (data['matches'] as List)
        .map((e) => AyahDto.fromJson(Map<String, dynamic>.from(e as Map)))
        .toList();

    return QuranSearchResult(
      count: (data['count'] as num).toInt(),
      matches: matches,
    );
  }

  @override
  Future<QuranAyah> getRandomAyah({String? edition}) async {
    final path = edition == null
        ? AlQuranEndpoints.randomAyah
        : '${AlQuranEndpoints.randomAyah}/$edition';
    final data = await api.data(path);
    if (data is! Map) {
      throw const FormatException('بيانات الآية العشوائية غير موجودة.');
    }
    return AyahDto.fromJson(Map<String, dynamic>.from(data));
  }
}

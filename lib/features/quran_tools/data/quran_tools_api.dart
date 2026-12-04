// عميل الـ API بتاع «مصحف سورة» (مركز تفسير للدراسات القرآنية).
// بيرجع نص المحتوى لكل آية، والتقسيم لكلمات بيحصل بعد كده في التطبيق نفسه.
// العنوان في مكان واحد تحت: لو غيّروه، بنغيّر السطر ده وبس.

import 'package:dio/dio.dart';

class QuranToolsApi {
  QuranToolsApi._();

  static final QuranToolsApi instance = QuranToolsApi._();

  static const String baseUrl = 'https://dev.surahapp.com/api/v1';

  final Dio _dio = Dio(
    BaseOptions(
      baseUrl: baseUrl,
      connectTimeout: const Duration(seconds: 8),
      receiveTimeout: const Duration(seconds: 40),
    ),
  );

  /// إعراب سورة كاملة: المفتاح رقم الآية، والقيمة نص الإعراب بتاعها.
  /// سطر لكل كلمة، والكلمة في أول السطر بين نجمتين.
  Future<Map<int, String>> fetchIerabSura(int sura) =>
      _fetchAyaSura('eerab-word-aya', sura);

  /// شرح التجويد لسورة كاملة: المفتاح رقم الآية، والقيمة فقرة الشرح.
  Future<Map<int, String>> fetchTajweedSura(int sura) =>
      _fetchAyaSura('tajweed-aya', sura);

  Future<Map<int, String>> _fetchAyaSura(String slug, int sura) async {
    final count = suraAyahCounts[sura - 1];
    final res = await _dio.get<dynamic>('/aya/$slug/$sura/1/$count');
    final data = res.data;
    if (data is! List) return <int, String>{};
    final out = <int, String>{};
    for (final item in data) {
      if (item is! Map) continue;
      final aya = item['aya_number'];
      final content = item['content'];
      if (aya is int && content is String && content.trim().isNotEmpty) {
        out[aya] = content;
      }
    }
    return out;
  }

  /// قراءات آية واحدة على مستوى الكلمة: المفتاح رقم الكلمة في الآية.
  Future<Map<int, String>> fetchQiraatAyah(int sura, int ayah) async {
    final res = await _dio.get<dynamic>('/word/word-qeraat/$sura/$ayah/1/300');
    final data = res.data;
    if (data is! List) return <int, String>{};
    final out = <int, String>{};
    for (final item in data) {
      if (item is! Map) continue;
      final word = item['word_number'];
      final content = item['content'];
      if (word is int && content is String && content.trim().isNotEmpty) {
        out[word] = content;
      }
    }
    return out;
  }
}

/// سطر من سطور الإعراب: الكلمة ونص إعرابها.
class IerabLine {
  IerabLine(this.word, this.text);
  final String word;
  String text;
}

/// يحوّل نص إعراب الآية لقايمة سطور، كل سطر لكلمة، بنفس ترتيب الكلمات.
/// السطر اللي مش بادئ بنجمة بيتحسب امتداد للسطر اللي قبله، فالترتيب مابيتلخبطش.
List<IerabLine> parseIerab(String content) {
  final lines = <IerabLine>[];
  for (final raw in content.replaceAll('\r\n', '\n').split('\n')) {
    final line = raw.trim();
    if (line.isEmpty) continue;
    if (line.startsWith('*')) {
      final end = line.indexOf('*', 1);
      if (end > 1) {
        lines.add(
          IerabLine(line.substring(1, end).trim(), line.substring(end + 1).trim()),
        );
        continue;
      }
    }
    if (lines.isEmpty) {
      lines.add(IerabLine('', line));
    } else {
      lines.last.text = '${lines.last.text}\n$line'.trim();
    }
  }
  return lines;
}

/// عدد آيات كل سورة، من 1 لـ 114.
const List<int> suraAyahCounts = [
  7, 286, 200, 176, 120, 165, 206, 75, 129, 109, 123, 111, 43, 52, 99, 128,
  111, 110, 98, 135, 112, 78, 118, 64, 77, 227, 93, 88, 69, 60, 34, 30, 73,
  54, 45, 83, 182, 88, 75, 85, 54, 53, 89, 59, 37, 35, 38, 29, 18, 45, 60,
  49, 62, 55, 78, 96, 29, 22, 24, 13, 14, 11, 11, 18, 12, 12, 30, 52, 52,
  44, 28, 28, 20, 56, 40, 31, 50, 40, 46, 42, 29, 19, 36, 25, 22, 17, 19,
  26, 30, 20, 15, 21, 11, 8, 8, 19, 5, 8, 8, 11, 11, 8, 3, 9, 5, 4, 7, 3,
  6, 3, 5, 4, 5, 6,
];

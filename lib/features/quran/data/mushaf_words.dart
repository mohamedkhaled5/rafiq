import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// كلمة واحدة من المصحف: مكانها ونصّها زي ما هي مطبوعة.
class MushafWord {
  const MushafWord({
    required this.page,
    required this.surah,
    required this.ayah,
    required this.wordNumber,
    required this.text,
    required this.searchForm,
  });

  final int page, surah, ayah, wordNumber;

  /// الكلمة بخط المصحف (rasm_uthmani)، بالتشكيل.
  final String text;

  /// الصورة اللي البحث بيدوّر بيها (form اسمه search)، أو [text] لو مش موجودة.
  final String searchForm;
}

/// كلمات المصحف كلها (77,432 كلمة في 604 صفحة) ونص كل آية.
///
/// دي الطبقة اللي تحت فهرس البحث: بتحلّل ملفات الصفحات مرة واحدة في عزلة
/// (isolate) وبتخزّن الكلمات والنصوص بس، من غير أي مفتاح بحث ومن غير أي نداء
/// للمحرك. الشاشات اللي محتاجة نص آية (الفهرس، التحميلات، الاختبارات، القارئ،
/// معاني الكلمات) بتقرا من هنا، فمش بتدفع تمن فهرس البحث.
///
/// النصوص بتتخزّن مرة واحدة لكل صورة متكررة (intern)، لأن نفس الكلمة بتتكرر
/// آلاف المرات في المصحف.
class MushafWordData {
  MushafWordData._(this.words, this.ayahText);

  /// كل كلمات المصحف بترتيب القراءة.
  final List<MushafWord> words;

  /// نص الآية كامل (كلماتها بمسافة بينها)، مفتاحه `سورة * 1000 + آية`.
  final Map<int, String> ayahText;

  /// عدد صفحات المصحف.
  static const int pageCount = 604;

  /// عدد الصفحات في كل مهمة للعزلة. 604 صفحة على 31 مهمة: النسبة بتتحرك
  /// والشاشة مش بتتجمّد.
  static const int _pagesPerJob = 20;

  static Future<MushafWordData>? _loading;

  /// نسبة التجهيز (0 لـ 1) لما يكون فيه تحميل شغال.
  static final ValueNotifier<double?> buildingProgress =
      ValueNotifier<double?>(null);

  /// بتحمّل الكلمات مرة واحدة وتفضل محفوظة. [onProgress] بتتنادى بعد كل مهمة.
  static Future<MushafWordData> load({void Function(double progress)? onProgress}) {
    return _loading ??= _load(onProgress).then<MushafWordData>(
      (value) => value,
      onError: (Object error, StackTrace stack) {
        // لا نحتفظ بفشل للأبد: النداء اللي بعده بيحاول تاني.
        _loading = null;
        Error.throwWithStackTrace(error, stack);
      },
    );
  }

  /// نص الآية، أو فاضي لو مش موجودة.
  String textOf(int surah, int ayah) => ayahText[surah * 1000 + ayah] ?? '';

  static Future<String> _readPage(int page) =>
      rootBundle.loadString('assets/mushaf/pages/${page.toString().padLeft(3, '0')}.words.json');

  static Future<MushafWordData> _load(void Function(double progress)? onProgress) async {
    final interned = <String, String>{};
    String intern(String s) => interned.putIfAbsent(s, () => s);

    final words = <MushafWord>[];
    final ayahWords = <int, List<MushafWord>>{};
    buildingProgress.value = 0;
    try {
      for (var start = 1; start <= pageCount; start += _pagesPerJob) {
        final end = math.min(start + _pagesPerJob - 1, pageCount);
        final raws = await Future.wait([
          for (var page = start; page <= end; page++) _readPage(page),
        ]);
        final chunk = await compute(_parsePages, _PagesJob(start, raws));
        for (final w in chunk) {
          final word = MushafWord(
            page: w.page,
            surah: w.surah,
            ayah: w.ayah,
            wordNumber: w.wordNumber,
            text: intern(w.text),
            searchForm: intern(w.searchForm),
          );
          words.add(word);
          (ayahWords[word.surah * 1000 + word.ayah] ??= <MushafWord>[]).add(word);
        }
        onProgress?.call(end / pageCount);
        buildingProgress.value = end / pageCount;
      }

      final ayahText = <int, String>{};
      for (final entry in ayahWords.entries) {
        final list = entry.value..sort((a, b) => a.wordNumber.compareTo(b.wordNumber));
        ayahText[entry.key] = list.map((w) => w.text).join(' ');
      }
      return MushafWordData._(List<MushafWord>.unmodifiable(words), ayahText);
    } finally {
      buildingProgress.value = null;
    }
  }
}

/// صفحات خام بتتبعت للعزلة.
class _PagesJob {
  const _PagesJob(this.startPage, this.raws);
  final int startPage;
  final List<String> raws;
}

/// تحليل صفحات في عزلة: JSON بس، من غير أي حساب مفاتيح.
List<MushafWord> _parsePages(_PagesJob job) {
  final words = <MushafWord>[];
  for (var i = 0; i < job.raws.length; i++) {
    final page = job.startPage + i;
    final json = jsonDecode(job.raws[i]) as Map<String, dynamic>;
    for (final entry in json.entries) {
      final parts = entry.key.split(':').map(int.parse).toList();
      final forms = entry.value as Map;
      final text = (forms['rasm_uthmani'] ?? '').toString();
      final search = (forms['search'] ?? text).toString();
      words.add(MushafWord(
        page: page,
        surah: parts[0],
        ayah: parts[1],
        wordNumber: parts[2],
        text: text,
        searchForm: search,
      ));
    }
  }
  return words;
}

import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:rafiq/features/quran/data/mushaf_words.dart';
import 'package:rafiq/features/search/data/arabic_search_key.dart';

class MushafSearchHit {
  const MushafSearchHit({required this.page, required this.surah, required this.ayah, required this.word, required this.wordNumber, required this.text, this.isLooseMatch = false, this.normalizedWord = '', this.looseWord = '', this.matchLength = 1});
  final int page, surah, ayah, wordNumber;

  /// How many consecutive words matched (more than 1 for a multi-word search).
  final int matchLength;
  final bool isLooseMatch;
  final String normalizedWord, looseWord;
  final String word, text;
  String get key => '$surah:$ayah:$wordNumber';
}

/// إحصاء البحث: كل المواضع المطابقة، والآيات والسور اللي فيها نتيجة.
class MushafSearchStats {
  const MushafSearchStats({required this.totalMatches, required this.ayahs, required this.surahs});

  /// كل المواضع المطابقة بالتكرار: لو الكلمة اتكررت مرتين في آية واحدة بتتحسب مرتين.
  final int totalMatches;

  /// عدد الآيات المختلفة اللي فيها نتيجة، من غير تكرار.
  final int ayahs;

  /// عدد السور المختلفة اللي فيها نتائج، من غير تكرار.
  final int surahs;
}

/// نتيجة البحث: صف واحد لكل آية (زي ما الشاشة بتعرض) ومعاها الإحصاء الكامل.
class MushafSearchResult {
  const MushafSearchResult({required this.hits, required this.stats});

  static const empty = MushafSearchResult(
    hits: <MushafSearchHit>[],
    stats: MushafSearchStats(totalMatches: 0, ayahs: 0, surahs: 0),
  );

  final List<MushafSearchHit> hits;
  final MushafSearchStats stats;
}

/// فهرس البحث: كل كلمة في المصحف ومعاها مفتاحها العادي والواسع.
///
/// بيتحضّر على مرحلتين، والاتنين برّه الخيط اللي بيرسم الشاشة:
/// 1. كلمات المصحف ونصوص الآيات، من [MushafWordData] (تحليل JSON في عزلة).
/// 2. مفاتيح البحث، بحساب Dart خالص ([ArabicSearchKey]) في عزلة كمان.
///
/// قبل كده كان بيتبني على الخيط الرئيسي وبيعمل 154,864 نداء FFI (اتنين لكل
/// كلمة)، فالتطبيق كان بيقف ثواني أول ما حد يفتح البحث.
class MushafSearchIndex {
  MushafSearchIndex._(this._hits);
  final List<MushafSearchHit> _hits;
  static Future<MushafSearchIndex>? _loading;

  /// نسبة تجهيز الفهرس (0 لـ 1)، أو null لما يكون جاهز.
  /// شاشة البحث بتقرأ منه علشان تعرض دايرة بالنسبة بدل شريط فاضي.
  static final ValueNotifier<double?> buildingProgress =
      ValueNotifier<double?>(null);

  /// كل كلمات المصحف بترتيب القراءة (بتستخدمها شاشة المتشابهات).
  List<MushafSearchHit> get allWords => _hits;

  /// عدد الكلمات اللي في كل مهمة للعزلة لما بنحسب المفاتيح.
  static const int _wordsPerKeyJob = 8000;

  static Future<MushafSearchIndex> load() => _loading ??= _load();

  static Future<MushafSearchIndex> _load() async {
    buildingProgress.value = 0;
    try {
      // المرحلة 1: الكلمات ونصوص الآيات (نصيبها 50% من النسبة).
      final data = await MushafWordData.load(
        onProgress: (p) => buildingProgress.value = p * 0.5,
      );

      // المرحلة 2: مفاتيح البحث، كلها في Dart وجوّه عزل.
      final keys = await _buildKeys(
        data.words,
        (p) => buildingProgress.value = 0.5 + p * 0.5,
      );

      // نفس صورة الكلمة بتتكرر آلاف المرات، فبنحتفظ بنسخة واحدة من كل نص.
      final interned = <String, String>{};
      String intern(String s) => interned.putIfAbsent(s, () => s);

      final hits = List<MushafSearchHit>.generate(data.words.length, (i) {
        final w = data.words[i];
        return MushafSearchHit(
          page: w.page,
          surah: w.surah,
          ayah: w.ayah,
          word: w.searchForm,
          wordNumber: w.wordNumber,
          text: data.textOf(w.surah, w.ayah),
          normalizedWord: intern(keys[i * 2]),
          looseWord: intern(keys[i * 2 + 1]),
        );
      }, growable: false);
      return MushafSearchIndex._(hits);
    } finally {
      buildingProgress.value = null;
    }
  }

  /// بيحسب المفتاحين لكل كلمة في عزلة، جزء جزء، ويرجّعهم متبادلين:
  /// [عادي0, واسع0, عادي1, واسع1, ...].
  static Future<List<String>> _buildKeys(
    List<MushafWord> words,
    void Function(double progress) onProgress,
  ) async {
    final out = <String>[];
    for (var start = 0; start < words.length; start += _wordsPerKeyJob) {
      final end = math.min(start + _wordsPerKeyJob, words.length);
      out.addAll(await compute(_keysForWords, words.sublist(start, end)));
      onProgress(end / words.length);
    }
    return out;
  }

  MushafSearchResult _searchSingle(String token, {required bool loose, required int limit}) {
    final hits = <MushafSearchHit>[];
    final ayahKeys = <int>{};
    final surahNumbers = <int>{};
    var total = 0;
    for (final hit in _hits) {
      final word = loose ? hit.looseWord : hit.normalizedWord;
      if (!word.contains(token)) continue;
      total++;
      if (!ayahKeys.add(hit.surah * 1000 + hit.ayah)) continue;
      surahNumbers.add(hit.surah);
      if (hits.length >= limit) continue;
      hits.add(loose
          ? MushafSearchHit(page: hit.page, surah: hit.surah, ayah: hit.ayah, word: hit.word, wordNumber: hit.wordNumber, text: hit.text, isLooseMatch: true, normalizedWord: hit.normalizedWord, looseWord: hit.looseWord)
          : hit);
    }
    return MushafSearchResult(hits: hits, stats: MushafSearchStats(totalMatches: total, ayahs: ayahKeys.length, surahs: surahNumbers.length));
  }

  MushafSearchResult _searchPhrase(List<String> tokens, {required bool loose, required int limit}) {
    final hits = <MushafSearchHit>[];
    final ayahKeys = <int>{};
    final surahNumbers = <int>{};
    var total = 0;
    var start = 0;
    while (start < _hits.length) {
      // _hits are in Mushaf order, so the words of one ayah are next to each other.
      var end = start + 1;
      final first = _hits[start];
      while (end < _hits.length && _hits[end].surah == first.surah && _hits[end].ayah == first.ayah) {
        end++;
      }
      for (var i = start; i + tokens.length <= end; i++) {
        var ok = true;
        for (var t = 0; t < tokens.length; t++) {
          final w = loose ? _hits[i + t].looseWord : _hits[i + t].normalizedWord;
          if (!w.contains(tokens[t])) {
            ok = false;
            break;
          }
        }
        if (!ok) continue;
        total++;
        if (!ayahKeys.add(first.surah * 1000 + first.ayah)) continue;
        surahNumbers.add(first.surah);
        if (hits.length >= limit) continue;
        final h = _hits[i];
        hits.add(MushafSearchHit(page: h.page, surah: h.surah, ayah: h.ayah, word: h.word, wordNumber: h.wordNumber, text: h.text, isLooseMatch: loose, normalizedWord: h.normalizedWord, looseWord: h.looseWord, matchLength: tokens.length));
      }
      start = end;
    }
    return MushafSearchResult(hits: hits, stats: MushafSearchStats(totalMatches: total, ayahs: ayahKeys.length, surahs: surahNumbers.length));
  }

  /// بحث بيرجّع صف واحد لكل آية ومعاه إحصاء كامل لكل المواضع والآيات والسور.
  MushafSearchResult searchWithStats(String query, {int limit = 10000}) {
    // Several words: find them one after the other inside the same ayah.
    final words = query.trim().split(RegExp(r'\s+')).where((w) => w.isNotEmpty).toList();
    if (words.length > 1) {
      final strictTokens = words.map(ArabicSearchKey.normalize).toList();
      if (strictTokens.every((t) => t.isNotEmpty)) {
        final strict = _searchPhrase(strictTokens, loose: false, limit: limit);
        if (strict.stats.totalMatches > 0) return strict;
      }
      final looseTokens = words.map(ArabicSearchKey.looseKey).toList();
      if (looseTokens.every((t) => t.isNotEmpty)) {
        return _searchPhrase(looseTokens, loose: true, limit: limit);
      }
      return MushafSearchResult.empty;
    }
    final normalizedQuery = ArabicSearchKey.normalize(query);
    if (normalizedQuery.isEmpty) return MushafSearchResult.empty;
    final strict = _searchSingle(normalizedQuery, loose: false, limit: limit);
    if (strict.stats.totalMatches > 0) return strict;
    final looseQuery = ArabicSearchKey.looseKey(query);
    if (looseQuery.isEmpty) return MushafSearchResult.empty;
    return _searchSingle(looseQuery, loose: true, limit: limit);
  }

  List<MushafSearchHit> search(String query, {int limit = 10000}) => searchWithStats(query, limit: limit).hits;
}

/// المفاتيح لكل كلمة، في عزلة: نفس حساب [ArabicSearchKey] بالظبط، من غير FFI.
List<String> _keysForWords(List<MushafWord> words) {
  final out = <String>[];
  for (final w in words) {
    out.add(ArabicSearchKey.normalize(w.searchForm));
    out.add(ArabicSearchKey.looseKey(w.searchForm));
  }
  return out;
}

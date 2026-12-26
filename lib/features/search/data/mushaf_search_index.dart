import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:qvp_flutter/qvp_flutter.dart';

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

class MushafSearchIndex {
  MushafSearchIndex._(this._hits);
  final List<MushafSearchHit> _hits;
  static Future<MushafSearchIndex>? _loading;

  /// نسبة تجهيز الفهرس (0 لـ 1)، أو null لما يكون جاهز.
  /// شاشة البحث بتقرأ منه علشان تعرض دايرة بالنسبة بدل شريط فاضي.
  static final ValueNotifier<double?> buildingProgress =
      ValueNotifier<double?>(null);

  /// Every word of the Mushaf in reading order (used by the repeated-phrases screen).
  List<MushafSearchHit> get allWords => _hits;

  static Future<MushafSearchIndex> load() => _loading ??= _load();

  static Future<MushafSearchIndex> _load() async {
    final engine = QvpEngine.open();
    buildingProgress.value = 0;
    // صور الكلمة ونصوصها بتتكرر كتير بين الصفحات، فبنحتفظ بنسخة واحدة من كل نص
    // بدل ما كل كلمة يكون ليها كائنها. ٧٧ ألف كلمة وفيها آلاف المكرر.
    final interned = <String, String>{};
    String intern(String s) => interned.putIfAbsent(s, () => s);
    try {
      final hits = <MushafSearchHit>[];
      final ayahWords = <String, List<MapEntry<int, String>>>{};
      for (var page = 1; page <= 604; page++) {
        final name = page.toString().padLeft(3, '0');
        final raw = await rootBundle.loadString('assets/mushaf/pages/$name.words.json');
        final json = jsonDecode(raw) as Map<String, dynamic>;
        for (final entry in json.entries) {
          final parts = entry.key.split(':').map(int.parse).toList();
          final forms = Map<String, dynamic>.from(entry.value as Map);
          final key = '${parts[0]}:${parts[1]}';
          final word = (forms['rasm_uthmani'] ?? '').toString();
          final searchWord = (forms['search'] ?? word).toString();
          (ayahWords[key] ??= []).add(MapEntry(parts[2], word));
          hits.add(MushafSearchHit(page: page, surah: parts[0], ayah: parts[1], word: intern(searchWord), wordNumber: parts[2], text: word, normalizedWord: intern(engine.normalize(searchWord)), looseWord: intern(engine.looseKey(searchWord))));
        }
        buildingProgress.value = page / 604;
      }
      final textByAyah = <String, String>{};
      for (final e in ayahWords.entries) {
        e.value.sort((a,b) => a.key.compareTo(b.key));
        textByAyah[e.key] = e.value.map((x) => x.value).join(' ');
      }
      return MushafSearchIndex._(hits.map((h) => MushafSearchHit(page: h.page, surah: h.surah, ayah: h.ayah, word: h.word, wordNumber: h.wordNumber, text: textByAyah['${h.surah}:${h.ayah}'] ?? h.text, normalizedWord: h.normalizedWord, looseWord: h.looseWord)).toList(growable: false));
    } finally {
      engine.dispose();
      buildingProgress.value = null;
    }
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
    final engine = QvpEngine.open();
    try {
      // Several words: find them one after the other inside the same ayah.
      final words = query.trim().split(RegExp(r'\s+')).where((w) => w.isNotEmpty).toList();
      if (words.length > 1) {
        final strictTokens = words.map(engine.normalize).toList();
        if (strictTokens.every((t) => t.isNotEmpty)) {
          final strict = _searchPhrase(strictTokens, loose: false, limit: limit);
          if (strict.stats.totalMatches > 0) return strict;
        }
        final looseTokens = words.map(engine.looseKey).toList();
        if (looseTokens.every((t) => t.isNotEmpty)) {
          return _searchPhrase(looseTokens, loose: true, limit: limit);
        }
        return MushafSearchResult.empty;
      }
      final normalizedQuery = engine.normalize(query);
      if (normalizedQuery.isEmpty) return MushafSearchResult.empty;
      final strict = _searchSingle(normalizedQuery, loose: false, limit: limit);
      if (strict.stats.totalMatches > 0) return strict;
      final looseQuery = engine.looseKey(query);
      if (looseQuery.isEmpty) return MushafSearchResult.empty;
      return _searchSingle(looseQuery, loose: true, limit: limit);
    } finally {
      engine.dispose();
    }
  }

  List<MushafSearchHit> search(String query, {int limit = 10000}) => searchWithStats(query, limit: limit).hits;
}

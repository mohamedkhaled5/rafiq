// بيانات شاشة البحث في التفسير ومعاني الكلمات (للقراءة فقط).

import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:rafiq/features/downloads/data/download_manager.dart';
import 'package:rafiq/features/quran/data/offline_quran_data.dart';
import 'package:rafiq/features/text_search/data/arabic_norm.dart';

class MeaningHit {
  const MeaningHit({
    required this.global,
    required this.phrase,
    required this.meaning,
    required this.book,
    required this.inPhrase,
  });
  final int global;
  final String phrase, meaning, book;

  /// الكلمة المطلوبة موجودة في الكلمة نفسها (مش في الشرح بس).
  final bool inPhrase;
}

class TextSearchData {
  static const _asset = 'assets/word_meanings/gharib_meanings.json';

  static Future<List<List<dynamic>>>? _meaningRows;
  static List<String> _bookNames = const [];
  static Map<String, int>? _globalOf;

  static String? _tafsirId;
  static List<String>? _tafsirNorm;

  static Future<Map<String, int>> _globals() async {
    final cached = _globalOf;
    if (cached != null) return cached;
    final quran = await OfflineQuranData.load();
    final m = <String, int>{};
    for (final a in quran.ayahs) {
      m['${a.surahNumber}:${a.numberInSurah}'] = a.number;
    }
    return _globalOf = m;
  }

  /// صفوف المعاني: [global, phraseNorm, meaningNorm, phrase, meaning, bookIndex]
  static Future<List<List<dynamic>>> _loadMeanings() async {
    final globals = await _globals();
    final raw = await rootBundle.loadString(_asset);
    final json = jsonDecode(raw) as Map<String, dynamic>;
    _bookNames = [
      for (final b in json['books'] as List<dynamic>) (b as List<dynamic>)[0] as String,
    ];
    final rows = <List<dynamic>>[];
    final data = json['data'] as Map<String, dynamic>;
    data.forEach((key, value) {
      final g = globals[key];
      if (g == null) return;
      for (final item in value as List<dynamic>) {
        final e = item as List<dynamic>;
        final phrase = e[1] as String;
        final meaning = e[2] as String;
        rows.add([
          g,
          ArabicNorm.plain(phrase),
          ArabicNorm.plain(meaning),
          phrase,
          meaning,
          e[0] as int,
        ]);
      }
    });
    rows.sort((a, b) => (a[0] as int).compareTo(b[0] as int));
    return rows;
  }

  static Future<List<MeaningHit>> searchMeanings(String query, {required bool inMeaningToo}) async {
    final q = ArabicNorm.plain(query).trim();
    if (q.isEmpty) return const [];
    final rows = await (_meaningRows ??= _loadMeanings());
    final inPhrase = <MeaningHit>[];
    final inText = <MeaningHit>[];
    for (final r in rows) {
      final hitPhrase = (r[1] as String).contains(q);
      final hitText = inMeaningToo && (r[2] as String).contains(q);
      if (!hitPhrase && !hitText) continue;
      final hit = MeaningHit(
        global: r[0] as int,
        phrase: r[3] as String,
        meaning: r[4] as String,
        book: _bookNames[r[5] as int],
        inPhrase: hitPhrase,
      );
      (hitPhrase ? inPhrase : inText).add(hit);
    }
    return [...inPhrase, ...inText];
  }

  /// أرقام التفاسير المحمّلة على الجهاز.
  static Future<List<TafsirInfo>> downloadedTafsirs() async {
    final dm = DownloadManager.instance;
    await dm.refreshTafsir();
    return [
      for (final t in DownloadManager.tafsirs)
        if (dm.tafsirBytes.containsKey(t.id)) t,
    ];
  }

  /// يجهّز فهرس البحث للتفسير [id] (مرة واحدة، وبيتحفظ في الذاكرة).
  static Future<void> prepareTafsir(String id, void Function(double) progress) async {
    if (_tafsirId == id && _tafsirNorm != null) return;
    _tafsirNorm = null;
    final dm = DownloadManager.instance;
    final list = List<String>.filled(6236, '');
    for (var g = 1; g <= 6236; g++) {
      final t = await dm.localTafsirText(id, g);
      if (t != null) list[g - 1] = ArabicNorm.plain(t);
      if (g % 250 == 0) {
        progress(g / 6236);
        await Future<void>.delayed(Duration.zero);
      }
    }
    _tafsirId = id;
    _tafsirNorm = list;
  }

  /// أرقام الآيات (العالمية) اللي تفسيرها فيه [query]. لازم prepareTafsir قبلها.
  static List<int> searchTafsir(String query, {int limit = 300}) {
    final q = ArabicNorm.plain(query).trim();
    final list = _tafsirNorm;
    if (q.isEmpty || list == null) return const [];
    final out = <int>[];
    for (var i = 0; i < list.length; i++) {
      if (list[i].contains(q)) {
        out.add(i + 1);
        if (out.length >= limit) break;
      }
    }
    return out;
  }
}

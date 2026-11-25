import 'dart:convert';
import 'package:flutter/services.dart';
import 'package:qvp_flutter/qvp_flutter.dart';

class MushafSearchHit {
  const MushafSearchHit({required this.page, required this.surah, required this.ayah, required this.word, required this.wordNumber, required this.text, this.isLooseMatch = false, this.normalizedWord = '', this.looseWord = ''});
  final int page, surah, ayah, wordNumber;
  final bool isLooseMatch;
  final String normalizedWord, looseWord;
  final String word, text;
  String get key => '$surah:$ayah:$wordNumber';
}

class MushafSearchIndex {
  MushafSearchIndex._(this._hits);
  final List<MushafSearchHit> _hits;
  static Future<MushafSearchIndex>? _loading;
  static Future<MushafSearchIndex> load() => _loading ??= _load();

  static Future<MushafSearchIndex> _load() async {
    final engine = QvpEngine.open();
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
          hits.add(MushafSearchHit(page: page, surah: parts[0], ayah: parts[1], word: searchWord, wordNumber: parts[2], text: word, normalizedWord: engine.normalize(searchWord), looseWord: engine.looseKey(searchWord)));
        }
      }
      final textByAyah = <String, String>{};
      for (final e in ayahWords.entries) {
        e.value.sort((a,b) => a.key.compareTo(b.key));
        textByAyah[e.key] = e.value.map((x) => x.value).join(' ');
      }
      return MushafSearchIndex._(hits.map((h) => MushafSearchHit(page: h.page, surah: h.surah, ayah: h.ayah, word: h.word, wordNumber: h.wordNumber, text: textByAyah['${h.surah}:${h.ayah}'] ?? h.text, normalizedWord: h.normalizedWord, looseWord: h.looseWord)).toList(growable: false));
    } finally {
      engine.dispose();
    }
  }

  List<MushafSearchHit> search(String query, {int limit = 10000}) {
    final engine = QvpEngine.open();
    try {
      final normalizedQuery = engine.normalize(query);
      if (normalizedQuery.isEmpty) return const [];
      final strict = <String, MushafSearchHit>{};
      for (final hit in _hits) {
        if (hit.normalizedWord.contains(normalizedQuery)) {
          strict.putIfAbsent('${hit.surah}:${hit.ayah}', () => hit);
          if (strict.length >= limit) break;
        }
      }
      if (strict.isNotEmpty) return strict.values.toList(growable: false);
      final looseQuery = engine.looseKey(query);
      if (looseQuery.isEmpty) return const [];
      final loose = <String, MushafSearchHit>{};
      for (final hit in _hits) {
        if (hit.looseWord.contains(looseQuery)) {
          final key = '${hit.surah}:${hit.ayah}';
          loose.putIfAbsent(key, () => MushafSearchHit(page: hit.page, surah: hit.surah, ayah: hit.ayah, word: hit.word, wordNumber: hit.wordNumber, text: hit.text, isLooseMatch: true, normalizedWord: hit.normalizedWord, looseWord: hit.looseWord));
          if (loose.length >= limit) break;
        }
      }
      return loose.values.toList(growable: false);
    } finally {
      engine.dispose();
    }
  }

}

// معاني الكلمات الغريبة (غريب القرآن) من 4 كتب، بدون إنترنت.
// المصدر: الموسوعة القرآنية quranpedia.net (إصدار 2026-11-21).
// الملف: assets/word_meanings/gharib_meanings.json. البيانات للعرض فقط،
// ولا بتغيّر أي نص من القرآن.

import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:rafiq/features/quran/data/mushaf_words.dart';

/// معنى واحد لكلمة (أو عبارة فيها الكلمة) من كتاب معيّن.
class WordMeaningEntry {
  const WordMeaningEntry({
    required this.book,
    required this.phrase,
    required this.meaning,
    required this.isPhrase,
  });

  /// ترتيب الكتاب: 0 السراج، 1 التبيان، 2 تذكرة الأريب، 3 كلمات القرآن.
  final int book;

  /// الكلمة أو العبارة زي ما هي مكتوبة في الكتاب.
  final String phrase;
  final String meaning;

  /// العبارة فيها أكتر من كلمة.
  final bool isPhrase;
}

class WordMeanings {
  const WordMeanings({required this.entries, required this.bookNames});

  final List<WordMeaningEntry> entries;

  /// [اسم الكتاب, المؤلف] بنفس ترتيب الأولوية.
  final List<List<String>> bookNames;

  List<WordMeaningEntry> forBook(int book) => [
    for (final e in entries)
      if (e.book == book) e,
  ];

  /// أول كتاب (بترتيب السراج، التبيان، تذكرة الأريب، كلمات القرآن) عنده معنى.
  int? get firstBook {
    for (var b = 0; b < bookNames.length; b++) {
      if (entries.any((e) => e.book == b)) return b;
    }
    return null;
  }

  /// عدد الكتب اللي فيها معنى للكلمة.
  int get booksWithMeaning {
    var n = 0;
    for (var b = 0; b < bookNames.length; b++) {
      if (entries.any((e) => e.book == b)) n++;
    }
    return n;
  }
}

class WordMeaningsRepository {
  static const _asset = 'assets/word_meanings/gharib_meanings.json';

  static Future<_Data>? _loading;
  static Map<int, List<MushafWord>>? _byAyah;

  static Future<_Data> _load() async {
    final raw = await rootBundle.loadString(_asset);
    final json = jsonDecode(raw) as Map<String, dynamic>;
    final books = <List<String>>[
      for (final b in json['books'] as List<dynamic>)
        [(b as List<dynamic>)[0] as String, b[1] as String],
    ];
    return _Data(books, json['data'] as Map<String, dynamic>);
  }

  /// يشيل التشكيل والفروق الإملائية البسيطة عشان كلمة الكتاب تطابق كلمة المصحف
  /// (الألف بكل أشكالها بتتشال، وهمزة، وتاء مربوطة، وألف مقصورة).
  static String skeleton(String word) {
    final out = StringBuffer();
    for (final unit in word.runes) {
      var ch = String.fromCharCode(unit);
      switch (ch) {
        case 'أ':
        case 'إ':
        case 'آ':
        case 'ٱ':
        case 'ا':
        case 'ء':
          continue;
        case 'ى':
        case 'ئ':
          ch = 'ي';
        case 'ة':
          ch = 'ه';
        case 'ؤ':
          ch = 'و';
      }
      if (unit >= 0x0621 && unit <= 0x064A) out.write(ch);
    }
    return out.toString();
  }

  static Future<Map<int, List<MushafWord>>> _ayahWords() async {
    final cached = _byAyah;
    if (cached != null) return cached;
    // كلمات المصحف بس (من غير مفاتيح بحث): معاني الكلمات مش محتاجة فهرس البحث.
    final mushaf = await MushafWordData.load();
    final map = <int, List<MushafWord>>{};
    for (final word in mushaf.words) {
      (map[word.surah * 1000 + word.ayah] ??= <MushafWord>[]).add(word);
    }
    for (final list in map.values) {
      list.sort((a, b) => a.wordNumber.compareTo(b.wordNumber));
    }
    return _byAyah = map;
  }

  /// كل معاني الكلمة رقم [wordNumber] في الآية.
  static Future<WordMeanings> lookup(int surah, int ayah, int wordNumber) async {
    final data = await (_loading ??= _load());
    final raw = data.byAyah['$surah:$ayah'] as List<dynamic>?;
    if (raw == null) {
      return WordMeanings(entries: const [], bookNames: data.books);
    }
    final words = (await _ayahWords())[surah * 1000 + ayah] ?? const [];
    final parts = (await MushafWordData.load()).textOf(surah, ayah).split(' ');
    final nums = <int>[];
    final keys = <String>[];
    for (final word in words) {
      final at = word.wordNumber - 1;
      final shown = at >= 0 && at < parts.length ? parts[at] : word.text;
      final key = skeleton(shown);
      if (key.isEmpty) continue; // علامة وقف
      nums.add(word.wordNumber);
      keys.add(key);
    }
    final tappedAt = nums.indexOf(wordNumber);
    if (tappedAt < 0) {
      return WordMeanings(entries: const [], bookNames: data.books);
    }

    final found = <WordMeaningEntry>[];
    final seen = <String>{};
    for (final item in raw) {
      final e = item as List<dynamic>;
      final book = e[0] as int;
      final phrase = e[1] as String;
      final meaning = e[2] as String;
      final tokens = [
        for (final t in phrase.split(' '))
          if (skeleton(t).isNotEmpty) skeleton(t),
      ];
      if (tokens.isEmpty) continue;
      final n = tokens.length;
      var foundAnywhere = false;
      var covers = false;
      for (var i = 0; i + n <= keys.length; i++) {
        var same = true;
        for (var j = 0; j < n; j++) {
          if (keys[i + j] != tokens[j]) {
            same = false;
            break;
          }
        }
        if (!same) continue;
        foundAnywhere = true;
        if (tappedAt >= i && tappedAt < i + n) covers = true;
      }
      // لو العبارة كاملة مش موجودة في الآية (اختلاف إملائي)، نطابق بالكلمة.
      if (!foundAnywhere && tokens.contains(keys[tappedAt])) covers = true;
      if (!covers) continue;
      if (!seen.add('$book|${tokens.join(' ')}|$meaning')) continue;
      found.add(
        WordMeaningEntry(
          book: book,
          phrase: phrase,
          meaning: meaning,
          isPhrase: n > 1,
        ),
      );
    }
    return WordMeanings(entries: found, bookNames: data.books);
  }
}

class _Data {
  _Data(this.books, this.byAyah);
  final List<List<String>> books;
  final Map<String, dynamic> byAyah;
}

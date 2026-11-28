import 'package:flutter/services.dart';
import 'package:qvp_flutter/qvp_flutter.dart';
import 'package:rafiq/core/database/app_database.dart';
import 'package:rafiq/features/quran/domain/entities/quran_entities.dart';

/// First and last printed text line of every ayah, counted continuously over
/// the pages of one range (so a passage can cross page breaks). Surah-name
/// banner lines and basmalah lines are not counted.
class AyahLineTable {
  AyahLineTable(this._first, this._last);
  final Map<int, int> _first;
  final Map<int, int> _last;

  static int _key(int surah, int ayah) => surah * 1000 + ayah;

  int? firstLine(int surah, int ayah) => _first[_key(surah, ayah)];
  int? lastLine(int surah, int ayah) => _last[_key(surah, ayah)];

  /// Text lines from the first line of [start] to the last line of [end],
  /// or 0 when either is unknown.
  int linesBetween(QuranAyah start, QuranAyah end) {
    final a = firstLine(start.surahNumber, start.numberInSurah);
    final b = lastLine(end.surahNumber, end.numberInSurah);
    if (a == null || b == null || b < a) return 0;
    return b - a + 1;
  }
}

/// Reads line positions from the QVP page files already bundled with the app
/// (the same files the Mushaf reader shows) and caches them in the local DB.
class MushafLineLoader {
  MushafLineLoader(this._db);
  final AppDatabase _db;

  static String _file(int page) => page.toString().padLeft(3, '0');

  Future<AyahLineTable> loadForRange(
    List<QuranAyah> range, {
    void Function(int done, int total)? onProgress,
  }) async {
    if (range.isEmpty) throw ArgumentError('نطاق القرآن فارغ.');
    final sorted = [...range]..sort((a, b) => a.number.compareTo(b.number));
    final engine = QvpEngine.open();
    try {
      final atlasData = await rootBundle.load('assets/mushaf/pages/atlas.qva');
      final atlas = engine.loadAtlas(atlasData.buffer.asUint8List(
        atlasData.offsetInBytes,
        atlasData.lengthInBytes,
      ));
      int? firstPage;
      int? lastPage;
      try {
        firstPage = atlas.pageOf(sorted.first.surahNumber, sorted.first.numberInSurah);
        lastPage = atlas.pageOf(sorted.last.surahNumber, sorted.last.numberInSurah);
      } finally {
        atlas.dispose();
      }
      if (firstPage == null || lastPage == null) {
        throw StateError('تعذر تحديد صفحات النطاق من فهرس المصحف.');
      }
      // The last ayah can continue on the next page.
      final to = lastPage + 1 > 604 ? 604 : lastPage + 1;
      await _ensurePages(engine, firstPage, to, onProgress);
      return await _buildTable(firstPage, to);
    } finally {
      engine.dispose();
    }
  }

  Future<void> _ensurePages(
    QvpEngine engine,
    int firstPage,
    int lastPage,
    void Function(int done, int total)? onProgress,
  ) async {
    final cached = await _db.getCachedPageLineCounts(firstPage, lastPage);
    final missing = [
      for (var p = firstPage; p <= lastPage; p++)
        if (!cached.containsKey(p)) p,
    ];
    for (var i = 0; i < missing.length; i++) {
      final p = missing[i];
      final data = await rootBundle.load('assets/mushaf/pages/${_file(p)}.qvp');
      final page = engine.loadPage(data.buffer.asUint8List(
        data.offsetInBytes,
        data.lengthInBytes,
      ));
      try {
        // Number the text lines of this page (header lines are skipped).
        final idxOfLine = <int, int>{};
        var textLines = 0;
        for (final line in page.lines) {
          if (line.isHeader) continue;
          textLines++;
          idxOfLine[line.lineNumber] = textLines;
        }
        final firstIdx = <int, int>{};
        final lastIdx = <int, int>{};
        final keys = <int, (int, int)>{};
        for (final w in page.words) {
          final idx = idxOfLine[w.line];
          if (idx == null) continue;
          final key = w.surah * 1000 + w.ayah;
          keys[key] = (w.surah, w.ayah);
          final f = firstIdx[key];
          if (f == null || idx < f) firstIdx[key] = idx;
          final l = lastIdx[key];
          if (l == null || idx > l) lastIdx[key] = idx;
        }
        await _db.saveMushafPageLines(
          page: p,
          textLines: textLines,
          ayahRows: [
            for (final e in keys.entries)
              {
                'surah': e.value.$1,
                'ayah': e.value.$2,
                'first': firstIdx[e.key]!,
                'last': lastIdx[e.key]!,
              },
          ],
        );
      } finally {
        page.dispose();
      }
      onProgress?.call(i + 1, missing.length);
    }
  }

  Future<AyahLineTable> _buildTable(int firstPage, int lastPage) async {
    final counts = await _db.getCachedPageLineCounts(firstPage, lastPage);
    // offset[p] = text lines on the pages before p (starting at firstPage).
    final offset = <int, int>{};
    var running = 0;
    for (var p = firstPage; p <= lastPage; p++) {
      offset[p] = running;
      running += counts[p] ?? 0;
    }
    final rows = await _db.getAyahLineRows(firstPage, lastPage);
    final first = <int, int>{};
    final last = <int, int>{};
    for (final r in rows) {
      final key = r['surah']! * 1000 + r['ayah']!;
      final base = offset[r['page']!] ?? 0;
      final f = base + r['first']!;
      final l = base + r['last']!;
      final cf = first[key];
      if (cf == null || f < cf) first[key] = f;
      final cl = last[key];
      if (cl == null || l > cl) last[key] = l;
    }
    return AyahLineTable(first, last);
  }
}

/// Content of an exported mutashabihat sheet, shared by the PDF and the Word
/// exporters. Nothing here changes any Quran text: an ayah is the list of words
/// the screen already shows, with a mark per word.
library;

import 'package:rafiq/core/text/arabic_count.dart';
import 'package:rafiq/features/mutashabihat/data/mutashabihat_finder.dart';
import 'package:rafiq/features/similar_ayat/domain/similar_ayat_models.dart';

/// How one word is marked in the exported sheet.
enum MutMarkKind {
  /// A plain word.
  none,

  /// A word that differs from the other ayah (yellow), or the repeated phrase.
  changed,

  /// A word with no counterpart on the other side (red).
  extra,
}

/// One word of an ayah, with its mark.
class MutExportWord {
  const MutExportWord(this.text, [this.mark = MutMarkKind.none]);
  final String text;
  final MutMarkKind mark;
}

/// One ayah of a group: where it is, and its words.
class MutExportAyah {
  const MutExportAyah({
    required this.surah,
    required this.ayah,
    required this.page,
    required this.words,
    this.tag,
  });

  final int surah;
  final int ayah;
  final int page;
  final List<MutExportWord> words;

  /// A small note under the label, such as «الآية الأساس».
  final String? tag;

  /// «سورة البقرة • الآية ٢٥٥ • صفحة ٤٢» (with [tag] appended when present).
  String label(String surahName) {
    final base = 'سورة $surahName • الآية ${arDigits(ayah)} • صفحة ${arDigits(page)}';
    return tag == null ? base : '$base • $tag';
  }

  bool get hasMarks => words.any((w) => w.mark != MutMarkKind.none);
}

/// One group (or pair) of the sheet: a title line, a subtitle, and its ayahs.
class MutExportGroup {
  const MutExportGroup({
    required this.title,
    required this.subtitle,
    required this.ayahs,
  });

  final String title;
  final String subtitle;
  final List<MutExportAyah> ayahs;
}

/// A whole sheet, ready for either exporter.
class MutExportDoc {
  const MutExportDoc({
    required this.title,
    required this.subtitle,
    required this.legend,
    required this.groups,
    required this.surahName,
    this.indexTitle = 'فهرس الآيات',
    this.index = const [],
  });

  final String title;
  final String subtitle;

  /// The colour key, as marked words: «أصفر» in yellow, «أحمر» in red.
  final List<MutExportWord> legend;
  final List<MutExportGroup> groups;

  /// Surah names for the labels.
  final String Function(int surah) surahName;

  /// One line per ayah of the sheet, shown on the last page when asked for.
  final String indexTitle;
  final List<String> index;
}

/// Arabic-Indic digits, so the printed sheet reads as one Arabic page.
String arDigits(int n) {
  const d = ['٠', '١', '٢', '٣', '٤', '٥', '٦', '٧', '٨', '٩'];
  final s = n.abs().toString();
  final out = s.split('').map((c) => d[int.parse(c)]).join();
  return n < 0 ? '-$out' : out;
}

String _pct(double v) => '${arDigits((v * 100).round())}٪';

/// The colour key of the partial sheet, and of the repeated-phrase sheet.
List<MutExportWord> similarLegend() => const [
  MutExportWord('أصفر', MutMarkKind.changed),
  MutExportWord(' = كلمة مختلفة   •   '),
  MutExportWord('أحمر', MutMarkKind.extra),
  MutExportWord(' = كلمة زيادة أو ناقصة'),
];

List<MutExportWord> repeatedLegend() => const [
  MutExportWord('أصفر', MutMarkKind.changed),
  MutExportWord(' = العبارة المكررة'),
];

MutMarkKind _kind(WordMark m) => switch (m) {
  WordMark.changed => MutMarkKind.changed,
  WordMark.extra => MutMarkKind.extra,
  WordMark.same => MutMarkKind.none,
};

List<MutExportWord> _marked(List<String> shown, List<WordMark> marks) => [
  for (var i = 0; i < shown.length; i++)
    MutExportWord(shown[i], i < marks.length ? _kind(marks[i]) : MutMarkKind.none),
];

MutExportAyah _fromSimilar(SimilarAyah a, List<WordMark> marks, {String? tag}) =>
    MutExportAyah(
      surah: a.surah,
      ayah: a.ayah,
      page: a.page,
      words: _marked(a.shown, marks),
      tag: tag,
    );

/// Groups of the partial screen, one block per group.
MutExportDoc buildSimilarGroupsDoc({
  required List<SimilarGroup> groups,
  required String Function(int surah) surahName,
  required String settingsLine,
  int limit = 0,
}) {
  final picked = limit > 0 && groups.length > limit ? groups.sublist(0, limit) : groups;
  final blocks = <MutExportGroup>[];
  final index = <String>[];
  for (var i = 0; i < picked.length; i++) {
    final g = picked[i];
    final multi = g.ayahs.length > 2;
    blocks.add(MutExportGroup(
      title: 'المجموعة ${arDigits(i + 1)}',
      subtitle:
          '${arDigits(g.ayahs.length)} آيات • التشابه '
          '${g.minPercent == g.maxPercent ? _pct(g.maxScore) : 'من ${_pct(g.minScore)} إلى ${_pct(g.maxScore)}'}',
      ayahs: [
        for (var k = 0; k < g.ayahs.length; k++)
          _fromSimilar(
            g.ayahs[k],
            g.marks[k],
            tag: multi && identical(g.ayahs[k], g.base) ? 'الآية الأساس' : null,
          ),
      ],
    ));
    for (final a in g.ayahs) {
      index.add('سورة ${surahName(a.surah)} • الآية ${arDigits(a.ayah)} • صفحة ${arDigits(a.page)}');
    }
  }
  return MutExportDoc(
    title: 'المتشابهات الجزئية',
    subtitle: settingsLine,
    legend: similarLegend(),
    groups: blocks,
    surahName: surahName,
    index: index,
  );
}

/// Pairs of the partial screen, one block per pair.
MutExportDoc buildSimilarPairsDoc({
  required List<SimilarPair> pairs,
  required String Function(int surah) surahName,
  required String settingsLine,
  int limit = 0,
}) {
  final picked = limit > 0 && pairs.length > limit ? pairs.sublist(0, limit) : pairs;
  final blocks = <MutExportGroup>[];
  final index = <String>[];
  for (var i = 0; i < picked.length; i++) {
    final p = picked[i];
    final bits = <String>[
      _pct(p.score),
      '${arDigits(p.sharedWords)} كلمة مشتركة',
      if (p.sameWordsReordered) 'نفس الكلمات بترتيب مختلف',
      if (p.repeats > 1) 'ظهرت ${arDigits(p.repeats)} مرة',
    ];
    blocks.add(MutExportGroup(
      title: 'زوج ${arDigits(i + 1)}',
      subtitle: bits.join(' • '),
      ayahs: [
        _fromSimilar(p.a, p.aMarks),
        _fromSimilar(p.b, p.bMarks),
      ],
    ));
    for (final a in [p.a, p.b]) {
      index.add('سورة ${surahName(a.surah)} • الآية ${arDigits(a.ayah)} • صفحة ${arDigits(a.page)}');
    }
  }
  return MutExportDoc(
    title: 'المتشابهات الجزئية',
    subtitle: settingsLine,
    legend: similarLegend(),
    groups: blocks,
    surahName: surahName,
    index: index,
  );
}

/// One block per repeated phrase: the phrase, then every place it appears with
/// the phrase itself marked.
MutExportDoc buildRepeatedDoc({
  required MutResult result,
  required List<MutGroup> groups,
  required String Function(int surah) surahName,
  required String settingsLine,
  int limit = 0,
}) {
  final picked = limit > 0 && groups.length > limit ? groups.sublist(0, limit) : groups;
  final blocks = <MutExportGroup>[];
  final index = <String>[];
  for (final g in picked) {
    final ayahs = <MutExportAyah>[];
    for (final start in g.starts) {
      final w = result.words[start];
      final parts = w.ayahText.split(' ').where((p) => p.isNotEmpty).toList();
      final from = w.wordNumber - 1;
      final words = <MutExportWord>[
        for (var i = 0; i < parts.length; i++)
          MutExportWord(
            parts[i],
            i >= from && i < from + g.length ? MutMarkKind.changed : MutMarkKind.none,
          ),
      ];
      ayahs.add(MutExportAyah(
        surah: w.surah,
        ayah: w.ayah,
        page: w.page,
        words: words,
      ));
      index.add('سورة ${surahName(w.surah)} • الآية ${arDigits(w.ayah)} • صفحة ${arDigits(w.page)}');
    }
    blocks.add(MutExportGroup(
      title: g.phrase,
      subtitle:
          'تكررت ${timesPhrase(g.count, format: arDigits)} • ${wordsPhrase(g.length, format: arDigits)}',
      ayahs: ayahs,
    ));
  }
  return MutExportDoc(
    title: 'المتشابهات (عبارات مكررة)',
    subtitle: settingsLine,
    legend: repeatedLegend(),
    groups: blocks,
    surahName: surahName,
    index: index,
  );
}

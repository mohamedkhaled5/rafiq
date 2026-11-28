// Models for the partial-similarity engine (المتشابهات الجزئية).
// This is a separate engine from the exact repeated-phrases one
// (mutashabihat_finder.dart), which is left untouched.

/// One ayah prepared for comparison.
///
/// [keys] are the words used for matching (no tashkeel, as in the search
/// index). [shown] are the same words exactly as written in the Mushaf; they
/// are only displayed, never changed.
class SimilarAyah {
  const SimilarAyah({
    required this.surah,
    required this.ayah,
    required this.page,
    required this.keys,
    required this.shown,
  });

  final int surah;
  final int ayah;
  final int page;
  final List<String> keys;
  final List<String> shown;

  int get id => surah * 1000 + ayah;

  int get wordCount => shown.length;

  /// The whole ayah as written in the Mushaf.
  String get text => shown.join(' ');
}

/// What happened to one word of an ayah when it is compared with another ayah.
enum WordMark {
  /// The same word, in the same place in the comparison.
  same,

  /// A word that stands where the other ayah has a different word.
  changed,

  /// A word with no counterpart on the other side (an addition or a removal).
  extra,
}

class SimilarPair {
  const SimilarPair({
    required this.a,
    required this.b,
    required this.score,
    required this.sharedWords,
    required this.aMarks,
    required this.bMarks,
    this.sameWordsReordered = false,
    this.repeats = 1,
  });

  final SimilarAyah a;
  final SimilarAyah b;

  /// Shared words divided by the words of the longer ayah, 0..1.
  final double score;

  /// How many words the two ayahs have in common (counting repetitions).
  final int sharedWords;

  /// One mark per word of [a] and [b], in the same order as
  /// [SimilarAyah.shown].
  final List<WordMark> aMarks;
  final List<WordMark> bMarks;

  /// Both ayahs have exactly the same words, only in a different order.
  final bool sameWordsReordered;

  /// How many ayah pairs with the same wording were found (this pair is the
  /// first one, the rest are counted here so the list is not flooded).
  final int repeats;

  int get percent => (score * 100).round();

  SimilarPair withRepeat() => SimilarPair(
    a: a,
    b: b,
    score: score,
    sharedWords: sharedWords,
    aMarks: aMarks,
    bMarks: bMarks,
    sameWordsReordered: sameWordsReordered,
    repeats: repeats + 1,
  );
}

/// Ayahs that are linked by similar pairs (A like B, B like C ...), shown
/// together in one card.
class SimilarGroup {
  const SimilarGroup({
    required this.ayahs,
    required this.base,
    required this.marks,
    required this.minScore,
    required this.maxScore,
    required this.pairCount,
  });

  /// The ayahs of the group, in Quran order.
  final List<SimilarAyah> ayahs;

  /// The ayah the others are compared with (the one linked to the most
  /// others in the group).
  final SimilarAyah base;

  /// For each ayah of [ayahs]: its word marks against [base].
  final List<List<WordMark>> marks;

  /// Lowest and highest score of a pair inside the group, 0..1.
  final double minScore;
  final double maxScore;

  /// How many ayah pairs link the group together.
  final int pairCount;

  int get minPercent => (minScore * 100).round();
  int get maxPercent => (maxScore * 100).round();
}

class SimilarAyatResult {
  const SimilarAyatResult({
    required this.pairs,
    required this.groups,
    required this.compared,
  });

  /// Pairs that passed the filters, best first.
  final List<SimilarPair> pairs;

  /// The same matches joined into groups, biggest group first.
  final List<SimilarGroup> groups;

  /// How many ayah pairs the engine actually compared (for the header text).
  final int compared;
}

// Partial-similarity engine (المتشابهات الجزئية).
// Separate from the exact repeated-phrases engine in
// features/mutashabihat/data/mutashabihat_finder.dart, which is unchanged.
//
// It compares whole ayahs with each other and scores how close they are,
// allowing a different word, an extra or missing word, and a different order.
// It only compares; it never rewrites any text.

import 'dart:math' as math;

import 'package:rafiq/features/similar_ayat/domain/similar_ayat_models.dart';

class SimilarAyatEngine {
  const SimilarAyatEngine();

  /// How many of an ayah's rarest words are used to find candidates.
  static const int _anchorWords = 8;

  /// Upper bound on the ayah pairs compared for one ayah (keeps it fast on a
  /// phone when the scope is the whole Quran).
  static const int _maxCandidates = 400;

  /// Returns ayah pairs whose similarity is at least [minScore] (0..1), that
  /// share at least [minShared] words, and where the shorter ayah is not less
  /// than 60% of the longer one.
  ///
  /// Ayahs with exactly the same words in the same order are skipped unless
  /// [includeExact] is true (those are the old engine's job). Ayahs with the
  /// same words in another order are kept and flagged.
  SimilarAyatResult find(
    List<SimilarAyah> ayahs, {
    double minScore = 0.7,
    int minShared = 4,
    bool includeExact = false,
    int limit = 300,
  }) {
    final list = [for (final a in ayahs) if (a.keys.isNotEmpty) a];
    if (list.length < 2) {
      return const SimilarAyatResult(pairs: [], compared: 0);
    }

    // word -> indexes of the ayahs that contain it.
    final postings = <String, List<int>>{};
    for (var i = 0; i < list.length; i++) {
      for (final w in list[i].keys.toSet()) {
        (postings[w] ??= <int>[]).add(i);
      }
    }
    final frequency = <String, int>{
      for (final entry in postings.entries) entry.key: entry.value.length,
    };

    final hits = List<int>.filled(list.length, 0);
    final touched = <int>[];
    final bySignature = <String, SimilarPair>{};
    var compared = 0;

    for (var i = 0; i < list.length; i++) {
      final a = list[i];
      final distinct = a.keys.toSet().toList()
        ..sort((x, y) {
          final fx = frequency[x] ?? 0;
          final fy = frequency[y] ?? 0;
          return fx.compareTo(fy);
        });
      final anchors = distinct.length <= _anchorWords
          ? distinct
          : distinct.sublist(0, _anchorWords);

      // Candidate ayahs: those that share at least two of the rarest words.
      touched.clear();
      for (final w in anchors) {
        final posting = postings[w];
        if (posting == null) continue;
        for (final j in posting) {
          if (j <= i) continue;
          if (hits[j] == 0) touched.add(j);
          hits[j] = hits[j] + 1;
        }
      }
      var candidates = <int>[];
      for (final j in touched) {
        if (hits[j] >= 2) candidates.add(j);
        hits[j] = 0;
      }
      if (candidates.length > _maxCandidates) {
        // Spread the kept candidates over the whole list instead of taking
        // only the first ones.
        final kept = <int>[];
        final step = candidates.length / _maxCandidates;
        for (var k = 0; k < _maxCandidates; k++) {
          kept.add(candidates[(k * step).floor()]);
        }
        candidates = kept;
      }

      for (final j in candidates) {
        final b = list[j];
        compared++;
        final shared = _sharedWords(a.keys, b.keys);
        if (shared < minShared) continue;
        final maxLen = math.max(a.keys.length, b.keys.length);
        final minLen = math.min(a.keys.length, b.keys.length);
        // One ayah much longer than the other is not a pair to show.
        if (minLen * 10 < maxLen * 6) continue;
        final score = shared / maxLen;
        if (score < minScore) continue;
        final sameOrder = _sameOrder(a.keys, b.keys);
        if (sameOrder && !includeExact) continue;
        final reordered = !sameOrder && shared == maxLen;
        final marks = _marks(a.keys, b.keys);
        final pair = SimilarPair(
          a: a,
          b: b,
          score: score,
          sharedWords: shared,
          aMarks: marks.$1,
          bMarks: marks.$2,
          sameWordsReordered: reordered,
        );
        final signature = '${a.keys.join(' ')}|${b.keys.join(' ')}';
        final seen = bySignature[signature];
        bySignature[signature] = seen == null ? pair : seen.withRepeat();
      }
    }

    final pairs = bySignature.values.toList()
      ..sort((x, y) {
        final byScore = y.score.compareTo(x.score);
        if (byScore != 0) return byScore;
        final byShared = y.sharedWords.compareTo(x.sharedWords);
        if (byShared != 0) return byShared;
        return x.a.id.compareTo(y.a.id);
      });
    return SimilarAyatResult(
      pairs: pairs.length > limit ? pairs.sublist(0, limit) : pairs,
      compared: compared,
    );
  }

  /// How many words the two lists have in common, counting repetitions.
  int _sharedWords(List<String> a, List<String> b) {
    final counts = <String, int>{};
    for (final w in a) {
      counts[w] = (counts[w] ?? 0) + 1;
    }
    var shared = 0;
    for (final w in b) {
      final left = counts[w];
      if (left != null && left > 0) {
        shared++;
        counts[w] = left - 1;
      }
    }
    return shared;
  }

  bool _sameOrder(List<String> a, List<String> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }

  /// Marks every word of both ayahs: same, changed, or extra.
  ///
  /// The words that line up (longest common subsequence) stay unmarked; the
  /// unmatched words of the two ayahs are paired in order and marked as
  /// changed, and whatever is left over on one side is marked as extra.
  (List<WordMark>, List<WordMark>) _marks(List<String> a, List<String> b) {
    final n = a.length;
    final m = b.length;
    final aMarks = List<WordMark>.filled(n, WordMark.extra);
    final bMarks = List<WordMark>.filled(m, WordMark.extra);
    final dp = List<List<int>>.generate(n + 1, (_) => List<int>.filled(m + 1, 0));
    for (var i = n - 1; i >= 0; i--) {
      final row = dp[i];
      final next = dp[i + 1];
      for (var j = m - 1; j >= 0; j--) {
        if (a[i] == b[j]) {
          row[j] = next[j + 1] + 1;
        } else {
          row[j] = next[j] >= row[j + 1] ? next[j] : row[j + 1];
        }
      }
    }
    final freeA = <int>[];
    final freeB = <int>[];
    var i = 0;
    var j = 0;
    while (i < n && j < m) {
      if (a[i] == b[j]) {
        aMarks[i] = WordMark.same;
        bMarks[j] = WordMark.same;
        i++;
        j++;
      } else if (dp[i + 1][j] >= dp[i][j + 1]) {
        freeA.add(i);
        i++;
      } else {
        freeB.add(j);
        j++;
      }
    }
    while (i < n) {
      freeA.add(i);
      i++;
    }
    while (j < m) {
      freeB.add(j);
      j++;
    }
    final paired = math.min(freeA.length, freeB.length);
    for (var k = 0; k < paired; k++) {
      aMarks[freeA[k]] = WordMark.changed;
      bMarks[freeB[k]] = WordMark.changed;
    }
    return (aMarks, bMarks);
  }
}

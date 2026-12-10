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
  static const int _maxCandidates = 2500;

  /// Returns ayah pairs whose similarity is at least [minScore] (0..1), that
  /// share at least [minShared] words, and where the shorter ayah is not less
  /// than 60% of the longer one.
  ///
  /// Ayahs with exactly the same words in the same order are skipped unless
  /// [includeExact] is true (those are the old engine's job). Ayahs with the
  /// same words in another order are kept and flagged.
  ///
  /// When [baseIds] is given, only the ayahs in it are used as the anchor side
  /// of a comparison, so every pair has one side inside the base and the other
  /// outside it. That is what the mutashabihat filter needs, and it is also
  /// cheaper: a surah against the whole Quran compares one surah, not every
  /// ayah with every ayah. With [includeInsideBase] the ayahs of the base are
  /// also compared with each other.
  SimilarAyatResult find(
    List<SimilarAyah> ayahs, {
    double minScore = 0.7,
    int minShared = 4,
    bool includeExact = false,
    int limit = 300,
    Set<int>? baseIds,
    bool includeInsideBase = false,
  }) {
    // Stop signs have an empty key: they are ignored in matching (they are
    // still shown in the text). `ck` holds the words that count, `ci` where
    // each of them sits in the ayah's full word list.
    final list = <SimilarAyah>[];
    final ck = <List<String>>[];
    final ci = <List<int>>[];
    for (final a in ayahs) {
      final c = _clean(a.keys);
      if (c.$1.isEmpty) continue;
      list.add(a);
      ck.add(c.$1);
      ci.add(c.$2);
    }
    if (list.length < 2) {
      return const SimilarAyatResult(pairs: [], groups: [], compared: 0);
    }
    final edges = <(int, int, double)>[];

    // word -> indexes of the ayahs that contain it.
    final postings = <String, List<int>>{};
    for (var i = 0; i < list.length; i++) {
      for (final w in ck[i].toSet()) {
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
      // مع فلتر الأساس: المقارنة بتبدأ من آيات الأساس بس.
      if (baseIds != null && !baseIds.contains(a.id)) continue;
      final distinct = ck[i].toSet().toList()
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
          if (j == i) continue;
          if (baseIds == null) {
            if (j <= i) continue;
          } else if (baseIds.contains(list[j].id)) {
            // آية جوه الأساس: تتحسب لو مفتاح «جوه الأساس» مفتوح، ومرة واحدة.
            if (!includeInsideBase || j <= i) continue;
          }
          if (hits[j] == 0) touched.add(j);
          hits[j] = hits[j] + 1;
        }
      }
      var candidates = <int>[];
      final candHits = <int, int>{};
      for (final j in touched) {
        if (hits[j] >= 2) {
          candidates.add(j);
          candHits[j] = hits[j];
        }
        hits[j] = 0;
      }
      if (candidates.length > _maxCandidates) {
        // Keep the candidates that share the most of the rarest words, not a
        // random sample, so real matches are not dropped.
        candidates.sort((x, y) {
          final byHits = candHits[y]!.compareTo(candHits[x]!);
          return byHits != 0 ? byHits : x.compareTo(y);
        });
        candidates = candidates.sublist(0, _maxCandidates);
      }

      for (final j in candidates) {
        final b = list[j];
        compared++;
        final shared = _sharedWords(ck[i], ck[j]);
        if (shared < minShared) continue;
        final maxLen = math.max(ck[i].length, ck[j].length);
        final minLen = math.min(ck[i].length, ck[j].length);
        // One ayah much longer than the other is not a pair to show.
        if (minLen * 10 < maxLen * 6) continue;
        final score = shared / maxLen;
        if (score < minScore) continue;
        final sameOrder = _sameOrder(ck[i], ck[j]);
        if (sameOrder && !includeExact) continue;
        final reordered = !sameOrder && shared == maxLen;
        edges.add((i, j, score));
        final marks = _marks(ck[i], ck[j]);
        final pair = SimilarPair(
          a: a,
          b: b,
          score: score,
          sharedWords: shared,
          aMarks: _expand(marks.$1, ci[i], a.keys.length),
          bMarks: _expand(marks.$2, ci[j], b.keys.length),
          sameWordsReordered: reordered,
        );
        final signature = '${ck[i].join(' ')}|${ck[j].join(' ')}';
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
      groups: _groups(list, ck, ci, edges, limit),
      compared: compared,
    );
  }

  /// Words that count for matching (no stop signs) and their positions.
  (List<String>, List<int>) _clean(List<String> keys) {
    final words = <String>[];
    final at = <int>[];
    for (var i = 0; i < keys.length; i++) {
      if (keys[i].isEmpty) continue;
      words.add(keys[i]);
      at.add(i);
    }
    return (words, at);
  }

  /// Puts the marks of the counted words back in the full word list; stop
  /// signs stay unmarked.
  List<WordMark> _expand(List<WordMark> marks, List<int> at, int length) {
    final out = List<WordMark>.filled(length, WordMark.same);
    for (var k = 0; k < marks.length; k++) {
      out[at[k]] = marks[k];
    }
    return out;
  }

  /// Joins ayahs that are connected by any pair into one group. Uses every
  /// pair found (also the ones the pair list folds into "ظهرت N مرة").
  List<SimilarGroup> _groups(
    List<SimilarAyah> list,
    List<List<String>> ck,
    List<List<int>> ci,
    List<(int, int, double)> edges,
    int limit,
  ) {
    final parent = List<int>.generate(list.length, (i) => i);
    int find(int x) {
      while (parent[x] != x) {
        parent[x] = parent[parent[x]];
        x = parent[x];
      }
      return x;
    }

    for (final e in edges) {
      final ra = find(e.$1);
      final rb = find(e.$2);
      if (ra != rb) parent[ra] = rb;
    }
    final members = <int, List<int>>{};
    for (final e in edges) {
      for (final v in [e.$1, e.$2]) {
        final root = find(v);
        final m = members[root] ??= <int>[];
        if (!m.contains(v)) m.add(v);
      }
    }
    final degree = <int, int>{};
    final low = <int, double>{};
    final high = <int, double>{};
    final count = <int, int>{};
    for (final e in edges) {
      degree[e.$1] = (degree[e.$1] ?? 0) + 1;
      degree[e.$2] = (degree[e.$2] ?? 0) + 1;
      final r = find(e.$1);
      count[r] = (count[r] ?? 0) + 1;
      low[r] = math.min(low[r] ?? 1.0, e.$3);
      high[r] = math.max(high[r] ?? 0.0, e.$3);
    }

    final groups = <SimilarGroup>[];
    members.forEach((root, ids) {
      ids.sort((x, y) => list[x].id.compareTo(list[y].id));
      var base = ids.first;
      for (final v in ids) {
        if ((degree[v] ?? 0) > (degree[base] ?? 0)) base = v;
      }
      groups.add(
        SimilarGroup(
          ayahs: [for (final v in ids) list[v]],
          base: list[base],
          marks: [
            for (final v in ids)
              v == base
                  ? List<WordMark>.filled(list[v].keys.length, WordMark.same)
                  : _expand(
                      _marks(ck[v], ck[base]).$1,
                      ci[v],
                      list[v].keys.length,
                    ),
          ],
          minScore: low[root] ?? 0,
          maxScore: high[root] ?? 0,
          pairCount: count[root] ?? 0,
        ),
      );
    });
    groups.sort((x, y) {
      final bySize = y.ayahs.length.compareTo(x.ayahs.length);
      if (bySize != 0) return bySize;
      final byScore = y.maxScore.compareTo(x.maxScore);
      if (byScore != 0) return byScore;
      return x.ayahs.first.id.compareTo(y.ayahs.first.id);
    });
    return groups.length > limit ? groups.sublist(0, limit) : groups;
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

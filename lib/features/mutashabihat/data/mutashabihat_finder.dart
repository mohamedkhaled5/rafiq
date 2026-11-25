/// Finds word sequences that repeat in the Quran text. Pure Dart, no network.
/// It compares the words of the bundled Mushaf literally. It does not know the
/// scholarly lists of mutashabih al-lafz, it only finds repeated wording.
class MutWord {
  const MutWord({
    required this.page,
    required this.surah,
    required this.ayah,
    required this.wordNumber,
    required this.key,
    required this.shown,
    required this.ayahText,
  });

  final int page, surah, ayah, wordNumber;

  /// The form used for comparing (with or without tashkeel).
  final String key;

  /// The word exactly as in the Mushaf text.
  final String shown;

  /// The whole ayah, exactly as in the Mushaf text.
  final String ayahText;

  int get ayahId => surah * 1000 + ayah;
}

class MutGroup {
  const MutGroup({required this.phrase, required this.starts, required this.length});

  /// The phrase as written in its first occurrence.
  final String phrase;

  /// Index of the first word of each occurrence in the scope word list.
  final List<int> starts;
  final int length;

  int get count => starts.length;
}

class MutResult {
  const MutResult({required this.groups, required this.totalGroups, required this.words});

  /// Groups to show (most repeated first), capped.
  final List<MutGroup> groups;

  /// All groups found before the cap.
  final int totalGroups;

  /// The words of the chosen scope, in Mushaf order.
  final List<MutWord> words;
}

class MutashabihatFinder {
  const MutashabihatFinder();

  static const maxGroups = 300;

  /// Groups every sequence of [length] consecutive words (inside one ayah)
  /// that appears at least [minOccurrences] times in [words].
  /// With [hideInsideLonger], a group is dropped when every one of its
  /// occurrences is part of a longer repeated sequence.
  MutResult find(
    List<MutWord> words, {
    required int length,
    int minOccurrences = 2,
    bool hideInsideLonger = true,
  }) {
    final groups = _groups(words, length);
    var kept = groups.entries.where((e) => e.value.length >= minOccurrences).toList();

    if (hideInsideLonger && kept.isNotEmpty) {
      final longerStarts = <int>{};
      for (final e in _groups(words, length + 1).values) {
        if (e.length >= 2) longerStarts.addAll(e);
      }
      kept = kept.where((e) {
        // An occurrence is inside a longer repeat when a longer repeated
        // sequence starts at it or one word before it.
        return !e.value.every((i) => longerStarts.contains(i) || longerStarts.contains(i - 1));
      }).toList();
    }

    kept.sort((a, b) {
      final c = b.value.length.compareTo(a.value.length);
      return c != 0 ? c : a.value.first.compareTo(b.value.first);
    });

    final shown = kept.take(maxGroups).map((e) {
      final first = e.value.first;
      final phrase = [for (var k = 0; k < length; k++) words[first + k].shown].join(' ');
      return MutGroup(phrase: phrase, starts: e.value, length: length);
    }).toList();
    return MutResult(groups: shown, totalGroups: kept.length, words: words);
  }

  Map<String, List<int>> _groups(List<MutWord> words, int n) {
    final map = <String, List<int>>{};
    for (var i = 0; i + n <= words.length; i++) {
      if (words[i].ayahId != words[i + n - 1].ayahId) continue;
      final key = [for (var k = 0; k < n; k++) words[i + k].key].join(' ');
      (map[key] ??= []).add(i);
    }
    return map;
  }
}

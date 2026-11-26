import 'dart:math';

import 'package:rafiq/features/exams/data/mushaf_line_table.dart';
import 'package:rafiq/features/exams/domain/balanced_exam_generator.dart';
import 'package:rafiq/features/exams/domain/exam_models.dart';
import 'package:rafiq/features/quran/domain/entities/quran_entities.dart';

class TypedExamResult {
  const TypedExamResult(this.questions, this.notes, {this.repeatedCount = 0});
  final List<ExamQuestion> questions;

  /// Questions that could not avoid starting at an ayah listed in
  /// `avoidStarts` (the range was too small). 0 when no avoiding was asked.
  final int repeatedCount;

  /// Short messages for the user, e.g. when a type was not possible in a slot
  /// and another selected type was used instead.
  final List<String> notes;
}

/// Builds exam questions with plain code from the Quran data already loaded in
/// the app. Nothing is generated or rewritten: every text is an ayah string
/// copied unchanged from [range].
class TypedExamBuilder {
  /// Note for the slot being built (used when a passage can't reach its size).
  String? _slotNote;

  TypedExamResult build({
    required List<QuranAyah> range,
    required List<Surah> surahs,
    required int questionCount,
    int targetPages = 1,
    AyahLineTable? lineTable,
    int targetLines = 0,
    required Set<ExamQuestionType> types,
    Random? random,
    Set<int>? avoidStarts,
  }) {
    if (range.isEmpty) throw ArgumentError('نطاق القرآن فارغ.');
    if (questionCount < 1) throw ArgumentError('عدد الأسئلة يجب أن يكون أكبر من صفر.');
    if (types.isEmpty) throw ArgumentError('اختر نوعًا واحدًا على الأقل من الأسئلة.');
    final rng = random ?? Random.secure();
    final ayahs = [...range]..sort((a, b) => a.number.compareTo(b.number));
    final surahByNumber = {for (final s in surahs) s.number: s};

    // Every question owns one section of the range, so questions spread over
    // the whole range and never overlap each other.
    if (questionCount > ayahs.length ~/ 2) {
      throw StateError('عدد الأسئلة كبير بالنسبة للنطاق. قلّل عدد الأسئلة.');
    }

    // Spread the chosen types over the slots: cycle through them in random
    // order so every selected type appears when the count allows it.
    final typeList = types.toList()..shuffle(rng);
    final slotTypes = [
      for (var i = 0; i < questionCount; i++) typeList[i % typeList.length],
    ]..shuffle(rng);

    final notes = <String>[];
    final slotNotes = <(ExamQuestion, String)>[];
    final chosen = <ExamQuestion>[];
    var repeated = 0;
    // Section borders are jittered randomly for every model, so the same
    // slot does not get the exact same slice (and the same passage) each time.
    final cuts = <int>[0];
    final jitter = (ayahs.length ~/ questionCount) ~/ 3;
    for (var k = 1; k < questionCount; k++) {
      final base = (k * ayahs.length) ~/ questionCount;
      var c = base + (jitter > 0 ? rng.nextInt(2 * jitter + 1) - jitter : 0);
      final lo = cuts.last + 2;
      final hi = ayahs.length - 2 * (questionCount - k);
      if (c < lo) c = lo;
      if (c > hi) c = hi;
      if (c < lo) c = lo;
      cuts.add(c);
    }
    cuts.add(ayahs.length);
    for (var slot = 0; slot < questionCount; slot++) {
      final from = cuts[slot];
      final to = cuts[slot + 1];
      final section = ayahs.sublist(from, to);

      // Try the planned type first, then the other selected types.
      final order = [
        slotTypes[slot],
        ...typeList.where((t) => t != slotTypes[slot]),
      ];
      ExamQuestion? made;
      for (final type in order) {
        _slotNote = null;
        made = _makeAvoiding(avoidStarts, () => _make(type, section, ayahs, surahByNumber, targetPages, lineTable, targetLines, rng));
        if (made != null) {
          if (_slotNote != null) slotNotes.add((made, _slotNote!));
          if (type != slotTypes[slot]) {
            slotNotes.add((made, 'نوع "${slotTypes[slot].label}" غير ممكن في هذا الجزء من النطاق، فتم استخدام "${type.label}".'));
          }
          break;
        }
      }
      if (made == null) {
        // Nothing free was found (every try hit an ayah to avoid, or no type
        // fits). Build without avoiding so the slot is never left out. If it
        // lands on an avoided ayah it is counted in repeatedCount below.
        _slotNote = null;
        for (final type in [...order, ExamQuestionType.fromTo]) {
          made = _make(type, section, ayahs, surahByNumber, targetPages, lineTable, targetLines, rng);
          if (made != null) {
            if (_slotNote != null) slotNotes.add((made, _slotNote!));
            break;
          }
        }
      }
      if (made == null) {
        throw StateError('تعذر إنشاء سؤال في هذا النطاق. قلّل عدد الأسئلة أو وسّع النطاق.');
      }
      if (avoidStarts != null && avoidStarts.contains(made.startGlobalAyah)) repeated++;
      chosen.add(made);
    }

    chosen.sort((a, b) => a.startGlobalAyah.compareTo(b.startGlobalAyah));
    // Notes are numbered by the final question order (after sorting).
    for (final sn in slotNotes) {
      notes.add('السؤال ${chosen.indexOf(sn.$1) + 1}: ${sn.$2}');
    }
    notes.sort();
    return TypedExamResult([
      for (var i = 0; i < chosen.length; i++) chosen[i].withOrder(i + 1),
    ], notes, repeatedCount: repeated);
  }

  /// Builds a question again (random) until its first ayah is not in [avoid].
  /// Returns null when 80 tries all hit an ayah to avoid, so the caller can
  /// try another question type.
  ExamQuestion? _makeAvoiding(Set<int>? avoid, ExamQuestion? Function() make) {
    if (avoid == null || avoid.isEmpty) return make();
    for (var i = 0; i < 80; i++) {
      _slotNote = null;
      final m = make();
      if (m == null) return null;
      if (!avoid.contains(m.startGlobalAyah)) return m;
    }
    return null;
  }

  ExamQuestion? _make(
    ExamQuestionType type,
    List<QuranAyah> section,
    List<QuranAyah> all,
    Map<int, Surah> surahs,
    int targetPages,
    AyahLineTable? lineTable,
    int targetLines,
    Random rng,
  ) {
    switch (type) {
      case ExamQuestionType.fromTo:
        if (lineTable != null && targetLines > 0) {
          return _fromToLines(section, lineTable, targetLines, rng);
        }
        return _fromTo(section, targetPages, rng);
      case ExamQuestionType.wholeSurah:
        return _wholeSurah(section, all, surahs, lineTable, rng);
      case ExamQuestionType.surahStartToAyah:
        if (lineTable != null && targetLines > 0) {
          return _surahStartToAyahLines(section, all, lineTable, targetLines, rng);
        }
        return _surahStartToAyah(section, all, targetPages, rng);
      case ExamQuestionType.multipleChoice:
        return _multipleChoice(section, all, rng);
    }
  }

  ExamQuestion? _fromTo(List<QuranAyah> section, int targetPages, Random rng) {
    if (section.length < 2) return null;
    try {
      final list = BalancedExamGenerator().generate(
        range: section,
        questionCount: 1,
        targetPages: targetPages,
        random: rng,
      );
      return list.first;
    } on StateError {
      return null;
    }
  }

  /// Passage of about [targetLines] printed text lines. It starts at a random
  /// ayah and ends at the ayah that contains line number [targetLines] of the
  /// passage, so that ayah is finished even if it adds a line or two. It may
  /// cross into the next page.
  ExamQuestion? _fromToLines(
    List<QuranAyah> section,
    AyahLineTable table,
    int targetLines,
    Random rng,
  ) {
    if (section.length < 2) return null;
    final candidates = <(int, int)>[];
    (int, int)? best; // longest passage available, used if none reaches the size
    var bestLines = 0;
    for (var i = 0; i < section.length - 1; i++) {
      final startLine = table.firstLine(section[i].surahNumber, section[i].numberInSurah);
      if (startLine == null) continue;
      final wantedLine = startLine + targetLines - 1;
      var end = -1;
      for (var j = i + 1; j < section.length; j++) {
        final last = table.lastLine(section[j].surahNumber, section[j].numberInSurah);
        if (last == null) break;
        if (last >= wantedLine) {
          end = j;
          break;
        }
      }
      if (end != -1) {
        candidates.add((i, end));
      } else {
        final lastIdx = section.length - 1;
        final l = table.linesBetween(section[i], section[lastIdx]);
        if (l > bestLines) {
          bestLines = l;
          best = (i, lastIdx);
        }
      }
    }
    (int, int)? pick;
    if (candidates.isNotEmpty) {
      pick = candidates[rng.nextInt(candidates.length)];
    } else if (best != null) {
      pick = best;
      _slotNote = 'المقطع أقصر من $targetLines سطر ($bestLines سطر) لأن هذا الجزء من النطاق لا يتسع لأكثر.';
    }
    if (pick == null) return null;
    final start = section[pick.$1];
    final end = section[pick.$2];
    return ExamQuestion(
      order: 0,
      startGlobalAyah: start.number,
      endGlobalAyah: end.number,
      startSurah: start.surahNumber,
      startAyah: start.numberInSurah,
      endSurah: end.surahNumber,
      endAyah: end.numberInSurah,
      startText: start.text,
      endText: end.text,
      lines: table.linesBetween(start, end),
    );
  }

  /// From the first ayah of a surah to the ayah that contains line number
  /// [targetLines] counted from the surah's first line (that ayah is finished).
  ExamQuestion? _surahStartToAyahLines(
    List<QuranAyah> section,
    List<QuranAyah> all,
    AyahLineTable table,
    int targetLines,
    Random rng,
  ) {
    final firstOfSurah = {
      for (final a in all)
        if (a.numberInSurah == 1) a.surahNumber: a,
    };
    final inSection = {for (final a in section) a.number};
    final candidates = <(QuranAyah, QuranAyah)>[];
    for (final entry in firstOfSurah.entries) {
      final start = entry.value;
      final startLine = table.firstLine(start.surahNumber, start.numberInSurah);
      if (startLine == null) continue;
      final wantedLine = startLine + targetLines - 1;
      for (final a in all) {
        if (a.surahNumber != entry.key || a.numberInSurah < 2) continue;
        final last = table.lastLine(a.surahNumber, a.numberInSurah);
        if (last == null || last < wantedLine) continue;
        if (inSection.contains(a.number)) candidates.add((start, a));
        break; // first ayah that reaches the size; later ones are longer
      }
    }
    if (candidates.isEmpty) return null;
    final pick = candidates[rng.nextInt(candidates.length)];
    final start = pick.$1;
    final end = pick.$2;
    return ExamQuestion(
      order: 0,
      startGlobalAyah: start.number,
      endGlobalAyah: end.number,
      startSurah: start.surahNumber,
      startAyah: start.numberInSurah,
      endSurah: end.surahNumber,
      endAyah: end.numberInSurah,
      startText: start.text,
      endText: end.text,
      type: ExamQuestionType.surahStartToAyah,
      lines: table.linesBetween(start, end),
    );
  }

  /// A whole surah that lies completely inside this section.
  ExamQuestion? _wholeSurah(
    List<QuranAyah> section,
    List<QuranAyah> all,
    Map<int, Surah> surahs,
    AyahLineTable? lineTable,
    Random rng,
  ) {
    final bySurah = <int, List<QuranAyah>>{};
    for (final a in section) {
      bySurah.putIfAbsent(a.surahNumber, () => []).add(a);
    }
    final complete = <List<QuranAyah>>[];
    for (final entry in bySurah.entries) {
      final surah = surahs[entry.key];
      final list = entry.value;
      if (surah == null) continue;
      if (list.length == surah.numberOfAyahs && list.first.numberInSurah == 1) {
        // Keep it to short surahs (the book asks short surahs in full).
        if (list.length >= 2 && list.length <= 60) complete.add(list);
      }
    }
    if (complete.isEmpty) return null;
    final list = complete[rng.nextInt(complete.length)];
    final first = list.first;
    final last = list.last;
    return ExamQuestion(
      order: 0,
      startGlobalAyah: first.number,
      endGlobalAyah: last.number,
      startSurah: first.surahNumber,
      startAyah: first.numberInSurah,
      endSurah: last.surahNumber,
      endAyah: last.numberInSurah,
      startText: first.text,
      endText: last.text,
      type: ExamQuestionType.wholeSurah,
      lines: lineTable?.linesBetween(first, last) ?? 0,
    );
  }

  /// From the first ayah of a surah up to a random ayah of the same surah.
  /// The surah's first ayah must be part of the loaded range.
  ExamQuestion? _surahStartToAyah(
    List<QuranAyah> section,
    List<QuranAyah> all,
    int targetPages,
    Random rng,
  ) {
    final firstOfSurah = {
      for (final a in all)
        if (a.numberInSurah == 1) a.surahNumber: a,
    };
    final candidates = <(QuranAyah, QuranAyah)>[];
    for (final end in section) {
      if (end.numberInSurah < 2) continue;
      final start = firstOfSurah[end.surahNumber];
      if (start == null) continue;
      // Keep the passage about the requested size.
      if (end.page - start.page + 1 > targetPages + 1) continue;
      candidates.add((start, end));
    }
    if (candidates.isEmpty) return null;
    final pick = candidates[rng.nextInt(candidates.length)];
    final start = pick.$1;
    final end = pick.$2;
    return ExamQuestion(
      order: 0,
      startGlobalAyah: start.number,
      endGlobalAyah: end.number,
      startSurah: start.surahNumber,
      startAyah: start.numberInSurah,
      endSurah: end.surahNumber,
      endAyah: end.numberInSurah,
      startText: start.text,
      endText: end.text,
      type: ExamQuestionType.surahStartToAyah,
    );
  }

  /// Shows one ayah; the options are the real next ayah plus two other real
  /// ayahs taken from elsewhere in the loaded range.
  ExamQuestion? _multipleChoice(
    List<QuranAyah> section,
    List<QuranAyah> all,
    Random rng,
  ) {
    final nextOf = <int, QuranAyah>{};
    for (var i = 0; i + 1 < all.length; i++) {
      if (all[i + 1].number == all[i].number + 1 &&
          all[i + 1].surahNumber == all[i].surahNumber) {
        nextOf[all[i].number] = all[i + 1];
      }
    }
    final candidates = section.where((a) => nextOf.containsKey(a.number)).toList();
    if (candidates.isEmpty) return null;
    final shown = candidates[rng.nextInt(candidates.length)];
    final correct = nextOf[shown.number]!;

    final pool = all
        .where((a) =>
            a.number != shown.number &&
            a.number != correct.number &&
            a.text != shown.text &&
            a.text != correct.text)
        .toList()
      ..shuffle(rng);
    final distractors = <QuranAyah>[];
    final seen = <String>{correct.text};
    for (final a in pool) {
      if (seen.add(a.text)) distractors.add(a);
      if (distractors.length == 2) break;
    }
    // Never invent options: if the range has too few real ayahs, skip.
    if (distractors.length < 2) return null;

    final options = [correct, ...distractors]..shuffle(rng);
    return ExamQuestion(
      order: 0,
      startGlobalAyah: shown.number,
      endGlobalAyah: correct.number,
      startSurah: shown.surahNumber,
      startAyah: shown.numberInSurah,
      endSurah: correct.surahNumber,
      endAyah: correct.numberInSurah,
      startText: shown.text,
      endText: correct.text,
      type: ExamQuestionType.multipleChoice,
      options: [for (final o in options) o.text],
      correctIndex: options.indexWhere((o) => o.number == correct.number),
    );
  }
}

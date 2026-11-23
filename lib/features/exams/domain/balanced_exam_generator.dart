import 'dart:math';

import 'package:rafiq/features/exams/domain/exam_models.dart';
import 'package:rafiq/features/quran/domain/entities/quran_entities.dart';

class BalancedExamGenerator {
  /// Splits the chosen range into balanced strata, then picks a random start
  /// inside each stratum. Questions are sorted by Quran order before returning.
  /// [targetPages] is approximate: a question ends at an ayah boundary on or
  /// after the requested page span, never in the middle of an ayah.
  List<ExamQuestion> generate({
    required List<QuranAyah> range,
    required int questionCount,
    required int targetPages,
    Set<String> previouslyAskedRanges = const {},
    bool excludePreviouslyAsked = false,
    Random? random,
  }) {
    if (range.isEmpty) throw ArgumentError('نطاق القرآن فارغ.');
    if (questionCount < 1) throw ArgumentError('عدد الأسئلة يجب أن يكون أكبر من صفر.');
    if (targetPages < 1) throw ArgumentError('مقدار السؤال غير صالح.');

    final ayahs = [...range]..sort((a, b) => a.number.compareTo(b.number));
    for (var i = 1; i < ayahs.length; i++) {
      if (ayahs[i].number <= ayahs[i - 1].number) {
        throw ArgumentError('بيانات الآيات تحتوي على تكرار أو ترتيب غير صحيح.');
      }
    }

    // Every question gets its own section of the selected range. This keeps
    // questions spread out and prevents one question from crossing into the
    // next question's section.
    final strata = _partition(ayahs.length, questionCount);
    final rng = random ?? Random.secure();
    final chosen = <ExamQuestion>[];

    for (final stratum in strata) {
      final candidates = <(int, int)>[];
      for (var i = stratum.$1; i < stratum.$2 - 1; i++) {
        final endIndex = _findEndIndex(
          ayahs,
          i,
          targetPages,
          maxEndIndex: stratum.$2 - 1,
        );

        // A recitation prompt must always have a distinct ending ayah.
        if (endIndex <= i) continue;

        final key = _rangeKey(ayahs[i].number, ayahs[endIndex].number);
        if (!excludePreviouslyAsked || !previouslyAskedRanges.contains(key)) {
          candidates.add((i, endIndex));
        }
      }

      if (candidates.isEmpty) {
        if (excludePreviouslyAsked) {
          throw StateError('لا توجد مواضع جديدة كافية بعد استبعاد الأسئلة السابقة.');
        }
        throw StateError(
          'النطاق المختار لا يتسع لعدد الأسئلة المطلوب. قلّل عدد الأسئلة أو اختر نطاقًا أكبر.',
        );
      }

      final selected = candidates[rng.nextInt(candidates.length)];
      final start = ayahs[selected.$1];
      final end = ayahs[selected.$2];
      chosen.add(ExamQuestion(
        order: 0,
        startGlobalAyah: start.number,
        endGlobalAyah: end.number,
        startSurah: start.surahNumber,
        startAyah: start.numberInSurah,
        endSurah: end.surahNumber,
        endAyah: end.numberInSurah,
        startText: start.text,
        endText: end.text,
      ));
    }

    chosen.sort((a, b) => a.startGlobalAyah.compareTo(b.startGlobalAyah));
    return [
      for (var i = 0; i < chosen.length; i++)
        ExamQuestion(
          order: i + 1,
          startGlobalAyah: chosen[i].startGlobalAyah,
          endGlobalAyah: chosen[i].endGlobalAyah,
          startSurah: chosen[i].startSurah,
          startAyah: chosen[i].startAyah,
          endSurah: chosen[i].endSurah,
          endAyah: chosen[i].endAyah,
          startText: chosen[i].startText,
          endText: chosen[i].endText,
        ),
    ];
  }

  static List<(int, int)> _partition(int length, int count) {
    // Each question needs at least two distinct ayahs.
    if (count > length ~/ 2) {
      throw StateError(
        'عدد الأسئلة كبير بالنسبة للنطاق. يجب أن يتوفر موضعان على الأقل لكل سؤال.',
      );
    }

    final result = <(int, int)>[];
    for (var i = 0; i < count; i++) {
      final start = (i * length) ~/ count;
      final end = ((i + 1) * length) ~/ count;
      result.add((start, end));
    }
    return result;
  }

  static int _findEndIndex(
    List<QuranAyah> ayahs,
    int start,
    int targetPages, {
    required int maxEndIndex,
  }) {
    final wantedPage = ayahs[start].page + targetPages - 1;
    var end = start;

    // Move to the final ayah on the target page (or the last ayah available
    // in this question's balanced section).
    while (end < maxEndIndex && ayahs[end + 1].page <= wantedPage) {
      end++;
    }

    // If the chosen start is already the final ayah on that page, include
    // the next ayah so the prompt never says "from ... to ..." the same ayah.
    if (end == start && end < maxEndIndex) {
      end++;
    }

    return end;
  }

  static String _rangeKey(int start, int end) => '$start:$end';
}

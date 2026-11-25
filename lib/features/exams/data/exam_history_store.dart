import 'dart:convert';

import 'package:rafiq/core/database/app_database.dart';
import 'package:rafiq/features/exams/domain/exam_models.dart';

/// A previous question that covers the same ayahs as a new one.
class PreviousQuestionMatch {
  const PreviousQuestionMatch({
    required this.examId,
    required this.examTitle,
    required this.date,
    required this.exact,
  });
  final String examId;
  final String examTitle;
  final DateTime date;

  /// true: same start and end ayah. false: the ranges overlap.
  final bool exact;
}

/// Saved exams and the "asked before" check. The check only informs the user;
/// it never blocks or changes a question, and nothing from it goes into
/// exported files.
class ExamHistoryStore {
  ExamHistoryStore(this._db);
  final AppDatabase _db;

  Future<void> save(ExamRecord exam) async {
    await _db.saveExamRow(
      id: exam.id,
      title: exam.title,
      scopeLabel: exam.scopeLabel,
      createdAt: exam.createdAt,
      json: jsonEncode(exam.toJson()),
      questions: [
        for (final q in exam.questions)
          {
            'position': q.order,
            'type': q.type.name,
            'startGlobal': q.startGlobalAyah,
            'endGlobal': q.endGlobalAyah,
          },
      ],
    );
  }

  Future<List<ExamRecord>> loadAll() async {
    final rows = await _db.getExamRows();
    return [
      for (final r in rows)
        ExamRecord.fromJson(
          Map<String, dynamic>.from(jsonDecode(r['json'] as String) as Map),
        ),
    ];
  }

  Future<void> delete(String examId) => _db.deleteExamRow(examId);

  /// For each question of [exam], the earlier saved questions that match it.
  /// The exam itself (same id) is ignored. Result key is the question order.
  Future<Map<int, List<PreviousQuestionMatch>>> findPrevious(ExamRecord exam) async {
    final saved = await _db.getExamQuestionRanges();
    final result = <int, List<PreviousQuestionMatch>>{};
    for (final q in exam.questions) {
      final matches = <PreviousQuestionMatch>[];
      for (final r in saved) {
        if (r['examId'] == exam.id) continue;
        final start = r['start'] as int;
        final end = r['end'] as int;
        final overlaps = q.startGlobalAyah <= end && start <= q.endGlobalAyah;
        if (!overlaps) continue;
        matches.add(PreviousQuestionMatch(
          examId: r['examId'] as String,
          examTitle: r['title'] as String,
          date: DateTime.parse(r['createdAt'] as String),
          exact: start == q.startGlobalAyah && end == q.endGlobalAyah,
        ));
      }
      if (matches.isNotEmpty) result[q.order] = matches;
    }
    return result;
  }
}

import 'package:rafiq/features/exams/domain/exam_models.dart';

class ExamHistory {
  const ExamHistory({
    required this.exams,
    required this.askedRanges,
  });

  final List<ExamRecord> exams;
  final Set<String> askedRanges;

  static Set<String> keysFromQuestions(Iterable<ExamQuestion> questions) =>
      questions.map((q) => '${q.startGlobalAyah}:${q.endGlobalAyah}').toSet();
}

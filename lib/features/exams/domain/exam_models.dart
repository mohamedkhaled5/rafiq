enum ExamCreationMode { balancedRandom, manual }

class ExamQuestion {
  const ExamQuestion({
    required this.order,
    required this.startGlobalAyah,
    required this.endGlobalAyah,
    required this.startSurah,
    required this.startAyah,
    required this.endSurah,
    required this.endAyah,
    required this.startText,
    required this.endText,
  });

  final int order;
  final int startGlobalAyah;
  final int endGlobalAyah;
  final int startSurah;
  final int startAyah;
  final int endSurah;
  final int endAyah;
  final String startText;
  final String endText;

  Map<String, Object?> toJson() => {
    'order': order,
    'startGlobalAyah': startGlobalAyah,
    'endGlobalAyah': endGlobalAyah,
    'startSurah': startSurah,
    'startAyah': startAyah,
    'endSurah': endSurah,
    'endAyah': endAyah,
    'startText': startText,
    'endText': endText,
  };

  factory ExamQuestion.fromJson(Map<String, dynamic> json) => ExamQuestion(
    order: json['order'] as int,
    startGlobalAyah: json['startGlobalAyah'] as int,
    endGlobalAyah: json['endGlobalAyah'] as int,
    startSurah: json['startSurah'] as int,
    startAyah: json['startAyah'] as int,
    endSurah: json['endSurah'] as int,
    endAyah: json['endAyah'] as int,
    startText: json['startText'] as String,
    endText: json['endText'] as String,
  );
}

class ExamRecord {
  const ExamRecord({
    required this.id,
    required this.title,
    required this.mode,
    required this.scopeLabel,
    required this.questions,
    required this.createdAt,
  });

  final String id;
  final String title;
  final ExamCreationMode mode;
  final String scopeLabel;
  final List<ExamQuestion> questions;
  final DateTime createdAt;

  Map<String, Object?> toJson() => {
    'id': id,
    'title': title,
    'mode': mode.name,
    'scopeLabel': scopeLabel,
    'questions': questions.map((q) => q.toJson()).toList(),
    'createdAt': createdAt.toIso8601String(),
  };

  factory ExamRecord.fromJson(Map<String, dynamic> json) => ExamRecord(
    id: json['id'] as String,
    title: json['title'] as String,
    mode: ExamCreationMode.values.byName(json['mode'] as String),
    scopeLabel: json['scopeLabel'] as String,
    questions: (json['questions'] as List)
        .map((e) => ExamQuestion.fromJson(Map<String, dynamic>.from(e as Map)))
        .toList(),
    createdAt: DateTime.parse(json['createdAt'] as String),
  );
}

enum MemorizationTaskType { newMemorization, recentRevision, distantRevision, preparation, weeklyRevision }

class MemorizationPlan {
  const MemorizationPlan({required this.id, required this.title,
    required this.startGlobalAyah, required this.endGlobalAyah,
    required this.createdAt, required this.updatedAt});
  final String id, title;
  final int startGlobalAyah, endGlobalAyah;
  final DateTime createdAt, updatedAt;
}

class MemorizationTask {
  const MemorizationTask({required this.id, required this.planId,
    required this.type, required this.startGlobalAyah,
    required this.endGlobalAyah, required this.dueAt, required this.isCompleted});
  final String id, planId;
  final MemorizationTaskType type;
  final int startGlobalAyah, endGlobalAyah;
  final DateTime dueAt;
  final bool isCompleted;
}

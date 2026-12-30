// نماذج الورد: كل خطة (plan) ليها سجل مستقل بيتحفظ في ملف صغير على الموبايل.
// كلها أرقام وتواريخ. مفيش أي نص قرآن بيتولّد أو بيتغيّر هنا.

const int wirdTotalPages = 604;
const int wirdTotalAyahs = 6236;

/// نوع الورد. كل نوع ليه هدف وسجل مستقل (مفيش خلط بين القراءة والحفظ...).
enum WirdKind { read, memorize, review, listen, khatma }

extension WirdKindX on WirdKind {
  String get label {
    switch (this) {
      case WirdKind.read:
        return 'ورد القراءة';
      case WirdKind.memorize:
        return 'ورد الحفظ';
      case WirdKind.review:
        return 'ورد المراجعة';
      case WirdKind.listen:
        return 'الورد الصوتي';
      case WirdKind.khatma:
        return 'ختمة القرآن';
    }
  }
}

/// طريقة تحديد الورد: صفحات، أجزاء، سور وآيات (نطاق).
enum WirdUnit { pages, juz, range }

/// وحدة مقدار الورد لما يكون بالأجزاء: ربع حزب، حزب، جزء.
/// الأرباع والأحزاب والأجزاء على حدود المصحف نفسها (شوف WirdPortions).
enum WirdPortionUnit { rub, hizb, juz }

extension WirdPortionUnitX on WirdPortionUnit {
  String get label {
    switch (this) {
      case WirdPortionUnit.rub:
        return 'ربع';
      case WirdPortionUnit.hizb:
        return 'حزب';
      case WirdPortionUnit.juz:
        return 'جزء';
    }
  }

  /// الوحدة دي كام ربع حزب (الحزب 4 أرباع، الجزء 8).
  int get quarters {
    switch (this) {
      case WirdPortionUnit.rub:
        return 1;
      case WirdPortionUnit.hizb:
        return 4;
      case WirdPortionUnit.juz:
        return 8;
    }
  }
}

WirdPortionUnit? wirdPortionUnitFromName(String? name) {
  if (name == null) return null;
  for (final u in WirdPortionUnit.values) {
    if (u.name == name) return u;
  }
  return null;
}

class WirdSession {
  WirdSession({required this.label, required this.amount});
  String label;
  int amount;

  Map<String, Object?> toJson() => {'label': label, 'amount': amount};
  factory WirdSession.fromJson(Map<String, dynamic> j) =>
      WirdSession(label: j['label'] as String, amount: j['amount'] as int);
}

/// تذكير. type: 'fixed' (كل يوم في الميعاد) أو 'ifNotDone' (بس لو الورد ما خلصش).
class WirdReminder {
  WirdReminder({
    required this.id,
    required this.label,
    required this.hour,
    required this.minute,
    this.type = 'fixed',
    this.enabled = true,
  });
  int id;
  String label;
  int hour;
  int minute;
  String type;
  bool enabled;

  Map<String, Object?> toJson() => {
    'id': id,
    'label': label,
    'hour': hour,
    'minute': minute,
    'type': type,
    'enabled': enabled,
  };
  factory WirdReminder.fromJson(Map<String, dynamic> j) => WirdReminder(
    id: j['id'] as int,
    label: j['label'] as String,
    hour: j['hour'] as int,
    minute: j['minute'] as int,
    type: (j['type'] as String?) ?? 'fixed',
    enabled: (j['enabled'] as bool?) ?? true,
  );
}

class WirdPlan {
  WirdPlan({
    required this.id,
    required this.name,
    required this.kind,
    required this.unit,
    required this.amount,
    required this.createdOn,
    this.juzAmount,
    this.rangeStart = 0,
    this.rangeEnd = 0,
    this.khatmaDays,
    this.khatmaStart,
    this.startPage = 1,
    List<WirdSession>? sessions,
    List<WirdReminder>? reminders,
    this.cursor = 0,
    this.cursorDay,
    this.colorIndex = 4,
    this.portionUnit,
    this.portionCount = 0,
    this.scopeUnit = '',
    this.scopeFrom = 0,
    this.scopeTo = 0,
    this.scopeStartPage = 0,
    this.scopeEndPage = 0,
    this.durationDays,
    this.startedOn,
    this.finishedOn,
    Map<String, Set<int>>? log,
    Set<int>? khatmaRead,
    Map<String, int>? targets,
  }) : sessions = sessions ?? <WirdSession>[],
       reminders = reminders ?? <WirdReminder>[],
       log = log ?? <String, Set<int>>{},
       khatmaRead = khatmaRead ?? <int>{},
       targets = targets ?? <String, int>{};

  String id;
  String name;
  WirdKind kind;
  WirdUnit unit;

  /// الهدف اليومي: صفحات (للصفحات والأجزاء والختمة)، أو عدد آيات النطاق.
  int amount;

  /// لو الوحدة أجزاء: عدد الأجزاء (0.5 أو 1 أو 2...) للعرض بس.
  double? juzAmount;

  /// مقدار الورد بالربع/الحزب/الجزء (null = الخطة بالصفحات أو خطة قديمة).
  WirdPortionUnit? portionUnit;

  /// كام وحدة في اليوم (ربعين = 2، حزب = 1...).
  int portionCount;

  /// نطاق الآيات (رقم الآية العام 1 إلى 6236) للوحدة range.
  int rangeStart;
  int rangeEnd;

  int? khatmaDays;
  String? khatmaStart;

  /// الصفحة اللي الورد بيبدأ منها (للصفحات والأجزاء والختمة). الورد بيمشي
  /// بالترتيب من هنا في كتل (كل كتلة = الهدف اليومي).
  int startPage;

  List<WirdSession> sessions;
  List<WirdReminder> reminders;

  /// آخر آية اتعلّمت "تمت القراءة حتى هنا" (رقم عام)، 0 لو مفيش.
  int cursor;

  /// اليوم اللي اتحط فيه المؤشر (مهم للنطاق اللي بيتكرر كل يوم).
  String? cursorDay;

  /// يوم (yyyy-mm-dd) -> الصفحات (أو الآيات للنطاق) اللي اتسجلت فيه.
  Map<String, Set<int>> log;

  /// كل الصفحات اللي اتسجلت خلاصها في الخطة (للصفحات والأجزاء والختمة).
  /// بيحدد الكتلة الحالية. (الاسم قديم، بيخدم كل الخطط غير النطاق.)
  Set<int> khatmaRead;

  /// تاريخ التغيير -> الهدف اليومي من اليوم ده (عشان السجل القديم يفضل صحيح).
  Map<String, int> targets;

  String createdOn;

  // ---------- الختمة ----------
  // لون العلامة المرجعية المرتبطة بالختمة (0..4).
  int colorIndex;

  /// نطاق الختمة زي ما اختاره المستخدم: 'juz' أو 'pages' أو 'surah'.
  /// فاضي = خطة قديمة من غير نطاق (بيتحسب بالكتل زي الأول).
  String scopeUnit;
  int scopeFrom;
  int scopeTo;

  /// نفس النطاق بالصفحات — ده اللي كل الحسابات بتشتغل عليه.
  int scopeStartPage;
  int scopeEndPage;

  /// مدة الختمة بالأيام (اختيارية: ممكن تكون محسوبة من الورد اليومي).
  int? durationDays;

  /// أول يوم في الختمة (yyyy-mm-dd).
  String? startedOn;

  /// يوم ما خلصت الختمة (yyyy-mm-dd)، أو null.
  String? finishedOn;

  /// الختمة ليها نطاق صفحات محدد.
  bool get hasScope => scopeStartPage > 0 && scopeEndPage >= scopeStartPage;

  /// الختمة اتختمت فعلًا.
  bool get isFinished => finishedOn != null;

  bool get isRange => unit == WirdUnit.range;
  bool get isKhatma => kind == WirdKind.khatma;
  String get unitWord => isRange ? 'آية' : 'صفحة';

  /// الخطة مقسومة بالربع/الحزب/الجزء على حدود المصحف (مش صفحات متساوية).
  bool get isPortioned =>
      portionUnit != null && portionCount > 0 && unit == WirdUnit.juz;

  /// اسم المقدار زي ما بيتعرض: ربع، ربعين، ثلاثة أرباع، حزب، جزء...
  String get portionName {
    final u = portionUnit;
    if (u == null || portionCount < 1) return '';
    final n = portionCount;
    switch (u) {
      case WirdPortionUnit.rub:
        if (n == 1) return 'ربع';
        if (n == 2) return 'ربعين';
        if (n == 3) return 'ثلاثة أرباع';
        return '$n أرباع';
      case WirdPortionUnit.hizb:
        if (n == 1) return 'حزب';
        if (n == 2) return 'حزبين';
        return '$n أحزاب';
      case WirdPortionUnit.juz:
        if (n == 1) return 'جزء';
        if (n == 2) return 'جزءان';
        return '$n أجزاء';
    }
  }

  /// الهدف اللي كان ساري في يوم معين.
  int targetFor(String day) {
    String? best;
    for (final k in targets.keys) {
      if (k.compareTo(day) <= 0 && (best == null || k.compareTo(best) > 0)) best = k;
    }
    return best == null ? amount : targets[best]!;
  }

  Map<String, Object?> toJson() => {
    'id': id,
    'name': name,
    'kind': kind.name,
    'unit': unit.name,
    'amount': amount,
    'juzAmount': juzAmount,
    'rangeStart': rangeStart,
    'rangeEnd': rangeEnd,
    'khatmaDays': khatmaDays,
    'khatmaStart': khatmaStart,
    'startPage': startPage,
    'sessions': [for (final s in sessions) s.toJson()],
    'reminders': [for (final r in reminders) r.toJson()],
    'cursor': cursor,
    'cursorDay': cursorDay,
    'log': {for (final e in log.entries) e.key: (e.value.toList()..sort())},
    'khatmaRead': khatmaRead.toList()..sort(),
    'targets': targets,
    'createdOn': createdOn,
    'colorIndex': colorIndex,
    'portionUnit': portionUnit?.name,
    'portionCount': portionCount,
    'scopeUnit': scopeUnit,
    'scopeFrom': scopeFrom,
    'scopeTo': scopeTo,
    'scopeStartPage': scopeStartPage,
    'scopeEndPage': scopeEndPage,
    'durationDays': durationDays,
    'startedOn': startedOn,
    'finishedOn': finishedOn,
  };

  factory WirdPlan.fromJson(Map<String, dynamic> j) {
    final log = <String, Set<int>>{};
    final rawLog = j['log'] as Map? ?? const {};
    for (final e in rawLog.entries) {
      log[e.key as String] = {for (final p in (e.value as List)) p as int};
    }
    final targets = <String, int>{};
    final rawT = j['targets'] as Map? ?? const {};
    for (final e in rawT.entries) {
      targets[e.key as String] = e.value as int;
    }
    return WirdPlan(
      id: j['id'] as String,
      name: j['name'] as String,
      kind: WirdKind.values.firstWhere((k) => k.name == j['kind'], orElse: () => WirdKind.read),
      unit: WirdUnit.values.firstWhere((u) => u.name == j['unit'], orElse: () => WirdUnit.pages),
      amount: j['amount'] as int,
      juzAmount: (j['juzAmount'] as num?)?.toDouble(),
      rangeStart: (j['rangeStart'] as int?) ?? 0,
      rangeEnd: (j['rangeEnd'] as int?) ?? 0,
      khatmaDays: j['khatmaDays'] as int?,
      khatmaStart: j['khatmaStart'] as String?,
      startPage: (j['startPage'] as int?) ?? 1,
      sessions: [
        for (final s in (j['sessions'] as List? ?? const []))
          WirdSession.fromJson(Map<String, dynamic>.from(s as Map)),
      ],
      reminders: [
        for (final r in (j['reminders'] as List? ?? const []))
          WirdReminder.fromJson(Map<String, dynamic>.from(r as Map)),
      ],
      cursor: (j['cursor'] as int?) ?? 0,
      cursorDay: j['cursorDay'] as String?,
      log: log,
      khatmaRead: {for (final p in (j['khatmaRead'] as List? ?? const [])) p as int},
      targets: targets,
      createdOn: (j['createdOn'] as String?) ?? '2000-01-01',
      colorIndex: (j['colorIndex'] as int?) ?? 4,
      portionUnit: wirdPortionUnitFromName(j['portionUnit'] as String?),
      portionCount: (j['portionCount'] as int?) ?? 0,
      scopeUnit: (j['scopeUnit'] as String?) ?? '',
      scopeFrom: (j['scopeFrom'] as int?) ?? 0,
      scopeTo: (j['scopeTo'] as int?) ?? 0,
      scopeStartPage: (j['scopeStartPage'] as int?) ?? 0,
      scopeEndPage: (j['scopeEndPage'] as int?) ?? 0,
      durationDays: j['durationDays'] as int?,
      startedOn: j['startedOn'] as String?,
      finishedOn: j['finishedOn'] as String?,
    );
  }
}

class WirdData {
  WirdData({List<WirdPlan>? plans, this.lastPlanId}) : plans = plans ?? <WirdPlan>[];
  List<WirdPlan> plans;
  String? lastPlanId;

  Map<String, Object?> toJson() => {
    'plans': [for (final p in plans) p.toJson()],
    'lastPlanId': lastPlanId,
  };

  factory WirdData.fromJson(Map<String, dynamic> j) => WirdData(
    plans: [
      for (final p in (j['plans'] as List? ?? const []))
        WirdPlan.fromJson(Map<String, dynamic>.from(p as Map)),
    ],
    lastPlanId: j['lastPlanId'] as String?,
  );
}

/// حالة يوم في سجل خطة.
enum WirdDayStatus { complete, partial, none, notStarted, future }

/// الآية اللي المستخدم داس عليها دوسة طويلة بقت فين بالنسبة لخطة ورد؟
/// ده اللي بيحدد شيب الورد في بطاقة الآية يسجّل ولا يقول للمستخدم إنها برّه.
enum WirdAyahFit {
  /// جوه الورد — ينفع نسجّل لحد الآية دي.
  inside,

  /// برّه حدود الورد.
  outside,

  /// الورد خلص خلاص (ختمة اتختمت، أو ورد صفحات اتقرأ كله).
  finished,

  /// جوه الورد بس الآية دي متسجلة قبل كده.
  alreadyRead,
}

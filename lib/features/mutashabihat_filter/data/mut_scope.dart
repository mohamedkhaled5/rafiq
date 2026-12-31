// نطاق المتشابهات: أساس واحد (سورة أو جزء أو صفحة) والمقارنة بيه (باقي
// القرآن أو نطاق تحدده).
//
// القاعدة: أي نتيجة تظهر لازم يكون فيها مكان جوه الأساس، وكل أعضائها جوه
// الأساس أو المقارنة. والأساس بيتشال من المقارنة أوتوماتيك عشان الكلام ما
// يتقارنش بنفسه.
//
// الملف ده بيانات بس: مابيلمسش المحركين ولا نص المصحف.

import 'package:rafiq/features/mutashabihat/data/mutashabihat_finder.dart';
import 'package:rafiq/features/quran/data/mushaf_atlas.dart';
import 'package:rafiq/features/quran/data/mushaf_words.dart';
import 'package:rafiq/features/similar_ayat/domain/similar_ayat_models.dart';

/// وحدة النطاق.
enum ScopeUnit { surah, juz, page }

/// أكبر رقم في كل وحدة (عدد السور والأجزاء والصفحات).
int scopeUnitMax(ScopeUnit u) => switch (u) {
  ScopeUnit.surah => 114,
  ScopeUnit.juz => 30,
  ScopeUnit.page => 604,
};

/// آية بمكانها في المصحف: السورة والآية والصفحة والجزء.
class ScopeMember {
  const ScopeMember(this.surah, this.ayah, this.page, this.juz);

  final int surah, ayah, page, juz;

  int get id => surah * 1000 + ayah;
}

/// النطاق اللي اختاره المستخدم.
class MutScope {
  const MutScope({
    required this.baseUnit,
    required this.baseValue,
    required this.targetAll,
    required this.targetUnit,
    required this.targetFrom,
    required this.targetTo,
    this.includeInsideBase = false,
  });

  /// الأساس: سورة أو جزء أو صفحة، واحدة بس.
  final ScopeUnit baseUnit;
  final int baseValue;

  /// true: يقارن مع باقي القرآن. false: مع النطاق من [targetFrom] لـ [targetTo].
  final bool targetAll;
  final ScopeUnit targetUnit;

  /// طرفي النطاق زي ما اتكتبوا. الترتيب مابيفرقش في النتيجة.
  final int targetFrom;
  final int targetTo;

  /// يعرض كمان المتشابه اللي كله جوه الأساس نفسه.
  final bool includeInsideBase;

  int get rangeLow => targetFrom <= targetTo ? targetFrom : targetTo;
  int get rangeHigh => targetFrom <= targetTo ? targetTo : targetFrom;

  MutScope copyWith({
    ScopeUnit? baseUnit,
    int? baseValue,
    bool? targetAll,
    ScopeUnit? targetUnit,
    int? targetFrom,
    int? targetTo,
    bool? includeInsideBase,
  }) => MutScope(
    baseUnit: baseUnit ?? this.baseUnit,
    baseValue: baseValue ?? this.baseValue,
    targetAll: targetAll ?? this.targetAll,
    targetUnit: targetUnit ?? this.targetUnit,
    targetFrom: targetFrom ?? this.targetFrom,
    targetTo: targetTo ?? this.targetTo,
    includeInsideBase: includeInsideBase ?? this.includeInsideBase,
  );
}

/// أسماء السور والأجزاء والصفحات، وبيحوّل آية لعضو في المصحف.
/// البيانات كلها من ملفات المصحف المحفوظة في التطبيق (بدون إنترنت).
class MutScopeData {
  MutScopeData._(this.surahNames, this._juzOf, this._juzStart, this._pageSurahs);

  final Map<int, String> surahNames;
  final Map<int, int> _juzOf; // سورة*1000+آية -> جزء
  final Map<int, String> _juzStart; // جزء -> أول آية فيه
  final Map<int, List<String>> _pageSurahs; // صفحة -> السور اللي فيها

  static Future<MutScopeData>? _loading;

  static Future<MutScopeData> load() => _loading ??= _load();

  static Future<MutScopeData> _load() async {
    // كل حاجة هنا من فهرس المصحف (atlas.qva): أسماء السور، الجزء اللي فيه كل
    // آية، أول آية في كل جزء، والسور اللي في كل صفحة. مفيش أي داعي لتحميل
    // كلمات المصحف الـ 77,432 علشان نعرف اسم سورة أو جزء.
    final atlas = await MushafAtlas.load();
    final names = <int, String>{for (final s in atlas.surahs) s.number: s.name};
    final juzOf = atlas.juzByAyah;
    final juzStart = <int, String>{};
    for (var juz = 1; juz <= 30; juz++) {
      final start = atlas.firstAyahOfJuz(juz);
      if (start != null) juzStart[juz] = '${names[start.$1] ?? ''} ${start.$2}';
    }
    final pageSurahs = <int, List<String>>{};
    for (var page = 1; page <= MushafWordData.pageCount; page++) {
      final list = atlas.surahsOfPage(page);
      if (list.isNotEmpty) pageSurahs[page] = [for (final s in list) s.name];
    }
    return MutScopeData._(names, juzOf, juzStart, pageSurahs);
  }

  int juzOfAyah(int surah, int ayah) => _juzOf[surah * 1000 + ayah] ?? 0;

  ScopeMember member(int surah, int ayah, int page) =>
      ScopeMember(surah, ayah, page, juzOfAyah(surah, ayah));

  /// اسم الوحدة في الكلام: سورة / جزء / صفحة.
  String unitName(ScopeUnit u) => switch (u) {
    ScopeUnit.surah => 'سورة',
    ScopeUnit.juz => 'جزء',
    ScopeUnit.page => 'صفحة',
  };

  /// الاسم اللي يتكتب في القوايم والملخص: الاسم جنب الرقم للسور.
  String label(ScopeUnit u, int n) => switch (u) {
    ScopeUnit.surah => '${surahNames[n] ?? ''} ($n)',
    ScopeUnit.juz => 'جزء $n',
    ScopeUnit.page => 'صفحة $n',
  };

  /// تلميح تحت الرقم: أول آية في الجزء، أو سور الصفحة.
  String? hint(ScopeUnit u, int n) => switch (u) {
    ScopeUnit.surah => null,
    ScopeUnit.juz => _juzStart[n] == null ? null : 'من ${_juzStart[n]}',
    ScopeUnit.page =>
      (_pageSurahs[n] == null || _pageSurahs[n]!.isEmpty)
          ? null
          : _pageSurahs[n]!.join(' / '),
  };

  /// وصف النطاق في سطر واحد فوق النتائج.
  String describe(MutScope s) {
    final base = s.baseUnit == ScopeUnit.surah
        ? 'سورة ${label(s.baseUnit, s.baseValue)}'
        : label(s.baseUnit, s.baseValue);
    final target = s.targetAll
        ? 'باقي القرآن'
        : 'من ${label(s.targetUnit, s.targetFrom)} إلى ${label(s.targetUnit, s.targetTo)}';
    return '$base ⇄ $target';
  }
}

/// بيحكم على أي آية: جوه الأساس، ولا جوه المقارنة، ولا برّه الاتنين.
class MutScopeResolver {
  MutScopeResolver(this.data, this.scope);

  final MutScopeData data;
  final MutScope scope;

  bool inBase(ScopeMember m) => switch (scope.baseUnit) {
    ScopeUnit.surah => m.surah == scope.baseValue,
    ScopeUnit.juz => m.juz == scope.baseValue,
    ScopeUnit.page => m.page == scope.baseValue,
  };

  /// هل الآية جوه النطاق المختار؟ (من غير ما نشيل الأساس)
  bool inRange(ScopeMember m) => switch (scope.targetUnit) {
    ScopeUnit.surah =>
      m.surah >= scope.rangeLow && m.surah <= scope.rangeHigh,
    ScopeUnit.juz => m.juz >= scope.rangeLow && m.juz <= scope.rangeHigh,
    ScopeUnit.page => m.page >= scope.rangeLow && m.page <= scope.rangeHigh,
  };

  /// المقارنة: باقي القرآن (كل حاجة برّه الأساس) أو النطاق من غير الأساس.
  bool inTarget(ScopeMember m) =>
      scope.targetAll ? !inBase(m) : (inRange(m) && !inBase(m));

  /// الآية داخلة في البحث (أساس أو مقارنة).
  bool inEither(ScopeMember m) => inBase(m) || inTarget(m);

  /// القاعدة: النتيجة تظهر لو فيها مكان جوه الأساس، وكل أعضائها جوه الأساس أو
  /// المقارنة، وفيه مكان جوه المقارنة إلا لو مفتاح «جوه الأساس» مفتوح.
  bool shows(Iterable<ScopeMember> members) {
    var hasBase = false;
    var hasTarget = false;
    for (final m in members) {
      final b = inBase(m);
      final t = inTarget(m);
      if (!b && !t) return false;
      if (b) hasBase = true;
      if (t) hasTarget = true;
    }
    if (!hasBase) return false;
    return hasTarget || scope.includeInsideBase;
  }

  /// يختار المجموعة اللي متكررة لو كل أعضائها عدّوا القاعدة.
  bool showsAyahs(Iterable<SimilarAyah> ayahs) =>
      shows([for (final a in ayahs) data.member(a.surah, a.ayah, a.page)]);
}

/// فلتر عبارات المتشابهات المكررة (100%). الكلمات نفسها بتكون اتقصّرت على
/// الأساس والمقارنة قبل الحساب، فهنا بنشوف بس هل العبارة ليها مكان في الأساس.
List<MutGroup> filterMutGroups(MutResult r, MutScopeResolver s) {
  final out = <MutGroup>[];
  for (final g in r.groups) {
    final members = [
      for (final i in g.starts)
        s.data.member(r.words[i].surah, r.words[i].ayah, r.words[i].page),
    ];
    if (!s.shows(members)) continue;
    out.add(g);
  }
  return out;
}

/// فلتر أزواج المتشابهات الجزئية.
List<SimilarPair> filterSimilarPairs(List<SimilarPair> pairs, MutScopeResolver s) {
  return [
    for (final p in pairs)
      if (s.showsAyahs([p.a, p.b])) p,
  ];
}

/// فلتر مجموعات المتشابهات الجزئية.
List<SimilarGroup> filterSimilarGroups(
  List<SimilarGroup> groups,
  MutScopeResolver s,
) {
  return [
    for (final g in groups)
      if (s.showsAyahs(g.ayahs)) g,
  ];
}

/// تلميح اسم تحت خانات «من/إلى» في شريط النطاق القديم.
/// [scope]: 1 سور، 2 أجزاء، 3 صفحات (نفس ترتيب الشاشتين).
String? scopeRangeHint(MutScopeData? d, int scope, String text) {
  if (d == null || scope < 1 || scope > 3) return null;
  final n = int.tryParse(text.trim());
  if (n == null) return null;
  final unit = scope == 1
      ? ScopeUnit.surah
      : (scope == 2 ? ScopeUnit.juz : ScopeUnit.page);
  if (n < 1 || n > scopeUnitMax(unit)) return null;
  return d.label(unit, n);
}

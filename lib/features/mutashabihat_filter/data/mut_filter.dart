// فلتر متقدم فوق نتائج شاشتي المتشابهات (العبارات المكررة والجزئية).
// ما بيغيّرش المحركين ولا أي نص: بيخفي بس النتائج اللي مش مطلوبة.
//
// الفكرة: الطرف الأول (سور/أجزاء/صفحات) = اللي بتدرسه. الطرف الثاني = اللي
// بتقارن بيه (كل القرآن أو نطاق تاني). النتيجة تظهر لو ليها مكان في الأول
// ومكان تاني في الثاني.

import 'package:rafiq/features/mutashabihat/data/mutashabihat_finder.dart';
import 'package:rafiq/features/quran/data/offline_quran_data.dart';
import 'package:rafiq/features/similar_ayat/domain/similar_ayat_models.dart';

enum FUnit { all, surah, juz, page }

int fMax(FUnit u) => switch (u) {
      FUnit.all => 0,
      FUnit.surah => 114,
      FUnit.juz => 30,
      FUnit.page => 604,
    };

/// مكان في المصحف (آية).
class FMember {
  const FMember(this.surah, this.ayah, this.page, this.juz);
  final int surah, ayah, page, juz;
}

class FRange {
  const FRange(this.unit, this.values);
  const FRange.all()
      : unit = FUnit.all,
        values = const <int>{};

  final FUnit unit;
  final Set<int> values;

  bool contains(FMember m) => switch (unit) {
        FUnit.all => true,
        FUnit.surah => values.contains(m.surah),
        FUnit.juz => values.contains(m.juz),
        FUnit.page => values.contains(m.page),
      };

  /// الأرقام المختارة كمتتاليات: [[2,4],[7,7]].
  List<List<int>> runs() {
    final sorted = values.toList()..sort();
    final out = <List<int>>[];
    for (final n in sorted) {
      if (out.isNotEmpty && out.last[1] == n - 1) {
        out.last[1] = n;
      } else {
        out.add([n, n]);
      }
    }
    return out;
  }
}

class MutFilterState {
  const MutFilterState({required this.a, required this.b, required this.includeInternal});

  final FRange a;
  final FRange b;

  /// يعرض كمان العبارة لو اتكررت جوه الطرف الأول نفسه.
  final bool includeInternal;

  bool get isActive => a.values.isNotEmpty;

  /// أرقام الأعضاء اللي هتتعرض (أو null لو النتيجة كلها تتخفى).
  List<int>? keep(List<FMember> members) {
    final inA = <int>[];
    final inB = <int>[];
    for (var i = 0; i < members.length; i++) {
      if (a.contains(members[i])) {
        inA.add(i);
      } else if (b.contains(members[i])) {
        inB.add(i);
      }
    }
    if (inA.isEmpty) return null;
    if (inB.isEmpty && !(includeInternal && inA.length >= 2)) return null;
    return [...inA, ...inB]..sort();
  }
}

/// بيانات الأسماء (من بيانات المصحف المحفوظة في التطبيق).
class MutFilterData {
  MutFilterData._(this.surahNames, this.juzOf, this._juzStart, this._pageSurah);

  final Map<int, String> surahNames;
  final Map<int, int> juzOf; // surah*1000+ayah -> juz
  final Map<int, String> _juzStart;
  final Map<int, String> _pageSurah;

  static Future<MutFilterData>? _loading;

  static Future<MutFilterData> load() => _loading ??= _load();

  static Future<MutFilterData> _load() async {
    final q = await OfflineQuranData.load();
    final names = <int, String>{for (final s in q.surahs) s.number: s.name};
    final juzOf = <int, int>{};
    final juzStart = <int, String>{};
    final pageSurah = <int, String>{};
    for (final a in q.ayahs) {
      juzOf[a.surahNumber * 1000 + a.numberInSurah] = a.juz;
      juzStart.putIfAbsent(a.juz, () => '${a.surahName} ${a.numberInSurah}');
      pageSurah.putIfAbsent(a.page, () => a.surahName);
    }
    return MutFilterData._(names, juzOf, juzStart, pageSurah);
  }

  FMember member(int surah, int ayah, int page) => FMember(surah, ayah, page, juzOf[surah * 1000 + ayah] ?? 0);

  String surahLabel(int n) => '$n • ${surahNames[n] ?? ''}'.trim();

  String label(FUnit u, int n) => switch (u) {
        FUnit.all => '',
        FUnit.surah => surahLabel(n),
        FUnit.juz => 'جزء $n (من ${_juzStart[n] ?? ''})',
        FUnit.page => 'صفحة $n (${_pageSurah[n] ?? ''})',
      };
}

/// تلميح اسم تحت خانات "من/إلى" في الشاشتين القديمتين.
/// [scope]: 1 سور، 2 أجزاء، 3 صفحات (نفس ترتيب الشاشتين).
String? mutRangeHint(MutFilterData? d, int scope, String text) {
  if (d == null || scope < 1 || scope > 3) return null;
  final n = int.tryParse(text.trim());
  if (n == null) return null;
  final unit = scope == 1 ? FUnit.surah : (scope == 2 ? FUnit.juz : FUnit.page);
  if (n < 1 || n > fMax(unit)) return null;
  return d.label(unit, n);
}

/// فلتر العبارات المكررة (الشاشة الأولى). بيبني مجموعات جديدة ولا يلمس القديمة.
List<MutGroup> filterMutGroups(MutResult r, MutFilterState f, MutFilterData d) {
  final out = <MutGroup>[];
  for (final g in r.groups) {
    final members = [
      for (final s in g.starts) d.member(r.words[s].surah, r.words[s].ayah, r.words[s].page),
    ];
    final keep = f.keep(members);
    if (keep == null) continue;
    out.add(MutGroup(phrase: g.phrase, starts: [for (final i in keep) g.starts[i]], length: g.length));
  }
  return out;
}

FMember _ayahMember(SimilarAyah a, MutFilterData d) => d.member(a.surah, a.ayah, a.page);

/// فلتر مجموعات المتشابهات الجزئية: المجموعة بتظهر كاملة أو بتختفي.
List<SimilarGroup> filterSimilarGroups(List<SimilarGroup> groups, MutFilterState f, MutFilterData d) {
  return [
    for (final g in groups)
      if (f.keep([for (final a in g.ayahs) _ayahMember(a, d)]) != null) g,
  ];
}

/// فلتر أزواج المتشابهات الجزئية.
List<SimilarPair> filterSimilarPairs(List<SimilarPair> pairs, MutFilterState f, MutFilterData d) {
  return [
    for (final p in pairs)
      if (f.keep([_ayahMember(p.a, d), _ayahMember(p.b, d)]) != null) p,
  ];
}

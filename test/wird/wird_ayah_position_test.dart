// اختبار الموضع بالآية: لما تقف في نص صفحة (زي الأنعام 149 أو 155) الموضع
// والتظليل الأخضر يبقوا على الآية اللي بعد اللي وقفت عندها، مش على أول آية
// في الصفحة اللي بعدها.
//
// المصحف الوهمي هنا بنفس شكل الصفحات الحقيقي حوالين الأنعام 149 و155:
// صفحة 1 = الآيات 1..151، صفحة 2 = 152..157، صفحة 3 = 158..163.
// (المصحف الحقيقي: 149 في صفحة 148 اللي آخرها 151، والصفحة اللي بعدها تبدأ 152؛
// و155 في صفحة 149 اللي آخرها 157، والصفحة اللي بعدها تبدأ 158.)

import 'package:flutter_test/flutter_test.dart';
import 'package:rafiq/features/quran/domain/entities/quran_entities.dart';
import 'package:rafiq/features/wird/data/wird_models.dart';
import 'package:rafiq/features/wird/data/wird_quran.dart';
import 'package:rafiq/features/wird/data/wird_store.dart';

WirdQuran _fakeQuran() {
  final lastOfPage = List<int>.filled(wirdTotalPages + 2, 0);
  lastOfPage[1] = 151;
  lastOfPage[2] = 157;
  lastOfPage[3] = 163;
  var next = 164;
  for (var p = 4; p <= wirdTotalPages; p++) {
    lastOfPage[p] = next + 4;
    next += 5;
  }

  final pageOf = List<int>.filled(wirdTotalAyahs + 2, 1);
  for (var a = 1; a <= wirdTotalAyahs; a++) {
    if (a <= 151) {
      pageOf[a] = 1;
    } else if (a <= 157) {
      pageOf[a] = 2;
    } else if (a <= 163) {
      pageOf[a] = 3;
    } else {
      pageOf[a] = 4 + (a - 164) ~/ 5;
    }
  }

  return WirdQuran.fake(
    surahs: const <Surah>[],
    pageOfAyah: pageOf,
    firstAyahOfSurah: List<int>.filled(116, 1),
    lastOfAyahOfPage: lastOfPage,
  );
}

WirdPlan _khatma({int dailyPages = 3}) => WirdPlan(
  id: 'k1',
  name: 'ختمتي',
  kind: WirdKind.khatma,
  unit: WirdUnit.pages,
  amount: dailyPages,
  createdOn: WirdStore.todayKey(),
  scopeUnit: 'pages',
  scopeFrom: 1,
  scopeTo: 3,
  scopeStartPage: 1,
  scopeEndPage: 3,
  durationDays: 1,
  startedOn: WirdStore.todayKey(),
);

WirdPlan _pagesWird({int amount = 1}) => WirdPlan(
  id: 'p1',
  name: 'ورد الصفحات',
  kind: WirdKind.read,
  unit: WirdUnit.pages,
  amount: amount,
  createdOn: WirdStore.todayKey(),
  startPage: 1,
);

/// نفس اللي [WirdStore.applyMark] بيعمله، من غير لمس الملفات
/// (applyMark بينادي save، والاختبارات مالهاش فولدر تطبيق).
void _mark(WirdPlan p, WirdQuran q, int global) {
  final m = WirdStore.previewUntil(p, q, global);
  p.khatmaRead.addAll(m.items);
  p.log.putIfAbsent(WirdStore.todayKey(), () => <int>{}).addAll(m.items);
  if (m.moveCursor) {
    p.cursor = m.cursor;
    p.cursorDay = WirdStore.todayKey();
  }
}

void main() {
  final q = _fakeQuran();

  group('الوقوف في نص صفحة — الأنعام 149', () {
    test('الصفحة اللي فيها 149 آخرها 151، والصفحة اللي بعدها تبدأ 152', () {
      expect(q.pageOfAyah(149), 1);
      expect(q.lastAyahOfPage(1), 151);
      expect(q.firstAyahOfPage(2), 152);
    });

    test('الموضع بعد التسجيل 150 مش 152', () {
      final p = _khatma();
      _mark(p, q, 149);
      expect(p.cursor, 149);
      // الموضع بالصفحة بقى الصفحة 2 (زي الأول)…
      expect(WirdStore.positionPage(p), 2);
      // …بس الموضع اللي بيتعرض («واقف عند») لازم يبقى الآية اللي بعد 149.
      expect(WirdStore.firstUnreadAyah(p, q), 150);
    });

    test('التظليل الأخضر بيتحرك: من 1 لـ150، والنهاية زي ما هي', () {
      final p = _khatma();
      expect(WirdStore.portionEdges(p, q), <int>[1, 163]);
      _mark(p, q, 149);
      expect(WirdStore.portionEdges(p, q), <int>[150, 163]);
    });

    test('الآيات اللي بعد 149 لسه ما اتقريتش — ينفع تتسجل', () {
      final p = _khatma();
      _mark(p, q, 149);
      expect(WirdStore.fitOf(p, q, 149), WirdAyahFit.alreadyRead);
      expect(WirdStore.fitOf(p, q, 150), WirdAyahFit.inside);
      expect(WirdStore.fitOf(p, q, 151), WirdAyahFit.inside);
    });
  });

  group('الوقوف في نص صفحة — الأنعام 155', () {
    test('الموضع بعد التسجيل 156 مش 158', () {
      final p = _khatma();
      _mark(p, q, 149);
      _mark(p, q, 155);
      expect(p.cursor, 155);
      expect(WirdStore.positionPage(p), 3);
      expect(q.firstAyahOfPage(3), 158);
      expect(WirdStore.firstUnreadAyah(p, q), 156);
      expect(WirdStore.portionEdges(p, q), <int>[156, 163]);
    });

    test('نفس الحالة من غير تسجيل 149 الأول', () {
      final p = _khatma();
      _mark(p, q, 155);
      expect(WirdStore.firstUnreadAyah(p, q), 156);
    });
  });

  group('ورد الصفحات (مش ختمة)', () {
    test('149 في نص الصفحة: التظليل يبدأ من 150 والنهاية آخر الصفحة', () {
      final p = _pagesWird(amount: 1);
      _mark(p, q, 149);
      // مفيش صفحة اتقفلت (149 مش آخر آية في صفحتها)، فالكتلة لسه الصفحة 1.
      expect(WirdStore.currentBlock(p), <int>[1]);
      expect(WirdStore.firstUnreadAyah(p, q), 150);
      expect(WirdStore.portionEdges(p, q), <int>[150, 151]);
    });

    test('151 (آخر آية في الصفحة): الصفحة تقفل والموضع يبقى 152', () {
      final p = _pagesWird(amount: 1);
      _mark(p, q, 151);
      expect(WirdStore.currentBlock(p), <int>[2]);
      expect(WirdStore.firstUnreadAyah(p, q), 152);
    });
  });

  group('مفيش موضع محفوظ', () {
    test('ختمة جديدة من غير مؤشر: البداية أول آية في أول نصيب', () {
      final p = _khatma();
      expect(WirdStore.firstUnreadAyah(p, q), 1);
      expect(WirdStore.portionEdges(p, q), <int>[1, 163]);
    });

    test('لو المؤشر اترجع (تراجع): البداية تبقى أول آية في الصفحة', () {
      final p = _khatma();
      _mark(p, q, 149);
      p.cursor = 0;
      p.cursorDay = null;
      expect(WirdStore.firstUnreadAyah(p, q), 1);
    });
  });

  group('ورد النطاق زي ما هو', () {
    test('الوقوف عند 15 في نطاق 11..20: البداية 16 والنهاية 20', () {
      final p = WirdPlan(
        id: 'r1',
        name: 'نطاق',
        kind: WirdKind.read,
        unit: WirdUnit.range,
        amount: 10,
        createdOn: WirdStore.todayKey(),
        rangeStart: 11,
        rangeEnd: 20,
      );
      p.cursor = 15;
      p.cursorDay = WirdStore.todayKey();
      expect(WirdStore.firstUnreadAyah(p, q), 16);
      expect(WirdStore.portionEdges(p, q), <int>[16, 20]);
    });
  });

  // كارت الختمة بيعرض «واقف عند» بالآية، وزرار «افتح» لازم يفتح صفحة الآية
  // دي. قبل كده كان بيفتح أول صفحة لسه ما اتسجلتش، ولو الوقوف في نص صفحة
  // متسجلة كان بيفتح الصفحة اللي بعدها.
  group('صفحة زرار «افتح» في كارت الختمة', () {
    test('وقوف في نص الصفحة: الزرار يفتح صفحة الآية اللي واقف عندها', () {
      final p = _khatma();
      _mark(p, q, 149);
      // الموضع بالصفحات بقى 2، لكن اللي واقف عنده (150) لسه في صفحة 1.
      expect(WirdStore.positionPage(p), 2);
      expect(WirdStore.firstUnreadAyah(p, q), 150);
      expect(WirdStore.positionAyahPage(p, q), 1);
    });

    test('آخر آية في الصفحة: الزرار يفتح الصفحة اللي بعدها', () {
      final p = _khatma();
      _mark(p, q, 151);
      expect(WirdStore.firstUnreadAyah(p, q), 152);
      expect(WirdStore.positionPage(p), 2);
      expect(WirdStore.positionAyahPage(p, q), 2);
    });

    test('أول آية في الصفحة: الزرار يفتح صفحتها هي', () {
      final p = _khatma();
      _mark(p, q, 151);
      _mark(p, q, 152);
      expect(WirdStore.firstUnreadAyah(p, q), 153);
      expect(q.pageOfAyah(153), 2);
      expect(WirdStore.positionAyahPage(p, q), 2);
    });

    test('آخر آية في النطاق: صفحة آخر نصيب', () {
      final p = _khatma();
      _mark(p, q, 162);
      expect(WirdStore.firstUnreadAyah(p, q), 163);
      expect(q.pageOfAyah(163), 3);
      expect(WirdStore.positionAyahPage(p, q), 3);
    });
  });
}

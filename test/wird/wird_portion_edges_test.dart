// اختبار أطراف الورد الحالي: أول آية وآخر آية في النصيب اللي المستخدم واقف
// عنده (اللي بيتظللوا بالأخضر في المصحف).
// أرقام بس — مفيش ملفات ولا واجهة.

import 'package:flutter_test/flutter_test.dart';
import 'package:rafiq/features/quran/domain/entities/quran_entities.dart';
import 'package:rafiq/features/wird/data/wird_models.dart';
import 'package:rafiq/features/wird/data/wird_quran.dart';
import 'package:rafiq/features/wird/data/wird_store.dart';

/// مصحف وهمي: كل صفحة 5 آيات، فالصفحة 1 من الآية 1 لـ5، والصفحة 2 من 6 لـ10،
/// والصفحة 3 من 11 لـ15... وهكذا.
WirdQuran _fakeQuran() {
  final lastOfPage = List<int>.filled(wirdTotalPages + 2, 0);
  for (var p = 1; p <= wirdTotalPages; p++) {
    lastOfPage[p] = p * 5;
  }
  return WirdQuran.fake(
    surahs: const <Surah>[],
    pageOfAyah: List<int>.filled(wirdTotalAyahs + 2, 1),
    firstAyahOfSurah: List<int>.filled(116, 1),
    lastOfAyahOfPage: lastOfPage,
  );
}

WirdPlan _khatma({
  required int dailyPages,
  int scopeStartPage = 1,
  int scopeEndPage = 30,
}) => WirdPlan(
  id: 'k1',
  name: 'ختمة',
  kind: WirdKind.khatma,
  unit: WirdUnit.pages,
  amount: dailyPages,
  createdOn: WirdStore.todayKey(),
  scopeUnit: 'pages',
  scopeFrom: scopeStartPage,
  scopeTo: scopeEndPage,
  scopeStartPage: scopeStartPage,
  scopeEndPage: scopeEndPage,
  durationDays: 6,
  startedOn: WirdStore.todayKey(),
);

void main() {
  final q = _fakeQuran();

  group('الختمة', () {
    test('أول نصيب: أول آية في أول صفحة، وآخر آية في آخر صفحة', () {
      final p = _khatma(dailyPages: 5);
      // النصيب = الصفحات 1..5، يعني الآيات 1..25.
      expect(WirdStore.portionEdges(p, q), <int>[1, 25]);
    });

    test('بعد ما يقفل نصيب، الأطراف تمشي مع النصيب اللي بعده', () {
      final p = _khatma(dailyPages: 5);
      p.khatmaRead.addAll(<int>{1, 2, 3, 4, 5});
      // النصيب بقى الصفحات 6..10، يعني الآيات 26..50.
      expect(WirdStore.portionEdges(p, q), <int>[26, 50]);
    });

    test('نصيب صفحة واحدة: بدايته ونهايته في نفس الصفحة', () {
      final p = _khatma(dailyPages: 1);
      // صفحة واحدة = 5 آيات، من غير ما يتكرر أي طرف.
      expect(WirdStore.portionEdges(p, q), <int>[1, 5]);
    });

    test('ختمة خلصت: مفيش أطراف', () {
      final p = _khatma(dailyPages: 5);
      p.khatmaRead.addAll(<int>{for (var pg = 1; pg <= 30; pg++) pg});
      expect(WirdStore.portionEdges(p, q), isEmpty);
    });
  });

  group('الورد بالصفحات', () {
    test('الكتلة الحالية: من أول آية في أول صفحة لآخر آية في آخر صفحة', () {
      final p = WirdPlan(
        id: 'p1',
        name: 'ورد',
        kind: WirdKind.read,
        unit: WirdUnit.pages,
        amount: 3,
        createdOn: WirdStore.todayKey(),
        startPage: 1,
      );
      // 3 صفحات = الآيات 1..15.
      expect(WirdStore.portionEdges(p, q), <int>[1, 15]);
    });
  });

  group('ورد النطاق', () {
    WirdPlan rangePlan() => WirdPlan(
      id: 'r1',
      name: 'نطاق',
      kind: WirdKind.read,
      unit: WirdUnit.range,
      amount: 10,
      createdOn: WirdStore.todayKey(),
      rangeStart: 1,
      rangeEnd: 10,
    );

    test('النطاق كله هو النصيب', () {
      expect(WirdStore.portionEdges(rangePlan(), q), <int>[1, 10]);
    });

    test('لو وقف في النص النهارده، البداية تبقى أول آية لسه ما اتقريتش', () {
      final p = rangePlan();
      p.cursor = 4;
      p.cursorDay = WirdStore.todayKey();
      expect(WirdStore.portionEdges(p, q), <int>[5, 10]);
    });

    test('لو نطاق النهارده اتقرأ خلاص، مفيش نصيب حالي', () {
      final p = rangePlan();
      p.log[WirdStore.todayKey()] = <int>{for (var a = 1; a <= 10; a++) a};
      expect(WirdStore.portionEdges(p, q), isEmpty);
    });
  });
}

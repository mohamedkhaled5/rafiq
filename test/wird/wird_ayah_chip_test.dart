// اختبار شيب الورد في بطاقة الآية: الآية اللي المستخدم داس عليها دوسة طويلة
// جوه الورد (يتسجل) ولا برّه (يقول له وميسجلش) ولا متسجلة قبل كده.
// أرقام بس — مفيش ملفات ولا واجهة.

import 'package:flutter_test/flutter_test.dart';
import 'package:rafiq/features/quran/domain/entities/quran_entities.dart';
import 'package:rafiq/features/wird/data/wird_models.dart';
import 'package:rafiq/features/wird/data/wird_quran.dart';
import 'package:rafiq/features/wird/data/wird_store.dart';

/// مصحف وهمي: كل صفحة 5 آيات، وكل سورة 5 آيات.
/// الآيات 1..5 = صفحة 1، 6..10 = صفحة 2، 11..15 = صفحة 3 ... وهكذا.
WirdQuran _fakeQuran() {
  final pageOf = List<int>.filled(wirdTotalAyahs + 2, 1);
  final lastOfPage = List<int>.filled(wirdTotalPages + 2, 0);
  for (var a = 1; a <= wirdTotalAyahs; a++) {
    pageOf[a] = ((a - 1) ~/ 5) + 1;
  }
  for (var p = 1; p <= wirdTotalPages; p++) {
    lastOfPage[p] = p * 5;
  }
  final firstOfSurah = List<int>.filled(116, 1);
  for (var s = 1; s <= 114; s++) {
    firstOfSurah[s] = (s - 1) * 5 + 1;
  }
  final surahs = <Surah>[
    for (var s = 1; s <= 114; s++)
      Surah(
        number: s,
        name: 'س$s',
        englishName: 'S$s',
        englishNameTranslation: 'S$s',
        numberOfAyahs: 5,
        revelationType: 'مكية',
      ),
  ];
  return WirdQuran.fake(
    surahs: surahs,
    pageOfAyah: pageOf,
    firstAyahOfSurah: firstOfSurah,
    lastOfAyahOfPage: lastOfPage,
  );
}

WirdPlan _khatma({
  int scopeStartPage = 1,
  int scopeEndPage = 30,
  int dailyPages = 5,
}) => WirdPlan(
  id: 'k1',
  name: 'ختمتي',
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

WirdPlan _range({int from = 11, int to = 20}) => WirdPlan(
  id: 'r1',
  name: 'ورد التوبة',
  kind: WirdKind.read,
  unit: WirdUnit.range,
  amount: to - from + 1,
  createdOn: WirdStore.todayKey(),
  rangeStart: from,
  rangeEnd: to,
);

WirdPlan _pages({int amount = 5, int startPage = 1}) => WirdPlan(
  id: 'p1',
  name: 'ورد الصفحات',
  kind: WirdKind.read,
  unit: WirdUnit.pages,
  amount: amount,
  createdOn: WirdStore.todayKey(),
  startPage: startPage,
);

void main() {
  final q = _fakeQuran();

  group('ختمة بنطاق صفحات', () {
    test('آية جوه النطاق: تتسجل', () {
      final p = _khatma();
      expect(WirdStore.fitOf(p, q, 7), WirdAyahFit.inside);
    });

    test('آية برّه النطاق: ترفض ومافيش تسجيل', () {
      final p = _khatma(scopeStartPage: 1, scopeEndPage: 30);
      // الآية 200 في الصفحة 40، برّه النطاق (1..30).
      expect(WirdStore.ayahInSpan(p, q, 200), isFalse);
      expect(WirdStore.fitOf(p, q, 200), WirdAyahFit.outside);
    });

    test('آية صفحتها اتقرأت: متسجلة قبل كده', () {
      final p = _khatma();
      p.khatmaRead.addAll(<int>{1, 2});
      expect(WirdStore.fitOf(p, q, 7), WirdAyahFit.alreadyRead);
    });

    test('ختمة اتختمت: مفيش نصيب فاضل', () {
      final p = _khatma();
      p.finishedOn = WirdStore.todayKey();
      expect(WirdStore.planFinished(p), isTrue);
      expect(WirdStore.fitOf(p, q, 7), WirdAyahFit.finished);
    });

    test('حدود الختمة بالكلام: من أول النطاق لآخره', () {
      final p = _khatma(scopeStartPage: 3, scopeEndPage: 10);
      expect(WirdStore.spanLabel(p, q), 'من صفحة 3 لصفحة 10');
    });
  });

  group('ورد نطاق آيات (10 لـ 20)', () {
    test('آية جوه النطاق: تتسجل', () {
      final p = _range(from: 11, to: 20);
      expect(WirdStore.fitOf(p, q, 15), WirdAyahFit.inside);
    });

    test('آية قبل النطاق أو بعده: ترفض', () {
      final p = _range(from: 11, to: 20);
      expect(WirdStore.fitOf(p, q, 10), WirdAyahFit.outside);
      expect(WirdStore.fitOf(p, q, 21), WirdAyahFit.outside);
    });

    test('بعد ما وقف عند 15: 15 متسجلة، و16 جوه', () {
      final p = _range(from: 11, to: 20);
      p.cursor = 15;
      p.cursorDay = WirdStore.todayKey();
      expect(WirdStore.fitOf(p, q, 15), WirdAyahFit.alreadyRead);
      expect(WirdStore.fitOf(p, q, 16), WirdAyahFit.inside);
    });

    test('أطراف الورد الأخضر بتمشي بعد التسجيل: 16 و20', () {
      final p = _range(from: 11, to: 20);
      p.cursor = 15;
      p.cursorDay = WirdStore.todayKey();
      expect(WirdStore.portionEdges(p, q), <int>[16, 20]);
    });

    test('نطاق النهارده اتقرأ كله: متسجلة قبل كده', () {
      final p = _range(from: 11, to: 20);
      p.log[WirdStore.todayKey()] = <int>{
        for (var a = 11; a <= 20; a++) a,
      };
      expect(WirdStore.fitOf(p, q, 12), WirdAyahFit.alreadyRead);
    });

    test('حدود النطاق بالكلام', () {
      final p = _range(from: 11, to: 20);
      expect(WirdStore.spanLabel(p, q), 'من س3 1 لـ س4 5');
    });
  });

  group('ورد صفحات', () {
    test('آية في الكتلة الحالية: تتسجل', () {
      final p = _pages(amount: 5);
      expect(WirdStore.fitOf(p, q, 3), WirdAyahFit.inside);
    });

    test('آية بعد الكتلة الحالية: ترفض', () {
      final p = _pages(amount: 5);
      // الآية 30 في الصفحة 6، والكتلة الحالية 1..5.
      expect(WirdStore.fitOf(p, q, 30), WirdAyahFit.outside);
    });

    test('لما الكتلة تتقدم، اللي كان برّه بقى جوه', () {
      final p = _pages(amount: 5);
      p.khatmaRead.addAll(<int>{1, 2, 3, 4, 5});
      expect(WirdStore.fitOf(p, q, 3), WirdAyahFit.outside);
      expect(WirdStore.fitOf(p, q, 30), WirdAyahFit.inside);
    });

    test('ورد الصفحات اللي خلص كله', () {
      final p = _pages(amount: 5);
      p.khatmaRead.addAll(<int>{for (var pg = 1; pg <= wirdTotalPages; pg++) pg});
      expect(WirdStore.planFinished(p), isTrue);
      expect(WirdStore.fitOf(p, q, 3), WirdAyahFit.finished);
    });
  });
}

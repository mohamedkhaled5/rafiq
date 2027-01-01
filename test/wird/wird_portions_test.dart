// اختبار تقسيم الورد بالربع والحزب والجزء: الأنصبة على حدود المصحف نفسها
// (الأرباع مش بطول واحد)، والنصيب الأول بيبدأ من صفحة البداية.
// أرقام بس — مفيش ملفات ولا واجهة.

import 'package:flutter_test/flutter_test.dart';
import 'package:rafiq/features/wird/data/wird_models.dart';
import 'package:rafiq/features/wird/data/wird_portions.dart';
import 'package:rafiq/features/wird/data/wird_store.dart';

WirdPlan _wird({
  required WirdPortionUnit unit,
  required int count,
  int startPage = 1,
  Set<int>? read,
}) => WirdPlan(
  id: 'w1',
  name: 'وردي',
  kind: WirdKind.read,
  unit: WirdUnit.juz,
  amount: 1,
  createdOn: WirdStore.todayKey(),
  startPage: startPage,
  portionUnit: unit,
  portionCount: count,
  khatmaRead: read,
);

WirdPlan _khatma({
  required int scopeStart,
  required int scopeEnd,
  WirdPortionUnit? unit,
  int count = 0,
  int daily = 1,
}) => WirdPlan(
  id: 'k1',
  name: 'ختمتي',
  kind: WirdKind.khatma,
  unit: WirdUnit.pages,
  amount: daily,
  createdOn: WirdStore.todayKey(),
  startPage: scopeStart,
  portionUnit: unit,
  portionCount: count,
  scopeUnit: 'pages',
  scopeFrom: scopeStart,
  scopeTo: scopeEnd,
  scopeStartPage: scopeStart,
  scopeEndPage: scopeEnd,
  durationDays: 30,
  startedOn: WirdStore.todayKey(),
);

void main() {
  group('حدود المصحف', () {
    test('240 ربع و60 حزب و30 جزء', () {
      expect(WirdPortions.quarterStarts.length, 240);
      expect(WirdPortions.hizbStarts.length, 60);
      expect(WirdPortions.juzStarts.length, 30);
      expect(WirdPortions.quarterStarts.first, 1);
    });

    test('الحزب 4 أرباع والجزء 8 أرباع', () {
      // الجزء التاني بيبدأ صفحة 22، وهو نفسه الربع التاسع.
      expect(WirdPortions.juzStarts[1], 22);
      expect(WirdPortions.quarterStarts[8], 22);
      expect(WirdPortions.juzStarts[2], 42);
      expect(WirdPortions.quarterStarts[16], 42);
      for (var j = 0; j < 30; j++) {
        expect(WirdPortions.juzStarts[j], WirdPortions.quarterStarts[j * 8]);
      }
    });

    test('startsFor بيرجع نفس بدايات المصحف من غير لف', () {
      // ده النداء اللي شاشة إنشاء الختمة بتعمله لما تختار «جزء»، وكان بيرجع
      // لنفسه (StackOverflow) قبل ما juzStarts ياخد بادئة mushaf_index.
      expect(
        WirdPortions.startsFor(WirdPortionUnit.juz),
        WirdPortions.juzStarts,
      );
      expect(
        WirdPortions.startsFor(WirdPortionUnit.hizb),
        WirdPortions.hizbStarts,
      );
      expect(
        WirdPortions.startsFor(WirdPortionUnit.rub),
        WirdPortions.quarterStarts,
      );
      expect(
        WirdPortions.juzStarts,
        <int>[
          1, 22, 42, 62, 82, 102, 121, 142, 162, 182, //
          201, 222, 242, 262, 282, 302, 322, 342, 362, 382, //
          402, 422, 442, 462, 482, 502, 522, 542, 562, 582, //
        ],
      );
    });

    test('اسم المقدار زي ما بيتعرض', () {
      expect(WirdPortions.amountName(WirdPortionUnit.rub, 1), 'ربع');
      expect(WirdPortions.amountName(WirdPortionUnit.rub, 2), 'ربعين');
      expect(WirdPortions.amountName(WirdPortionUnit.rub, 3), 'ثلاثة أرباع');
      expect(WirdPortions.amountName(WirdPortionUnit.hizb, 1), 'حزب');
      expect(WirdPortions.amountName(WirdPortionUnit.juz, 1), 'جزء');
      expect(WirdPortions.amountName(WirdPortionUnit.juz, 2), 'جزءان');
      expect(WirdPortions.amountName(WirdPortionUnit.juz, 5), '5 أجزاء');
    });
  });

  group('أنصبة الخطة', () {
    test('من أول المصحف: 240 ربع تغطي الـ604 صفحة', () {
      final seq = WirdPortions.sequence(
        startPage: 1,
        unit: WirdPortionUnit.rub,
        count: 1,
      );
      expect(seq.length, 240);
      expect(seq.first.startPage, 1);
      expect(seq.last.endPage, 604);
      var pages = 0;
      for (var i = 0; i < seq.length; i++) {
        pages += seq[i].pages;
        if (i > 0) expect(seq[i].startPage, seq[i - 1].endPage + 1);
      }
      expect(pages, 604);
    });

    test('البداية من نص ربع: النصيب الأول يكمل لنهاية الربع اللي فيه', () {
      // الربع التاني من صفحة 5 لـ6، والتالت من 7.
      final seq = WirdPortions.sequence(
        startPage: 6,
        unit: WirdPortionUnit.rub,
        count: 1,
      );
      expect(seq.first.startPage, 6);
      expect(seq.first.endPage, 6);
      expect(seq[1].startPage, 7);
      expect(seq.last.endPage, 4);
    });

    test('ربعين في اليوم = 120 نصيب', () {
      final seq = WirdPortions.sequence(
        startPage: 1,
        unit: WirdPortionUnit.rub,
        count: 2,
      );
      expect(seq.length, 120);
      expect(seq.first.startPage, 1);
      expect(seq.first.endPage, 6);
    });

    test('الحزب من أول المصحف = 10 صفحات، والجزء = 21', () {
      final hizb = WirdPortions.sequence(
        startPage: 1,
        unit: WirdPortionUnit.hizb,
        count: 1,
      );
      expect(hizb.length, 60);
      expect(hizb.first.endPage, 10);
      final juz = WirdPortions.sequence(
        startPage: 1,
        unit: WirdPortionUnit.juz,
        count: 1,
      );
      expect(juz.length, 30);
      expect(juz.first.endPage, 21);
    });
  });

  group('كتلة الورد بالربع', () {
    test('أول نصيب ربع كامل من صفحة البداية', () {
      final p = _wird(unit: WirdPortionUnit.rub, count: 1);
      expect(WirdStore.currentBlock(p), <int>[1, 2, 3, 4]);
      p.khatmaRead.addAll(<int>{1, 2});
      expect(WirdStore.currentBlock(p), <int>[1, 2, 3, 4]);
      expect(WirdStore.pendingPages(p), <int>[3, 4]);
    });

    test('بعد ما يخلص الربع، النصيب اللي بعده', () {
      final p = _wird(
        unit: WirdPortionUnit.rub,
        count: 1,
        read: <int>{1, 2, 3, 4},
      );
      expect(WirdStore.currentBlock(p), <int>[5, 6]);
    });

    test('حزب كامل = 10 صفحات من أول المصحف', () {
      final p = _wird(unit: WirdPortionUnit.hizb, count: 1);
      final block = WirdStore.currentBlock(p);
      expect(block.first, 1);
      expect(block.length, 10);
    });
  });

  group('ختمة وردها ربع', () {
    test('أنصبة الختمة على حدود الأرباع جوه النطاق', () {
      final p = _khatma(
        scopeStart: 1,
        scopeEnd: 61,
        unit: WirdPortionUnit.rub,
      );
      expect(WirdStore.portionsTotalOf(p), 24);
      expect(WirdStore.portionFor(p, 0).startPage, 1);
      expect(WirdStore.portionFor(p, 0).endPage, 4);
      expect(WirdStore.portionFor(p, 23).endPage, 61);
      expect(WirdStore.daysTotalOf(p), 24);
      expect(WirdStore.currentPortion(p).startPage, 1);
    });

    test('الختمة بالصفحات زي ما هي', () {
      final p = _khatma(scopeStart: 1, scopeEnd: 61, daily: 6);
      expect(WirdStore.portionsTotalOf(p), 11);
      expect(WirdStore.portionFor(p, 0).startPage, 1);
      expect(WirdStore.portionFor(p, 0).endPage, 6);
      expect(WirdStore.portionFor(p, 10).endPage, 61);
    });

    test('قفل نصيب بيرحّل النصيب اللي بعده', () {
      final p = _khatma(
        scopeStart: 1,
        scopeEnd: 61,
        unit: WirdPortionUnit.rub,
      );
      p.khatmaRead.addAll(<int>{1, 2, 3, 4});
      expect(WirdStore.completedPortionsOf(p), 1);
      expect(WirdStore.currentPortion(p).startPage, 5);
      expect(WirdStore.currentPortion(p).endPage, 6);
    });
  });
}

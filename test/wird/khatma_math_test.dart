// اختبار حسابات الختمة: التقسيم على الأيام، الحد الأدنى للورد، والتقدم.
// أرقام بس — مفيش واجهة ولا ملفات.

import 'package:flutter_test/flutter_test.dart';
import 'package:rafiq/features/wird/data/khatma_math.dart';

void main() {
  group('تقسيم النطاق على الأيام', () {
    test('604 صفحة على 240 يوم = 3 صفحات في اليوم', () {
      final daily = KhatmaMath.dailyPagesForDays(604, 240);
      expect(daily, 3);
      expect(KhatmaMath.daysForDailyPages(604, daily), 202);
    });

    test('ربع حزب كل يوم: 240 يوم لختمة كاملة', () {
      // ربع الحزب = 604 / 240 ≈ 2.5 صفحة، بنقرّب لفوق = 3 صفحات.
      expect(KhatmaMath.dailyPagesForDays(604, 240), 3);
    });

    test('أقل ورد يومي صفحة واحدة مهما كانت المدة', () {
      expect(KhatmaMath.dailyPagesForDays(10, 1000), 1);
      expect(KhatmaMath.dailyPagesForDays(604, 5000), 1);
    });

    test('الورد اليومي أكبر من النطاق = النطاق كله في يوم', () {
      expect(KhatmaMath.dailyPagesForDays(5, 1), 5);
      expect(KhatmaMath.daysForDailyPages(5, 50), 1);
    });

    test('المدة والورد اليومي بيتحولوا لبعض', () {
      final daily = KhatmaMath.dailyPagesForDays(604, 30);
      expect(daily, 21);
      expect(KhatmaMath.daysForDailyPages(604, daily), 29);
    });
  });

  group('نصيب اليوم', () {
    test('أول يوم يبدأ من أول النطاق', () {
      final p = KhatmaMath.portionOnDay(
        startPage: 1,
        endPage: 604,
        dailyPages: 3,
        dayIndex: 0,
      );
      expect(p.startPage, 1);
      expect(p.endPage, 3);
      expect(p.pages, 3);
      expect(p.isEmpty, isFalse);
    });

    test('آخر يوم بياخد الباقي ومش بيعدّي النطاق', () {
      final p = KhatmaMath.portionOnDay(
        startPage: 1,
        endPage: 10,
        dailyPages: 3,
        dayIndex: 3,
      );
      expect(p.startPage, 10);
      expect(p.endPage, 10);
      expect(p.pages, 1);
    });

    test('يوم بعد نهاية المدة = مفيش نصيب', () {
      final p = KhatmaMath.portionOnDay(
        startPage: 1,
        endPage: 10,
        dailyPages: 3,
        dayIndex: 4,
      );
      expect(p.isEmpty, isTrue);
      expect(p.pages, 0);
    });

    test('نطاق مش صالح = مفيش نصيب', () {
      final p = KhatmaMath.portionOnDay(
        startPage: 50,
        endPage: 10,
        dailyPages: 3,
        dayIndex: 0,
      );
      expect(p.isEmpty, isTrue);
    });
  });

  group('الأيام', () {
    test('يوم الإنشاء = 0 ومفيش أيام راحة', () {
      final start = DateTime(2026, 12, 27);
      expect(KhatmaMath.dayIndexFor(start, DateTime(2026, 12, 27)), 0);
      expect(KhatmaMath.dayIndexFor(start, DateTime(2026, 12, 28)), 1);
      expect(KhatmaMath.dayIndexFor(start, DateTime(2027, 1, 26)), 30);
    });

    test('تاريخ قبل البداية مبيرجعش سالب', () {
      expect(
        KhatmaMath.dayIndexFor(DateTime(2026, 12, 27), DateTime(2026, 12, 20)),
        0,
      );
    });
  });

  group('التقدم', () {
    test('أول صفحة لسه ما اتقرأتش', () {
      expect(KhatmaMath.firstUnreadPage({1, 2, 3}, 1, 10), 4);
      expect(KhatmaMath.firstUnreadPage({1, 2}, 1, 2), 0);
    });

    test('عدد الصفحات المقروءة جوه النطاق بس', () {
      expect(KhatmaMath.readInRange({1, 5, 50, 100}, 1, 10), 2);
    });

    test('الأيام المكتملة', () {
      // 9 صفحات على 3 أيام، 3 في اليوم.
      expect(
        KhatmaMath.completedDays(
          startPage: 1,
          endPage: 9,
          dailyPages: 3,
          read: {1, 2, 3, 4, 5},
          uptoDayIndex: 2,
        ),
        1,
      );
    });

    test('النسبة بين 0 و1', () {
      expect(KhatmaMath.progress(readPages: 0, totalPages: 10), 0);
      expect(KhatmaMath.progress(readPages: 5, totalPages: 10), 0.5);
      expect(KhatmaMath.progress(readPages: 20, totalPages: 10), 1);
      expect(KhatmaMath.progress(readPages: 1, totalPages: 0), 0);
    });
  });
}

// تقسيم الورد بالربع والحزب والجزء على حدود المصحف الحقيقية.
//
// الأرباع والأحزاب والأجزاء في المصحف مش بطول واحد: الربع ممكن يكون صفحة
// واحدة وممكن 6 صفحات، والحزب من 9 لـ14 صفحة، والجزء من 19 لـ23. عشان كده
// النصيب بيتحسب من حدود المصحف نفسها (quran_index_data) مش من متوسط
// (604 ÷ 240). أرقام بس — مفيش أي نص قرآن بيتولّد هنا.

// بنستورد الملف باسم مختصر: جوه الكلاس فيه getter اسمه juzStarts كمان،
// والاسم المجرد كان بيتحلّ للـgetter نفسه فيلف على نفسه (StackOverflow).
import 'package:rafiq/features/index/data/quran_index_data.dart'
    as mushaf_index;
import 'package:rafiq/features/wird/data/wird_models.dart';

/// نصيب واحد من الورد: من صفحة لصفحة (شامل الطرفين).
class WirdPortion {
  const WirdPortion({required this.startPage, required this.endPage});

  final int startPage;
  final int endPage;

  int get pages => endPage - startPage + 1;

  bool contains(int page) => page >= startPage && page <= endPage;

  List<int> get pageList => [for (var p = startPage; p <= endPage; p++) p];

  @override
  String toString() => 'WirdPortion($startPage..$endPage)';
}

class WirdPortions {
  const WirdPortions._();

  /// أول صفحة في كل ربع حزب (240 ربع).
  static List<int> get quarterStarts => _quarters;

  /// أول صفحة في كل حزب (60 حزب، كل حزب = 4 أرباع).
  static List<int> get hizbStarts => _hizbs;

  /// أول صفحة في كل جزء (30 جزء).
  ///
  /// خد بالك: الاسم ده بيحجب `juzStarts` اللي جاي من quran_index_data،
  /// فأي استخدام للأصلي لازم يكون بـ`mushaf_index.juzStarts`.
  static List<int> get juzStarts => _juzs;

  static final List<int> _quarters = _pagesOf(
    mushaf_index.hizbQuarterStarts,
  );
  static final List<int> _hizbs = [
    for (var i = 0; i < _quarters.length; i += 4) _quarters[i],
  ];
  static final List<int> _juzs = _pagesOf(mushaf_index.juzStarts);

  /// كل مدخل في الملف ثلاث أرقام (سورة، آية، صفحة) — بناخد الصفحة بس.
  static List<int> _pagesOf(List<int> triples) {
    final out = <int>[];
    for (var i = 2; i < triples.length; i += 3) {
      final page = triples[i].clamp(1, wirdTotalPages);
      if (out.isEmpty || page > out.last) out.add(page);
    }
    return out;
  }

  static List<int> startsFor(WirdPortionUnit unit) {
    switch (unit) {
      case WirdPortionUnit.rub:
        return _quarters;
      case WirdPortionUnit.hizb:
        return _hizbs;
      case WirdPortionUnit.juz:
        return _juzs;
    }
  }

  /// بدايات الأنصبة لما اليوم = [count] وحدة (ربعين = كل تاني ربع، حزبين = كل
  /// تاني حزب...). آخر المصحف مش بداية نصيب، فالنصيب الأخير بينتهي عند 604.
  static List<int> groupStarts(WirdPortionUnit unit, int count) {
    final starts = startsFor(unit);
    final n = count < 1 ? 1 : count;
    if (n == 1) return starts;
    return [for (var i = 0; i < starts.length; i += n) starts[i]];
  }

  /// النصيب اللي فيه [page] — من غير أي ترتيب أو لف.
  static WirdPortion portionOfPage({
    required int page,
    required WirdPortionUnit unit,
    required int count,
  }) {
    final starts = groupStarts(unit, count);
    final pg = page.clamp(1, wirdTotalPages);
    if (starts.isEmpty) {
      return WirdPortion(startPage: 1, endPage: wirdTotalPages);
    }
    var i = 0;
    for (var k = 0; k < starts.length; k++) {
      if (starts[k] <= pg) {
        i = k;
      } else {
        break;
      }
    }
    final end = (i + 1 < starts.length) ? starts[i + 1] - 1 : wirdTotalPages;
    return WirdPortion(startPage: starts[i], endPage: end);
  }

  /// كل أنصبة الخطة بالترتيب: من [startPage] لآخر المصحف، وبعدها من أول
  /// المصحف لصفحة البداية. النصيب الأول بيبدأ من صفحة البداية نفسها وينتهي
  /// مع نهاية الربع/الحزب/الجزء اللي هي فيه، وبعد كده كل نصيب وحدة كاملة.
  static List<WirdPortion> sequence({
    required int startPage,
    required WirdPortionUnit unit,
    required int count,
  }) {
    final starts = groupStarts(unit, count);
    if (starts.isEmpty) return const <WirdPortion>[];
    final sp = startPage.clamp(1, wirdTotalPages);
    var i = 0;
    for (var k = 0; k < starts.length; k++) {
      if (starts[k] <= sp) {
        i = k;
      } else {
        break;
      }
    }
    final out = <WirdPortion>[];
    final firstEnd = (i + 1 < starts.length) ? starts[i + 1] - 1 : wirdTotalPages;
    out.add(WirdPortion(startPage: sp, endPage: firstEnd));
    for (var k = i + 1; k < starts.length; k++) {
      final end = (k + 1 < starts.length) ? starts[k + 1] - 1 : wirdTotalPages;
      out.add(WirdPortion(startPage: starts[k], endPage: end));
    }
    for (var k = 0; k < i; k++) {
      out.add(WirdPortion(startPage: starts[k], endPage: starts[k + 1] - 1));
    }
    return out;
  }

  /// نصيب النهارده الأول من صفحة البداية (اللي بيتعرض في شاشة الورد الجديد).
  static WirdPortion? first({
    required int startPage,
    required WirdPortionUnit unit,
    required int count,
  }) {
    final all = sequence(startPage: startPage, unit: unit, count: count);
    return all.isEmpty ? null : all.first;
  }

  /// اسم المقدار زي ما بيتعرض للمستخدم.
  static String amountName(WirdPortionUnit unit, int count) {
    final n = count < 1 ? 1 : count;
    switch (unit) {
      case WirdPortionUnit.rub:
        switch (n) {
          case 1:
            return 'ربع';
          case 2:
            return 'ربعين';
          case 3:
            return 'ثلاثة أرباع';
          default:
            return '$n أرباع';
        }
      case WirdPortionUnit.hizb:
        switch (n) {
          case 1:
            return 'حزب';
          case 2:
            return 'حزبين';
          default:
            return '$n أحزاب';
        }
      case WirdPortionUnit.juz:
        switch (n) {
          case 1:
            return 'جزء';
          case 2:
            return 'جزءان';
          default:
            return '$n أجزاء';
        }
    }
  }
}

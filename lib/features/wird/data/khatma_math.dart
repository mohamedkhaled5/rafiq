// حسابات الختمة: تقسيم النطاق على الأيام، والموضع الحالي، والتقدم.
// أرقام بس، من غير أي حالة أو تخزين، عشان تفضل قابلة للاختبار لوحدها.

/// أقل ورد يومي مسموح: صفحة واحدة (زي ما المستخدم طلب).
const int khatmaMinDailyPages = 1;

/// أقصى مدة للختمة (سنتين تقريبًا) — حماية من الأرقام الغلط في الحقول.
const int khatmaMaxDays = 1000;

/// نصيب يوم واحد من الختمة: من صفحة لصفحة.
class KhatmaPortion {
  const KhatmaPortion({
    required this.dayIndex,
    required this.startPage,
    required this.endPage,
    required this.isEmpty,
  });

  /// رقم اليوم من أول الختمة (0 = يوم الإنشاء).
  final int dayIndex;
  final int startPage;
  final int endPage;

  /// اليوم ده بره نطاق الختمة (خلصت مدتها أو النطاق فاضي).
  final bool isEmpty;

  int get pages => isEmpty ? 0 : endPage - startPage + 1;

  bool containsPage(int page) => !isEmpty && page >= startPage && page <= endPage;

  @override
  String toString() =>
      'KhatmaPortion(day $dayIndex, $startPage..$endPage, empty: $isEmpty)';
}

class KhatmaMath {
  const KhatmaMath._();

  /// عدد صفحات النطاق (شامل الطرفين). 0 لو النطاق مقلوب أو فاضي.
  static int totalPages(int startPage, int endPage) {
    if (startPage < 1 || endPage < 1 || endPage < startPage) return 0;
    return endPage - startPage + 1;
  }

  /// الورد اليومي بالصفحات لمدة [days] يوم على نطاق صفحاته [total].
  /// دايمًا صفحة على الأقل، ومش أكتر من النطاق كله.
  static int dailyPagesForDays(int total, int days) {
    if (total <= 0) return khatmaMinDailyPages;
    final d = days.clamp(1, khatmaMaxDays);
    final daily = (total / d).ceil();
    return daily.clamp(khatmaMinDailyPages, total);
  }

  /// المدة بالأيام لو الورد اليومي [daily] صفحة.
  static int daysForDailyPages(int total, int daily) {
    if (total <= 0) return 1;
    final d = daily.clamp(khatmaMinDailyPages, total);
    return (total / d).ceil().clamp(1, khatmaMaxDays);
  }

  /// نصيب اليوم [dayIndex] (0 = أول يوم) بالصفحات.
  static KhatmaPortion portionOnDay({
    required int startPage,
    required int endPage,
    required int dailyPages,
    required int dayIndex,
  }) {
    final total = totalPages(startPage, endPage);
    if (total <= 0) {
      return KhatmaPortion(
        dayIndex: dayIndex,
        startPage: startPage,
        endPage: endPage,
        isEmpty: true,
      );
    }
    final daily = dailyPages.clamp(khatmaMinDailyPages, total);
    final i = dayIndex < 0 ? 0 : dayIndex;
    final from = startPage + i * daily;
    if (from > endPage) {
      return KhatmaPortion(
        dayIndex: i,
        startPage: endPage,
        endPage: endPage,
        isEmpty: true,
      );
    }
    final to = from + daily - 1 > endPage ? endPage : from + daily - 1;
    return KhatmaPortion(dayIndex: i, startPage: from, endPage: to, isEmpty: false);
  }

  /// رقم اليوم الحالي من أول الختمة (يوم الإنشاء = 0). مفيش أيام راحة.
  static int dayIndexFor(DateTime startedOn, DateTime today) {
    final a = DateTime(startedOn.year, startedOn.month, startedOn.day);
    final b = DateTime(today.year, today.month, today.day);
    final diff = b.difference(a).inDays;
    return diff < 0 ? 0 : diff;
  }

  /// عدد الصفحات اللي اتقرأت جوه النطاق.
  static int readInRange(Set<int> read, int startPage, int endPage) {
    var n = 0;
    for (var p = startPage; p <= endPage; p++) {
      if (read.contains(p)) n++;
    }
    return n;
  }

  /// أول صفحة لسه ما اتقرأتش في النطاق. 0 لو النطاق كله اتقرأ.
  static int firstUnreadPage(Set<int> read, int startPage, int endPage) {
    for (var p = startPage; p <= endPage; p++) {
      if (!read.contains(p)) return p;
    }
    return 0;
  }

  /// عدد الأيام اللي نصيبها اتقرأ كامل، من أول يوم لحد [uptoDayIndex].
  static int completedDays({
    required int startPage,
    required int endPage,
    required int dailyPages,
    required Set<int> read,
    required int uptoDayIndex,
  }) {
    var n = 0;
    for (var i = 0; i <= uptoDayIndex; i++) {
      final portion = portionOnDay(
        startPage: startPage,
        endPage: endPage,
        dailyPages: dailyPages,
        dayIndex: i,
      );
      if (portion.isEmpty) break;
      var all = true;
      for (var p = portion.startPage; p <= portion.endPage; p++) {
        if (!read.contains(p)) {
          all = false;
          break;
        }
      }
      if (all) n++;
    }
    return n;
  }

  /// عدد أنصبة النطاق (نصيب كل يوم).
  static int portionsCount({
    required int startPage,
    required int endPage,
    required int dailyPages,
  }) {
    final total = totalPages(startPage, endPage);
    if (total <= 0) return 0;
    final daily = dailyPages.clamp(khatmaMinDailyPages, total);
    return (total + daily - 1) ~/ daily;
  }

  /// رقم النصيب اللي فيه الصفحة [page] (0 = أول نصيب).
  static int portionIndexOf({
    required int startPage,
    required int dailyPages,
    required int page,
  }) {
    final daily =
        dailyPages < khatmaMinDailyPages ? khatmaMinDailyPages : dailyPages;
    final i = (page - startPage) ~/ daily;
    return i < 0 ? 0 : i;
  }

  /// عدد الأنصبة اللي فاتت من غير ما تتقفل (من غير نصيب النهارده).
  /// [completedPortions] عدد الأنصبة اللي اتقفلت، و[dayIndex] رقم النهارده
  /// من أول الختمة (0 = أول يوم).
  static int missedDays({
    required int completedPortions,
    required int dayIndex,
  }) {
    final d = dayIndex < 0 ? 0 : dayIndex;
    final missed = d - completedPortions;
    return missed < 0 ? 0 : missed;
  }

  /// عدد الأنصبة اللي اتقفلت زيادة عن نصيب النهارده (يعني المستخدم سابق).
  static int aheadDays({
    required int completedPortions,
    required int dayIndex,
  }) {
    final d = dayIndex < 0 ? 0 : dayIndex;
    final ahead = completedPortions - (d + 1);
    return ahead < 0 ? 0 : ahead;
  }

  /// نسبة التقدم 0..1.
  static double progress({required int readPages, required int totalPages}) {
    if (totalPages <= 0) return 0;
    return (readPages / totalPages).clamp(0.0, 1.0);
  }
}

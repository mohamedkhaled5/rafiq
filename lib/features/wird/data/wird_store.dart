// تخزين وحساب الورد. كل حاجة في ملف صغير (wird_v2.json) من غير قاعدة بيانات
// ولا إنترنت. الأرقام بس: مفيش نص قرآن بيتولّد أو بيتغيّر.

import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';
import 'package:rafiq/features/wird/data/khatma_math.dart';
import 'package:rafiq/features/wird/data/wird_hooks.dart';
import 'package:rafiq/features/wird/data/wird_models.dart';
import 'package:rafiq/features/wird/data/wird_portions.dart';
import 'package:rafiq/features/wird/data/wird_quran.dart';

export 'package:rafiq/features/wird/data/wird_models.dart';

/// نتيجة معاينة التسجيل: إيه اللي هيتحسب قبل ما نحفظ.
class WirdMarkPreview {
  WirdMarkPreview({
    required this.items,
    required this.newCount,
    required this.cursor,
    required this.moveCursor,
    required this.needsConfirm,
  });

  /// الصفحات (أو الآيات للنطاق) اللي هتتسجل.
  final List<int> items;

  /// اللي منهم لسه ما اتسجلش النهارده.
  final int newCount;
  final int cursor;
  final bool moveCursor;
  final bool needsConfirm;
}

/// ملف الورد موجود بس مش مقروء. مش بنرجّع بيانات فاضية في الحالة دي:
/// لو رجّعناها، أول حفظ بعدها هيكتب فاضي فوق ورد المستخدم.
class WirdLoadException implements Exception {
  WirdLoadException(this.message);
  final String message;
  @override
  String toString() => message;
}

class WirdStore {
  static const _fileName = 'wird_v2.json';
  static WirdData? _cache;
  static Future<void> _queue = Future<void>.value();

  /// آخر خطأ في القراءة أو الحفظ (للشاشات تعرضه للمستخدم).
  static String? lastLoadError;
  static String? lastSaveError;

  /// اتقريت البيانات من النسخة الاحتياطية لأن الملف الأساسي كان تالف.
  static bool recoveredFromBackup = false;

  /// مكان الملف. بيتغيّر في الاختبارات بس (عشان منلمسش ملفات المستخدم).
  @visibleForTesting
  static Future<Directory>? Function()? directoryOverride;

  /// بيزيد مع كل حفظ، والشاشات بتسمعه عشان تتحدّث.
  static final ValueNotifier<int> changes = ValueNotifier<int>(0);

  // ---------- تواريخ ----------
  static String dayKey(DateTime d) =>
      '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  static DateTime today() {
    final n = DateTime.now();
    return DateTime(n.year, n.month, n.day);
  }

  static String todayKey() => dayKey(today());

  static DateTime parseDay(String k) => DateTime.parse(k);

  static String dayOffsetKey(int daysAgo) =>
      dayKey(today().subtract(Duration(days: daysAgo)));

  // ---------- ملف ----------
  static Future<Directory> _dir() async =>
      directoryOverride != null
          ? (await directoryOverride!())!
          : getApplicationSupportDirectory();

  static Future<File> _file() async {
    final dir = await _dir();
    return File('${dir.path}/$_fileName');
  }

  /// ملف مؤقت في نفس الفولدر — الكتابة فيه وبعدين rename = استبدال ذري.
  static Future<File> _tmpFile() async {
    final dir = await _dir();
    return File('${dir.path}/$_fileName.tmp');
  }

  /// نسخة احتياطية من آخر ملف سليم.
  static Future<File> _backupFile() async {
    final dir = await _dir();
    return File('${dir.path}/$_fileName.bak');
  }

  static WirdData _parse(String raw) =>
      WirdData.fromJson(Map<String, dynamic>.from(jsonDecode(raw) as Map));

  static Future<WirdData> load() async {
    final cached = _cache;
    if (cached != null) return cached;
    final file = await _file();
    final bak = await _backupFile();
    if (!await file.exists()) {
      // ممكن يكون الملف الأساسي ضاع (مسح/ترقية) والنسخة الاحتياطية موجودة.
      if (await bak.exists()) {
        try {
          final data = _parse(await bak.readAsString());
          recoveredFromBackup = true;
          return _cache = data;
        } catch (e) {
          lastLoadError = 'النسخة الاحتياطية للورد مش مقروءة: $e';
        }
      }
      return _cache = WirdData();
    }
    try {
      final data = _parse(await file.readAsString());
      lastLoadError = null;
      return _cache = data;
    } catch (e) {
      lastLoadError = 'ملف الورد مش مقروء: $e';
      debugPrint('WirdStore.load failed: $e');
    }
    // الملف الأساسي تالف: بنجرب النسخة الاحتياطية قبل ما نستسلم.
    if (await bak.exists()) {
      try {
        final data = _parse(await bak.readAsString());
        recoveredFromBackup = true;
        return _cache = data;
      } catch (e) {
        lastLoadError = 'ملف الورد والنسخة الاحتياطية مش مقروءين: $e';
        debugPrint('WirdStore.load backup failed: $e');
      }
    }
    // مش بنرجّع فاضي ومش بنكاش حاجة: الشاشة لازم تقول للمستخدم إن فيه مشكلة.
    throw WirdLoadException(lastLoadError ?? 'ملف الورد مش مقروء');
  }

  static Future<void> save(WirdData data) {
    _cache = data;
    final cutoff = dayOffsetKey(120);
    for (final p in data.plans) {
      // الختمة بتحتفظ بكل سجلها عشان تقدر تحسب صفحاتها صح.
      if (!p.isKhatma) p.log.removeWhere((k, _) => k.compareTo(cutoff) < 0);
    }
    final json = jsonEncode(data.toJson());
    _queue = _queue.then((_) => _writeAtomic(json));
    changes.value++;
    try {
      WirdHooks.onChanged();
    } catch (e) {
      debugPrint('WirdHooks.onChanged failed: $e');
    }
    return _queue;
  }

  /// كتابة ذرية: الملف المؤقت الأول، نسخة احتياطية من القديم، وبعدين rename.
  /// لو التطبيق قفل في نص الكتابة، الملف الأساسي بيفضل زي ما هو.
  static Future<void> _writeAtomic(String json) async {
    File? tmp;
    try {
      final file = await _file();
      final bak = await _backupFile();
      tmp = await _tmpFile();
      await tmp.writeAsString(json, flush: true);
      if (await file.exists()) {
        try {
          await file.copy(bak.path);
        } catch (e) {
          // النسخة الاحتياطية مش أساسية: لو فشلت، الكتابة الأساسية تكمّل.
          debugPrint('WirdStore.backup failed: $e');
        }
      }
      await tmp.rename(file.path);
      lastSaveError = null;
    } catch (e) {
      lastSaveError = 'حفظ الورد فشل: $e';
      debugPrint('WirdStore.save failed: $e');
      try {
        if (tmp != null && await tmp.exists()) await tmp.delete();
      } catch (_) {}
    }
  }

  static String newId() => DateTime.now().microsecondsSinceEpoch.toString();

  // ---------- خطط ----------
  static Future<void> savePlan(WirdPlan plan) async {
    final data = await load();
    final i = data.plans.indexWhere((p) => p.id == plan.id);
    // الهدف الجديد يسري من النهارده، وأيام زمان تفضل بهدفها القديم.
    final target = _todayTargetOf(plan);
    plan.targets[todayKey()] = target > 0 ? target : plan.amount;
    if (i >= 0) {
      data.plans[i] = plan;
    } else {
      data.plans.add(plan);
    }
    await save(data);
  }

  static Future<void> deletePlan(String id) async {
    final data = await load();
    data.plans.removeWhere((p) => p.id == id);
    await save(data);
  }

  static Future<WirdPlan?> planById(String id) async {
    final data = await load();
    for (final p in data.plans) {
      if (p.id == id) return p;
    }
    return null;
  }

  // ---------- الختمات ----------
  // الختمة = خطة بنطاق صفحات محدد (أجزاء / صفحات / سور) ومدة بالأيام.
  // مفيش أيام راحة ومفيش ربط بالصلوات: كل يوم كامل لوحده.

  /// الخطة دي ختمة بنطاق (النظام الجديد).
  static bool isScopedKhatma(WirdPlan p) => p.hasScope;

  static DateTime startedOnOf(WirdPlan p) => parseDay(p.startedOn ?? p.createdOn);

  static int dayIndex(WirdPlan p) =>
      KhatmaMath.dayIndexFor(startedOnOf(p), today());

  static int dayIndexOf(WirdPlan p, String day) =>
      KhatmaMath.dayIndexFor(startedOnOf(p), parseDay(day));

  static int totalPagesOf(WirdPlan p) =>
      KhatmaMath.totalPages(p.scopeStartPage, p.scopeEndPage);

  /// الورد اليومي بالصفحات. أقل حاجة صفحة واحدة.
  static int dailyPagesOf(WirdPlan p) {
    final total = totalPagesOf(p);
    if (total <= 0) return khatmaMinDailyPages;
    return p.amount.clamp(khatmaMinDailyPages, total);
  }

  /// مدة الختمة بالأيام.
  static int daysTotalOf(WirdPlan p) {
    final custom = customPortions(p);
    if (custom != null && custom.isNotEmpty) return custom.length;
    return p.durationDays ??
        KhatmaMath.daysForDailyPages(totalPagesOf(p), dailyPagesOf(p));
  }

  /// أنصبة الختمة لما الورد اليومي بالربع/الحزب/الجزء: كل نصيب وحدة كاملة من
  /// حدود المصحف (الأرباع والأحزاب والأجزاء مش بطول واحد)، مقصوصة على نطاق
  /// الختمة. null لو الورد اليومي بالصفحات.
  static List<KhatmaPortion>? customPortions(WirdPlan p) {
    final unit = p.portionUnit;
    if (!p.hasScope || unit == null || p.portionCount < 1) return null;
    final out = <KhatmaPortion>[];
    for (final portion in WirdPortions.sequence(
      startPage: p.scopeStartPage,
      unit: unit,
      count: p.portionCount,
    )) {
      if (portion.startPage > p.scopeEndPage) break;
      out.add(
        KhatmaPortion(
          dayIndex: out.length,
          startPage: portion.startPage,
          endPage: portion.endPage > p.scopeEndPage
              ? p.scopeEndPage
              : portion.endPage,
          isEmpty: false,
        ),
      );
    }
    return out;
  }

  static KhatmaPortion portionFor(WirdPlan p, int index) {
    final custom = customPortions(p);
    if (custom != null) {
      if (index >= 0 && index < custom.length) return custom[index];
      return KhatmaPortion(
        dayIndex: index < 0 ? 0 : index,
        startPage: p.scopeEndPage,
        endPage: p.scopeEndPage,
        isEmpty: true,
      );
    }
    return KhatmaMath.portionOnDay(
      startPage: p.scopeStartPage,
      endPage: p.scopeEndPage,
      dailyPages: dailyPagesOf(p),
      dayIndex: index,
    );
  }

  static KhatmaPortion todayPortion(WirdPlan p) => portionFor(p, dayIndex(p));

  /// عدد أنصبة الختمة كلها.
  static int portionsTotalOf(WirdPlan p) {
    final custom = customPortions(p);
    if (custom != null) return custom.length;
    return KhatmaMath.portionsCount(
      startPage: p.scopeStartPage,
      endPage: p.scopeEndPage,
      dailyPages: dailyPagesOf(p),
    );
  }

  /// عدد الأنصبة اللي اتقفلت كاملة من أول النطاق، وده كمان رقم النصيب اللي
  /// المستخدم واقف عنده دلوقتي (0 = أول نصيب، والعدد الكلي = خلص النطاق).
  /// بيتحسب من أول صفحة لسه ما اتقرأتش، فهو بيمشي ورا القراءة فعلًا مش
  /// ورا تاريخ النهارده: لو قرأ نصيبين في يوم واحد، بيرجع 2.
  static int completedPortionsOf(WirdPlan p) {
    final custom = customPortions(p);
    if (custom != null) {
      var n = 0;
      for (final portion in custom) {
        var all = true;
        for (var pg = portion.startPage; pg <= portion.endPage; pg++) {
          if (!p.khatmaRead.contains(pg)) {
            all = false;
            break;
          }
        }
        if (!all) break;
        n++;
      }
      return n;
    }
    final total = portionsTotalOf(p);
    if (total <= 0) return 0;
    final first = positionPage(p);
    if (first == 0) return total;
    return KhatmaMath.portionIndexOf(
      startPage: p.scopeStartPage,
      dailyPages: dailyPagesOf(p),
      page: first,
    ).clamp(0, total);
  }

  /// النصيب اللي المستخدم واقف عنده دلوقتي — ده اللي بيتعرض في الكارت
  /// وبيمشي مع «تم الانتهاء». فاضي لو النطاق كله اتقرأ.
  static KhatmaPortion currentPortion(WirdPlan p) =>
      portionFor(p, completedPortionsOf(p));

  /// أول آية لسه ما اتقرأتش في الخطة — بالآية مش بالصفحة.
  /// ده اللي بيتعرض في «واقف عند» وبيبدأ منه التظليل الأخضر.
  ///
  /// الختمة وورد الصفحات: أول آية في أول صفحة لسه ما اتقرأتش. بس لو المستخدم
  /// وقف في نص صفحة (الموضع محفوظ بالآية في [WirdPlan.cursor]، وضغط على شيب
  /// الورد مثلاً)، البداية تبقى اللي بعد الآية اللي وقف عندها — مش أول آية في
  /// الصفحة اللي بعدها. من غير ده، الوقوف عند 149 كان بيقول 152 (أول آية في
  /// الصفحة التالية) والتظليل الأخضر مكانه ما بيتحركش.
  /// النطاق: اللي بعد آخرة اللي وقف عنده (النطاق بيتكرر كل يوم).
  /// 0 لو مفيش حاجة فاضلة.
  static int firstUnreadAyah(WirdPlan p, WirdQuran q) {
    if (p.isRange) {
      if (p.rangeStart < 1 || p.rangeEnd < p.rangeStart) return 0;
      if (todayDone(p) >= p.rangeEnd - p.rangeStart + 1) return 0;
      if (p.cursorDay == todayKey() &&
          p.cursor >= p.rangeStart &&
          p.cursor < p.rangeEnd) {
        return p.cursor + 1;
      }
      return p.rangeStart;
    }
    final block = currentBlock(p);
    if (block.isEmpty) return 0;
    // لو المستخدم وقف في نص صفحة، اللي بعد الآية اللي وقف عندها هو أول حاجة
    // لسه ما اتقريتش — حتى لو الصفحة نفسها متسجلة.
    if (p.cursor > 0) {
      final cursorPage = q.pageOfAyah(p.cursor);
      final insideBlock = cursorPage >= block.first && cursorPage <= block.last;
      if (insideBlock && p.cursor < q.lastAyahOfPage(cursorPage)) {
        return p.cursor + 1;
      }
    }
    // غير كده: أول آية في أول صفحة لسه ما اتقرأتش في الكتلة.
    var firstPage = block.first;
    for (final pg in block) {
      if (!p.khatmaRead.contains(pg)) {
        firstPage = pg;
        break;
      }
    }
    return q.firstAyahOfPage(firstPage);
  }

  /// أطراف الورد الحالي: أول آية لسه ما اتقريتش وآخر آية في النصيب اللي
  /// المستخدم واقف عنده (أرقام الآيات العامة 1..6236). دي اللي بتتظلل بالأخضر.
  /// فاضية لو مفيش نصيب حالي (الورد خلص أو النطاق فاضي).
  static List<int> portionEdges(WirdPlan p, WirdQuran q) {
    if (p.isRange) {
      if (p.rangeStart < 1 || p.rangeEnd < p.rangeStart) return const <int>[];
      final first = firstUnreadAyah(p, q);
      if (first == 0) return const <int>[];
      return <int>{first, p.rangeEnd}.toList();
    }
    // الختمة والورد بالصفحات: النصيب = كتلة الصفحات اللي واقف عليها دلوقتي.
    final block = currentBlock(p);
    if (block.isEmpty) return const <int>[];
    final first = firstUnreadAyah(p, q);
    return <int>{
      first == 0 ? q.firstAyahOfPage(block.first) : first,
      q.lastAyahOfPage(block.last),
    }.toList();
  }

  // ---------- حدود الورد وشيب بطاقة الآية ----------

  /// حدود الخطة بالآيات: (أول آية، آخر آية).
  /// الختمة: من أول آية في أول صفحة في النطاق لآخر آية في آخر صفحة.
  /// النطاق: rangeStart..rangeEnd. ورد الصفحات: الكتلة الحالية.
  /// (0، 0) لو مفيش حدود معروفة.
  static (int, int) spanOf(WirdPlan p, WirdQuran q) {
    if (p.isRange) {
      if (p.rangeStart < 1 || p.rangeEnd < p.rangeStart) return (0, 0);
      return (p.rangeStart, p.rangeEnd);
    }
    if (p.hasScope) {
      return (
        q.firstAyahOfPage(p.scopeStartPage),
        q.lastAyahOfPage(p.scopeEndPage),
      );
    }
    final block = currentBlock(p);
    if (block.isEmpty) return (0, 0);
    return (q.firstAyahOfPage(block.first), q.lastAyahOfPage(block.last));
  }

  /// الورد خلص خالص: مفيش نصيب فاضل فيه.
  static bool planFinished(WirdPlan p) {
    if (p.isRange) return false; // النطاق بيتكرر كل يوم
    if (p.hasScope) return p.isFinished;
    return currentBlock(p).isEmpty;
  }

  /// الآية [g] جوه حدود الخطة (بغض النظر عن كونها اتقرأت أو لأ)؟
  static bool ayahInSpan(WirdPlan p, WirdQuran q, int g) {
    final (a, b) = spanOf(p, q);
    if (a < 1 || b < a) return false;
    return g >= a && g <= b;
  }

  /// الآية دي هتسجّل في الخطة دي، ولا هي برّه، ولا متسجلة قبل كده؟
  /// ده اللي شيب الورد في بطاقة الآية بيسأل عنه قبل ما يسجّل.
  static WirdAyahFit fitOf(WirdPlan p, WirdQuran q, int g) {
    if (planFinished(p)) return WirdAyahFit.finished;
    if (!ayahInSpan(p, q, g)) return WirdAyahFit.outside;
    if (p.isRange) {
      final total = p.rangeEnd - p.rangeStart + 1;
      if (total > 0 && todayDone(p) >= total) return WirdAyahFit.alreadyRead;
      if (p.cursorDay == todayKey() &&
          p.cursor >= p.rangeStart &&
          p.cursor >= g) {
        return WirdAyahFit.alreadyRead;
      }
      return WirdAyahFit.inside;
    }
    // متسجلة قبل كده = قبل أول آية لسه ما اتقرأتش. الصفحة ممكن تكون متسجلة
    // والمستخدم وقف في نصها، فالآيات اللي بعد موقفه لسه ما اتقريتش.
    final first = firstUnreadAyah(p, q);
    if (first != 0 && g < first) return WirdAyahFit.alreadyRead;
    return WirdAyahFit.inside;
  }

  /// حدود الخطة بالكلام: «من التوبة 10 لـ التوبة 20» أو «من صفحة 5 لصفحة 7».
  static String spanLabel(WirdPlan p, WirdQuran q) {
    if (p.isRange) {
      if (p.rangeStart < 1 || p.rangeEnd < p.rangeStart) return '';
      return 'من ${q.shortLabel(p.rangeStart)} لـ ${q.shortLabel(p.rangeEnd)}';
    }
    if (p.hasScope) {
      return 'من صفحة ${p.scopeStartPage} لصفحة ${p.scopeEndPage}';
    }
    final block = currentBlock(p);
    if (block.isEmpty) return '';
    return 'من صفحة ${block.first} لصفحة ${block.last}';
  }

  /// رقم اليوم اللي بيتعرض في الكارت (1 = أول يوم في الختمة).
  static int currentDayNumber(WirdPlan p) {
    final total = portionsTotalOf(p);
    final n = completedPortionsOf(p) + 1;
    if (total < 1) return 1;
    return n.clamp(1, total);
  }

  /// كام نصيب فات من غير قراءة (بعد ما نشيل نصيب النهارده).
  static int behindDays(WirdPlan p) => KhatmaMath.missedDays(
    completedPortions: completedPortionsOf(p),
    dayIndex: dayIndex(p),
  );

  /// كام نصيب خلصهم زيادة عن نصيب النهارده.
  static int aheadDays(WirdPlan p) => KhatmaMath.aheadDays(
    completedPortions: completedPortionsOf(p),
    dayIndex: dayIndex(p),
  );

  /// نصيب النهارده نفسه (بالنصيبة) اتقفل؟ لو المستخدم لسه بيلحق أيام فاتت،
  /// ده بيرجع false حتى لو قفل نصيب النهارده.
  static bool duePortionDone(WirdPlan p) =>
      completedPortionsOf(p) > dayIndex(p);

  static int readPagesOf(WirdPlan p) =>
      KhatmaMath.readInRange(p.khatmaRead, p.scopeStartPage, p.scopeEndPage);

  static double progressOf(WirdPlan p) => KhatmaMath.progress(
    readPages: readPagesOf(p),
    totalPages: totalPagesOf(p),
  );

  /// عدد الأيام اللي نصيبها اتقرأ كامل.
  static int completedDaysOf(WirdPlan p) {
    final custom = customPortions(p);
    final lastDay = daysTotalOf(p) - 1;
    final upto = dayIndex(p) < lastDay ? dayIndex(p) : lastDay;
    if (custom != null) {
      var n = 0;
      for (var i = 0; i <= upto && i < custom.length; i++) {
        var all = true;
        for (var pg = custom[i].startPage; pg <= custom[i].endPage; pg++) {
          if (!p.khatmaRead.contains(pg)) {
            all = false;
            break;
          }
        }
        if (all) n++;
      }
      return n;
    }
    return KhatmaMath.completedDays(
      startPage: p.scopeStartPage,
      endPage: p.scopeEndPage,
      dailyPages: dailyPagesOf(p),
      read: p.khatmaRead,
      uptoDayIndex: upto,
    );
  }

  static bool portionDone(WirdPlan p, KhatmaPortion portion) {
    if (portion.isEmpty) return true;
    for (var pg = portion.startPage; pg <= portion.endPage; pg++) {
      if (!p.khatmaRead.contains(pg)) return false;
    }
    return true;
  }

  static bool todayDoneFlag(WirdPlan p) =>
      p.isFinished || portionDone(p, todayPortion(p));

  /// الموضع اللي واقف عنده: أول صفحة لسه ما اتقرأتش في النطاق. 0 لو خلص.
  static int positionPage(WirdPlan p) =>
      KhatmaMath.firstUnreadPage(p.khatmaRead, p.scopeStartPage, p.scopeEndPage);

  /// صفحة زرار «افتح» في كارت الختمة: صفحة الآية اللي مكتوبة في «واقف عند».
  ///
  /// [positionPage] بيعد بالصفحات، فلو الصفحة اتسجلت والوقوف في نصها بيرجّع
  /// الصفحة اللي بعدها، والكارت في نفس الوقت بيعرض آية من الصفحة اللي قبلها.
  /// هنا بناخد صفحة الآية نفسها، ولما مفيش آية (خلص النطاق) بنرجع للموضع
  /// بالصفحة.
  static int positionAyahPage(WirdPlan p, WirdQuran q) {
    final ayah = firstUnreadAyah(p, q);
    if (ayah != 0) return q.pageOfAyah(ayah);
    return positionPage(p);
  }

  /// إنشاء ختمة جديدة. النطاق بالصفحات جاهز من الواجهة (WirdQuran).
  static Future<WirdPlan> createKhatma({
    required String name,
    required int colorIndex,
    required String scopeUnit,
    required int scopeFrom,
    required int scopeTo,
    required int scopeStartPage,
    required int scopeEndPage,
    required int dailyPages,
    required int days,
    WirdPortionUnit? portionUnit,
    int portionCount = 0,
  }) async {
    final total = KhatmaMath.totalPages(scopeStartPage, scopeEndPage);
    final daily = total <= 0
        ? khatmaMinDailyPages
        : dailyPages.clamp(khatmaMinDailyPages, total);
    final plan = WirdPlan(
      id: newId(),
      name: name,
      kind: WirdKind.khatma,
      unit: WirdUnit.pages,
      amount: daily,
      createdOn: todayKey(),
      startPage: scopeStartPage,
      khatmaDays: days,
      khatmaStart: todayKey(),
      colorIndex: colorIndex,
      portionUnit: portionUnit,
      portionCount: portionCount,
      scopeUnit: scopeUnit,
      scopeFrom: scopeFrom,
      scopeTo: scopeTo,
      scopeStartPage: scopeStartPage,
      scopeEndPage: scopeEndPage,
      durationDays: days,
      startedOn: todayKey(),
    );
    await savePlan(plan);
    return plan;
  }

  static Future<void> deleteKhatma(String id) => deletePlan(id);

  /// «تم الانتهاء»: بيقفل النصيب اللي المستخدم واقف عنده (من أول صفحة لسه ما
  /// اتقرأتش لآخر النصيب)، وبعدها بيتعرض النصيب اللي بعده على طول، فيقدر يقرأ
  /// تاني في نفس اليوم. كل ضغطة = نصيب واحد.
  static Future<int> completeCurrentPortion(WirdPlan p) async {
    if (!p.hasScope) return 0;
    final data = await load();
    final portion = currentPortion(p);
    if (portion.isEmpty) return 0;
    final key = todayKey();
    final set = p.log.putIfAbsent(key, () => <int>{});
    var added = 0;
    for (var pg = portion.startPage; pg <= portion.endPage; pg++) {
      if (pg < p.scopeStartPage || pg > p.scopeEndPage) continue;
      p.khatmaRead.add(pg);
      if (set.add(pg)) added++;
    }
    p.targets.putIfAbsent(key, () => dailyPagesOf(p));
    if (positionPage(p) == 0) p.finishedOn ??= key;
    data.lastPlanId = p.id;
    await save(data);
    return added;
  }

  /// تراجع عن آخر نصيب اتسجل النهارده (لو دُس بالغلط). بينزّل نصيب واحد بس،
  /// مش كل تسجيل النهارده، عشان لو قرأ نصيبين يرجّع واحد ويسيب التاني.
  static Future<int> undoLastPortion(WirdPlan p) async {
    final data = await load();
    final key = todayKey();
    final todayLog = p.log[key];
    if (todayLog == null || todayLog.isEmpty) return 0;
    var lastPage = 0;
    for (final pg in todayLog) {
      if (pg > lastPage) lastPage = pg;
    }
    final portion = portionFor(p, portionIndexOfPage(p, lastPage));
    final removed = <int>{};
    for (final pg in todayLog) {
      final inside = portion.isEmpty ||
          (pg >= portion.startPage && pg <= portion.endPage);
      if (inside) removed.add(pg);
    }
    final others = <int>{};
    for (final e in p.log.entries) {
      if (e.key != key) others.addAll(e.value);
    }
    for (final pg in removed) {
      if (!others.contains(pg)) p.khatmaRead.remove(pg);
    }
    todayLog.removeAll(removed);
    if (todayLog.isEmpty) p.log.remove(key);
    // الموضع بالآية بقى مش صح بعد التراجع (الصفحة اللي كان فيها اتشالت)،
    // فبنرجّع الموضع للصفحة.
    if (!p.isRange && removed.isNotEmpty) {
      p.cursor = 0;
      p.cursorDay = null;
    }
    if (p.finishedOn != null && positionPage(p) != 0) p.finishedOn = null;
    data.lastPlanId = p.id;
    await save(data);
    return removed.length;
  }

  /// رقم النصيب اللي فيه الصفحة [page].
  static int portionIndexOfPage(WirdPlan p, int page) {
    final custom = customPortions(p);
    if (custom != null) {
      for (var i = 0; i < custom.length; i++) {
        if (page <= custom[i].endPage) return i;
      }
      return custom.isEmpty ? 0 : custom.length - 1;
    }
    return KhatmaMath.portionIndexOf(
      startPage: p.scopeStartPage,
      dailyPages: dailyPagesOf(p),
      page: page,
    );
  }

  /// نصيب النهارده بالصفحات: للخطة المقسومة بالربع/الحزب/الجزء بناخد طول
  /// النصيب اللي واقف عليه دلوقتي (بيتغيّر من ربع لربع).
  static int _todayTargetOf(WirdPlan p) =>
      p.isPortioned ? currentBlock(p).length : p.amount;

  /// نصيب النهارده بالصفحات.
  static int todayPortionPages(WirdPlan p) => _todayTargetOf(p);

  /// الهدف اللي كان ساري في يوم معين (للختمة: نصيب اليوم ده بالصفحات).
  static int targetForDay(WirdPlan p, String day) {
    if (p.hasScope) {
      final portion = portionFor(p, dayIndexOf(p, day));
      return portion.pages;
    }
    if (p.isPortioned && day == todayKey()) {
      final n = currentBlock(p).length;
      if (n > 0) return n;
    }
    return p.targetFor(day);
  }

  // ---------- حسابات ----------
  static int doneOn(WirdPlan p, String day) => p.log[day]?.length ?? 0;

  static int todayDone(WirdPlan p) => doneOn(p, todayKey());

  /// الناقص من ورد امبارح (0 لو خلّصه، أو لو الخطة لسه ما كانتش موجودة).
  /// ده حساب بس: سجل امبارح نفسه ما بيتغيّرش.
  static int lateOwed(WirdPlan p) {
    final y = dayOffsetKey(1);
    if (y.compareTo(p.createdOn) < 0) return 0;
    if (p.isKhatma && p.khatmaRead.length >= wirdTotalPages) return 0;
    if (p.hasScope && p.isFinished) return 0;
    return (targetForDay(p, y) - doneOn(p, y)).clamp(0, 100000);
  }

  static int todayTarget(WirdPlan p) => targetForDay(p, todayKey());

  /// ورد النهارده الكلي = ورد امبارح المتأخر (لو فيه) + ورد النهارده.
  static int todayTotal(WirdPlan p) => lateOwed(p) + todayTarget(p);

  static int todayLeft(WirdPlan p) =>
      (todayTotal(p) - todayDone(p)).clamp(0, 100000);

  static int lateLeft(WirdPlan p) => (lateOwed(p) - todayDone(p)).clamp(0, 100000);

  static bool todayComplete(WirdPlan p) => todayLeft(p) == 0;

  static WirdDayStatus status(WirdPlan p, String day) {
    final t = todayKey();
    if (day.compareTo(t) > 0) return WirdDayStatus.future;
    if (day.compareTo(p.createdOn) < 0) return WirdDayStatus.notStarted;
    final done = doneOn(p, day);
    if (day == t) {
      if (todayComplete(p)) return WirdDayStatus.complete;
      return done > 0 ? WirdDayStatus.partial : WirdDayStatus.none;
    }
    if (done >= targetForDay(p, day)) return WirdDayStatus.complete;
    return done > 0 ? WirdDayStatus.partial : WirdDayStatus.none;
  }

  /// أيام متتالية اكتمل فيها الورد. النهارده بيتعد لو اكتمل، وإلا نبدأ من امبارح.
  static int streak(WirdPlan p) {
    var day = today();
    if (status(p, dayKey(day)) != WirdDayStatus.complete) {
      day = day.subtract(const Duration(days: 1));
    }
    var n = 0;
    while (status(p, dayKey(day)) == WirdDayStatus.complete) {
      n++;
      day = day.subtract(const Duration(days: 1));
    }
    return n;
  }

  /// الأسبوع (من السبت لحد الجمعة) اللي فيه النهارده.
  static List<String> weekDays() {
    final t = today();
    // weekday: الاثنين=1 ... الأحد=7. السبت=6.
    final sinceSat = (t.weekday - DateTime.saturday + 7) % 7;
    final sat = t.subtract(Duration(days: sinceSat));
    return [for (var i = 0; i < 7; i++) dayKey(sat.add(Duration(days: i)))];
  }

  /// تقدّم الجلسات (بعد الفجر...) من الورد اللي اتعمل النهارده فعلًا.
  /// ورد امبارح المتأخر بيتسدد الأول، وبعده جلسات النهارده بالترتيب.
  static List<(WirdSession, bool, int)> sessionProgress(WirdPlan p) {
    var left = (todayDone(p) - lateOwed(p)).clamp(0, 100000);
    final out = <(WirdSession, bool, int)>[];
    for (final s in p.sessions) {
      final got = left >= s.amount ? s.amount : left;
      out.add((s, got >= s.amount, got));
      left -= got;
    }
    return out;
  }

  // ---------- تسجيل القراءة ----------
  // ---------- كتلة الورد الحالية (صفحات/أجزاء/ختمة) ----------

  /// ترتيب الصفحة في الورد (0 = أول صفحة في الورد).
  static int seqIndex(WirdPlan p, int page) =>
      (page - p.startPage + wirdTotalPages) % wirdTotalPages;

  static int pageAt(WirdPlan p, int i) => ((p.startPage - 1 + i) % wirdTotalPages) + 1;

  /// أنصبة الخطة المقسومة بالربع/الحزب/الجزء (فاضية لغيرها).
  static List<WirdPortion> portionsOf(WirdPlan p) {
    final unit = p.portionUnit;
    if (unit == null || !p.isPortioned) return const <WirdPortion>[];
    return WirdPortions.sequence(
      startPage: p.startPage,
      unit: unit,
      count: p.portionCount,
    );
  }

  /// صفحات الكتلة الحالية بالترتيب: أول كتلة فيها صفحة لسه ما اتسجلتش.
  /// فاضية لو الورد كله اتسجل (أو لو الخطة نطاق آيات).
  static List<int> currentBlock(WirdPlan p) {
    if (p.isRange) return const <int>[];
    // الختمة: الكتلة الحالية = النصيب اللي واقف عنده (مش كتل بتحسب من أول المصحف).
    if (p.hasScope) {
      final portion = currentPortion(p);
      if (portion.isEmpty) return const <int>[];
      return [for (var pg = portion.startPage; pg <= portion.endPage; pg++) pg];
    }
    final n = p.amount < 1 ? 1 : p.amount;
    if (p.isPortioned) {
      for (final portion in portionsOf(p)) {
        for (final pg in portion.pageList) {
          if (!p.khatmaRead.contains(pg)) return portion.pageList;
        }
      }
      return const <int>[];
    }
    for (var lo = 0; lo < wirdTotalPages; lo += n) {
      final hi = (lo + n - 1) < wirdTotalPages - 1 ? lo + n - 1 : wirdTotalPages - 1;
      var pending = false;
      for (var i = lo; i <= hi; i++) {
        if (!p.khatmaRead.contains(pageAt(p, i))) {
          pending = true;
          break;
        }
      }
      if (pending) return [for (var i = lo; i <= hi; i++) pageAt(p, i)];
    }
    return const <int>[];
  }

  /// صفحات الكتلة الحالية اللي لسه ما اتسجلتش.
  static List<int> pendingPages(WirdPlan p) =>
      [for (final pg in currentBlock(p)) if (!p.khatmaRead.contains(pg)) pg];

  /// الصفحة دي لسه عليها ورد (جوه الكتلة الحالية ولسه ما اتسجلتش)؟
  /// للنطاق: الصفحة جوه صفحات النطاق وورد النهارده لسه ما خلصش.
  static bool pageInWird(WirdPlan p, WirdQuran q, int page) {
    if (p.isRange) {
      if (todayDone(p) >= p.rangeEnd - p.rangeStart + 1) return false;
      return page >= q.pageOfAyah(p.rangeStart) && page <= q.pageOfAyah(p.rangeEnd);
    }
    // الختمة: أي صفحة في النطاق لسه ما اتقرأتش.
    if (p.hasScope) {
      return page >= p.scopeStartPage &&
          page <= p.scopeEndPage &&
          !p.khatmaRead.contains(page);
    }
    return pendingPages(p).contains(page);
  }

  /// معاينة "تمت القراءة حتى هنا" عند الآية [g] (رقم عام).
  static WirdMarkPreview previewUntil(WirdPlan p, WirdQuran q, int g) {
    final todaySet = p.log[todayKey()] ?? const <int>{};
    // الختمة: من أول صفحة لسه ما اتقرأتش لحد صفحة الآية دي، وفي حدود النطاق.
    if (p.hasScope) {
      final page = q.pageOfAyah(g);
      if (page < p.scopeStartPage) {
        return WirdMarkPreview(
          items: const [],
          newCount: 0,
          cursor: g,
          moveCursor: true,
          needsConfirm: false,
        );
      }
      final to = page > p.scopeEndPage ? p.scopeEndPage : page;
      final items = <int>[];
      for (var pg = p.scopeStartPage; pg <= to; pg++) {
        if (!p.khatmaRead.contains(pg)) items.add(pg);
      }
      return WirdMarkPreview(
        items: items,
        newCount: items.where((x) => !todaySet.contains(x)).length,
        cursor: g > p.cursor ? g : p.cursor,
        moveCursor: g > p.cursor,
        needsConfirm: items.length > 3,
      );
    }
    if (p.isRange) {
      if (g < p.rangeStart) {
        return WirdMarkPreview(items: const [], newCount: 0, cursor: g, moveCursor: true, needsConfirm: false);
      }
      final resume = p.cursorDay == todayKey() && p.cursor >= p.rangeStart;
      final start = resume ? p.cursor + 1 : p.rangeStart;
      final end = g < p.rangeEnd ? g : p.rangeEnd;
      final items = <int>[for (var a = start; a <= end; a++) a];
      return WirdMarkPreview(
        items: items,
        newCount: items.where((a) => !todaySet.contains(a)).length,
        cursor: g,
        moveCursor: true,
        needsConfirm: false,
      );
    }
    // صفحات: بنحسب بس صفحات الكتلة الحالية اللي اتعدّت لحد الآية دي.
    final block = currentBlock(p);
    final page = q.pageOfAyah(g);
    final items = <int>[];
    if (block.isNotEmpty) {
      final pageSeq = seqIndex(p, page);
      final doneSeq = pageSeq - (q.endsPage(g) ? 0 : 1); // آخر ترتيب اتخلص بالكامل
      if (pageSeq >= seqIndex(p, block.first) && doneSeq >= 0) {
        for (final pg in block) {
          if (!p.khatmaRead.contains(pg) && seqIndex(p, pg) <= doneSeq) items.add(pg);
        }
      }
    }
    return WirdMarkPreview(
      items: items,
      newCount: items.where((x) => !todaySet.contains(x)).length,
      cursor: g > p.cursor ? g : p.cursor,
      moveCursor: g > p.cursor,
      needsConfirm: false,
    );
  }

  static Future<void> applyMark(WirdPlan p, WirdMarkPreview m) async {
    final data = await load();
    final key = todayKey();
    final target = _todayTargetOf(p);
    final set = p.log.putIfAbsent(key, () => <int>{});
    set.addAll(m.items);
    if (!p.isRange) p.khatmaRead.addAll(m.items);
    if (m.moveCursor) {
      p.cursor = m.cursor;
      p.cursorDay = key;
    }
    p.targets.putIfAbsent(key, () => target > 0 ? target : p.amount);
    data.lastPlanId = p.id;
    await save(data);
  }

  /// تسجيل صفحات يدوي (للحفظ والمراجعة والصوتي) من صفحة إلى صفحة.
  static Future<int> addPages(WirdPlan p, int from, int to) async {
    if (p.isRange) return 0;
    final a = from < to ? from : to;
    final b = from < to ? to : from;
    final data = await load();
    final key = todayKey();
    final target = _todayTargetOf(p);
    final set = p.log.putIfAbsent(key, () => <int>{});
    var added = 0;
    for (var pg = a; pg <= b; pg++) {
      if (pg < 1 || pg > wirdTotalPages) continue;
      if (set.add(pg)) added++;
      p.khatmaRead.add(pg);
    }
    p.targets.putIfAbsent(key, () => target > 0 ? target : p.amount);
    data.lastPlanId = p.id;
    await save(data);
    return added;
  }

  /// مسح تسجيل النهارده لخطة (لو سجّل غلط). أيام زمان ما بتتأثرش.
  static Future<void> clearToday(WirdPlan p) async {
    final data = await load();
    final key = todayKey();
    final removed = p.log.remove(key) ?? <int>{};
    if (!p.isRange) {
      final others = <int>{for (final e in p.log.values) ...e};
      for (final x in removed) {
        if (!others.contains(x)) p.khatmaRead.remove(x);
      }
      if (removed.isNotEmpty) {
        p.cursor = 0;
        p.cursorDay = null;
      }
    }
    await save(data);
  }

  /// الصفحة اللي نروحلها: أول صفحة لسه ما اتسجلتش في كتلة الورد الحالية.
  /// للنطاق: موضع الوقوف النهارده أو أول النطاق.
  static int resumePage(WirdPlan p, WirdQuran q, int? fallbackPage) {
    if (p.isRange) {
      if (p.cursorDay == todayKey() && p.cursor >= p.rangeStart && p.cursor < p.rangeEnd) {
        return q.pageOfAyah(p.cursor + 1);
      }
      return q.pageOfAyah(p.rangeStart);
    }
    final pending = pendingPages(p);
    if (pending.isNotEmpty) return pending.first;
    return p.startPage.clamp(1, wirdTotalPages);
  }
}

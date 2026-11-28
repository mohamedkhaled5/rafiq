// تخزين وحساب الورد. كل حاجة في ملف صغير (wird_v2.json) من غير قاعدة بيانات
// ولا إنترنت. الأرقام بس: مفيش نص قرآن بيتولّد أو بيتغيّر.

import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';
import 'package:rafiq/features/wird/data/wird_hooks.dart';
import 'package:rafiq/features/wird/data/wird_models.dart';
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

class WirdStore {
  static const _fileName = 'wird_v2.json';
  static WirdData? _cache;
  static Future<void> _queue = Future<void>.value();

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
  static Future<File> _file() async {
    final dir = await getApplicationSupportDirectory();
    return File('${dir.path}/$_fileName');
  }

  static Future<WirdData> load() async {
    final cached = _cache;
    if (cached != null) return cached;
    WirdData data;
    try {
      final file = await _file();
      data = await file.exists()
          ? WirdData.fromJson(
              Map<String, dynamic>.from(jsonDecode(await file.readAsString()) as Map),
            )
          : WirdData();
    } catch (e) {
      debugPrint('WirdStore.load failed: $e');
      data = WirdData();
    }
    return _cache = data;
  }

  static Future<void> save(WirdData data) {
    _cache = data;
    final cutoff = dayOffsetKey(120);
    for (final p in data.plans) {
      // الختمة بتحتفظ بكل سجلها عشان تقدر تحسب صفحاتها صح.
      if (!p.isKhatma) p.log.removeWhere((k, _) => k.compareTo(cutoff) < 0);
    }
    final json = jsonEncode(data.toJson());
    _queue = _queue.then((_) async {
      try {
        final file = await _file();
        await file.writeAsString(json, flush: true);
      } catch (e) {
        debugPrint('WirdStore.save failed: $e');
      }
    });
    changes.value++;
    try {
      WirdHooks.onChanged();
    } catch (e) {
      debugPrint('WirdHooks.onChanged failed: $e');
    }
    return _queue;
  }

  static String newId() => DateTime.now().microsecondsSinceEpoch.toString();

  // ---------- خطط ----------
  static Future<void> savePlan(WirdPlan plan) async {
    final data = await load();
    final i = data.plans.indexWhere((p) => p.id == plan.id);
    // الهدف الجديد يسري من النهارده، وأيام زمان تفضل بهدفها القديم.
    plan.targets[todayKey()] = plan.amount;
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

  // ---------- حسابات ----------
  static int doneOn(WirdPlan p, String day) => p.log[day]?.length ?? 0;

  static int todayDone(WirdPlan p) => doneOn(p, todayKey());

  /// الناقص من ورد امبارح (0 لو خلّصه، أو لو الخطة لسه ما كانتش موجودة).
  /// ده حساب بس: سجل امبارح نفسه ما بيتغيّرش.
  static int lateOwed(WirdPlan p) {
    final y = dayOffsetKey(1);
    if (y.compareTo(p.createdOn) < 0) return 0;
    if (p.isKhatma && p.khatmaRead.length >= wirdTotalPages) return 0;
    return (p.targetFor(y) - doneOn(p, y)).clamp(0, 100000);
  }

  static int todayTarget(WirdPlan p) => p.targetFor(todayKey());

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
    if (done >= p.targetFor(day)) return WirdDayStatus.complete;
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

  /// صفحات الكتلة الحالية بالترتيب: أول كتلة فيها صفحة لسه ما اتسجلتش.
  /// فاضية لو الورد كله اتسجل (أو لو الخطة نطاق آيات).
  static List<int> currentBlock(WirdPlan p) {
    if (p.isRange) return const <int>[];
    final n = p.amount < 1 ? 1 : p.amount;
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
    return pendingPages(p).contains(page);
  }

  /// معاينة "تمت القراءة حتى هنا" عند الآية [g] (رقم عام).
  static WirdMarkPreview previewUntil(WirdPlan p, WirdQuran q, int g) {
    final todaySet = p.log[todayKey()] ?? const <int>{};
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

  /// معاينة "خلصت الصفحة" لصفحة [page].
  static WirdMarkPreview previewFinishPage(WirdPlan p, WirdQuran q, int page) {
    final g = q.lastAyahOfPage(page);
    if (p.isRange) return previewUntil(p, q, g);
    final pending = pendingPages(p);
    final ok = pending.contains(page);
    return WirdMarkPreview(
      items: ok ? [page] : const <int>[],
      newCount: ok ? 1 : 0,
      cursor: g > p.cursor ? g : p.cursor,
      moveCursor: ok && g > p.cursor,
      needsConfirm: false,
    );
  }

  static Future<void> applyMark(WirdPlan p, WirdMarkPreview m) async {
    final data = await load();
    final key = todayKey();
    final set = p.log.putIfAbsent(key, () => <int>{});
    set.addAll(m.items);
    if (!p.isRange) p.khatmaRead.addAll(m.items);
    if (m.moveCursor) {
      p.cursor = m.cursor;
      p.cursorDay = key;
    }
    p.targets.putIfAbsent(key, () => p.amount);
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
    final set = p.log.putIfAbsent(key, () => <int>{});
    var added = 0;
    for (var pg = a; pg <= b; pg++) {
      if (pg < 1 || pg > wirdTotalPages) continue;
      if (set.add(pg)) added++;
      p.khatmaRead.add(pg);
    }
    p.targets.putIfAbsent(key, () => p.amount);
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

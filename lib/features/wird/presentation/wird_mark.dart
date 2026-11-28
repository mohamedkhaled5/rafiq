// تسجيل القراءة من المصحف: "تمت القراءة حتى هنا" و"خلصت الصفحة".
// بيختار الخطة (لو فيه أكتر من واحدة)، ويعرض اللي هيتسجل قبل الحفظ لو القفزة كبيرة.

import 'package:flutter/material.dart';
import 'package:rafiq/features/wird/data/wird_quran.dart';
import 'package:rafiq/features/wird/data/wird_store.dart';

enum _Choice { all, positionOnly, singlePage, cancel }

class WirdMark {
  /// الصفحة دي عليها ورد (في كتلة ورد حالية لسه ما اتسجلتش)؟ بيتحكم في ظهور
  /// الأزرار في المصحف.
  static Future<bool> pageHasWird(int page) async {
    final data = await WirdStore.load();
    if (data.plans.isEmpty) return false;
    final q = await WirdQuran.load();
    for (final p in data.plans) {
      if (WirdStore.pageInWird(p, q, page)) return true;
    }
    return false;
  }

  /// "تمت القراءة حتى هنا" عند آية [global] (رقم عام 1..6236).
  static Future<void> untilAyah(BuildContext context, int global) =>
      _run(context, global: global, page: null);

  /// "خلصت الصفحة" لصفحة [page].
  static Future<void> finishPage(BuildContext context, int page) =>
      _run(context, global: null, page: page);

  static void _toast(BuildContext context, String text) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(duration: const Duration(seconds: 3), content: Text(text)));
  }

  static Future<void> _run(BuildContext context, {int? global, int? page}) async {
    final data = await WirdStore.load();
    if (!context.mounted) return;
    if (data.plans.isEmpty) {
      _toast(context, 'مفيش خطة ورد لسه. افتح "ورد القراءة والختمة" من القائمة وأنشئ خطة.');
      return;
    }
    WirdPlan? picked;
    if (data.plans.length == 1) {
      picked = data.plans.first;
    } else {
      picked = await showModalBottomSheet<WirdPlan>(
        context: context,
        builder: (ctx) => _PlanPicker(plans: data.plans, lastId: data.lastPlanId),
      );
    }
    if (picked == null || !context.mounted) return;
    final WirdPlan plan = picked;
    final WirdQuran q;
    try {
      q = await WirdQuran.load();
    } catch (e) {
      if (context.mounted) _toast(context, 'تعذر تحميل بيانات المصحف: $e');
      return;
    }
    if (!context.mounted) return;

    var m = page != null
        ? WirdStore.previewFinishPage(plan, q, page)
        : WirdStore.previewUntil(plan, q, global!);

    if (m.needsConfirm) {
      final choice = await showDialog<_Choice>(
        context: context,
        builder: (_) => _ConfirmDialog(
          count: m.newCount,
          unit: plan.unitWord,
          planName: plan.name,
          canSingle: page != null && !plan.isRange,
        ),
      );
      if (choice == null || choice == _Choice.cancel || !context.mounted) return;
      if (choice == _Choice.positionOnly) {
        m = WirdMarkPreview(items: const [], newCount: 0, cursor: m.cursor, moveCursor: true, needsConfirm: false);
      } else if (choice == _Choice.singlePage) {
        m = WirdMarkPreview(items: [page!], newCount: 1, cursor: m.cursor, moveCursor: true, needsConfirm: false);
      }
    }

    await WirdStore.applyMark(plan, m);
    if (!context.mounted) return;
    final done = WirdStore.todayDone(plan);
    final total = WirdStore.todayTotal(plan);
    final String msg;
    if (m.newCount == 0) {
      msg = m.items.isEmpty
          ? (m.moveCursor
              ? 'اتسجل موضع وقوفك في "${plan.name}". مفيش ${plan.unitWord} جديدة اتحسبت.'
              : 'الصفحة دي مش في كتلة وردك الحالية في "${plan.name}".')
          : 'الصفحات دي متسجلة قبل كده النهارده في "${plan.name}".';
    } else {
      msg = 'اتسجل ${m.newCount} ${plan.unitWord} في "${plan.name}". ورد النهارده: $done من $total.';
    }
    _toast(context, msg);
  }
}

class _PlanPicker extends StatelessWidget {
  const _PlanPicker({required this.plans, required this.lastId});
  final List<WirdPlan> plans;
  final String? lastId;

  @override
  Widget build(BuildContext context) {
    final sorted = [...plans]..sort((a, b) => (b.id == lastId ? 1 : 0) - (a.id == lastId ? 1 : 0));
    return Directionality(
      textDirection: TextDirection.rtl,
      child: SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Padding(
              padding: EdgeInsets.all(16),
              child: Text('سجّل القراءة في أنهي ورد؟', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
            ),
            for (final p in sorted)
              ListTile(
                leading: const Icon(Icons.event_available_outlined),
                title: Text(p.name),
                subtitle: Text(
                  '${p.kind.label} • النهارده ${WirdStore.todayDone(p)} من ${WirdStore.todayTotal(p)} ${p.unitWord}',
                ),
                onTap: () => Navigator.pop(context, p),
              ),
          ],
        ),
      ),
    );
  }
}

class _ConfirmDialog extends StatelessWidget {
  const _ConfirmDialog({
    required this.count,
    required this.unit,
    required this.planName,
    required this.canSingle,
  });
  final int count;
  final String unit;
  final String planName;
  final bool canSingle;

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.rtl,
      child: AlertDialog(
        title: const Text('تأكيد التسجيل'),
        content: Text(
          'ده هيسجل $count $unit في "$planName" مرة واحدة، لأن موضعك السابق بعيد عن المكان ده. لو انتقلت من مكان لمكان من غير قراءة، متسجّلش الكل.',
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, _Choice.all), child: Text('سجّل الـ$count')),
          if (canSingle)
            TextButton(
              onPressed: () => Navigator.pop(context, _Choice.singlePage),
              child: const Text('الصفحة دي بس'),
            ),
          TextButton(
            onPressed: () => Navigator.pop(context, _Choice.positionOnly),
            child: const Text('حرّك موضعي بس'),
          ),
          TextButton(onPressed: () => Navigator.pop(context, _Choice.cancel), child: const Text('إلغاء')),
        ],
      ),
    );
  }
}

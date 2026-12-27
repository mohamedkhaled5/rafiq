// تسجيل القراءة من المصحف: "تمت القراءة حتى هنا".
// بيختار الخطة (لو فيه أكتر من واحدة)، ويعرض اللي هيتسجل قبل الحفظ لو القفزة كبيرة.

import 'package:flutter/material.dart';
import 'package:rafiq/features/wird/data/wird_quran.dart';
import 'package:rafiq/features/wird/data/wird_store.dart';

enum _Choice { all, positionOnly, cancel }

class WirdMark {
  /// الصفحة دي عليها ورد (في كتلة ورد حالية لسه ما اتسجلتش)؟ بيتحكم في ظهور
  /// "تمت القراءة حتى هنا" في بطاقة الآية.
  static Future<bool> pageHasWird(int page) async {
    final data = await WirdStore.load();
    if (data.plans.isEmpty) return false;
    final q = await WirdQuran.load();
    for (final p in data.plans) {
      if (WirdStore.pageInWird(p, q, page)) return true;
    }
    return false;
  }

  /// أطراف الورد الحالي لكل الخطط: أول آية وآخر آية في نصيب كل ورد
  /// (أرقام عامة 1..6236). التكرار بيتشال لو خطتين ليهم نفس الطرف.
  static Future<List<int>> portionEdges() async {
    final data = await WirdStore.load();
    if (data.plans.isEmpty) return const <int>[];
    final q = await WirdQuran.load();
    final out = <int>{};
    for (final p in data.plans) {
      out.addAll(WirdStore.portionEdges(p, q));
    }
    return out.toList();
  }

  /// "تمت القراءة حتى هنا" عند آية [global] (رقم عام 1..6236).
  static Future<void> untilAyah(BuildContext context, int global) =>
      _run(context, global);

  /// شيب الورد في بطاقة الآية: يسجّل في الورد [plan] لحد الآية [global].
  /// لو الآية برّه حدود الورد، بيقول للمستخدم وخلاص من غير ما يغيّر حاجة.
  static Future<void> planAt(
    BuildContext context,
    WirdPlan plan,
    int global,
  ) async {
    final WirdQuran q;
    try {
      q = await WirdQuran.load();
    } catch (e) {
      if (context.mounted) _toast(context, 'تعذر تحميل بيانات المصحف: $e');
      return;
    }
    if (!context.mounted) return;
    if (WirdStore.fitOf(plan, q, global) == WirdAyahFit.outside) {
      final span = WirdStore.spanLabel(plan, q);
      _toast(
        context,
        'الآية دي خارج نطاق "${plan.name}"${span.isEmpty ? '' : ' ($span)'}. مفيش حاجة اتسجلت.',
      );
      return;
    }
    await _applyPreview(context, plan, q, global);
  }

  static void _toast(BuildContext context, String text) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(duration: const Duration(seconds: 3), content: Text(text)));
  }

  static Future<void> _run(BuildContext context, int global) async {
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
    await _applyPreview(context, plan, q, global);
  }

  /// المعاينة والتأكيد (لو القفزة كبيرة) والحفظ والرسالة.
  static Future<void> _applyPreview(
    BuildContext context,
    WirdPlan plan,
    WirdQuran q,
    int global,
  ) async {
    var m = WirdStore.previewUntil(plan, q, global);

    if (m.needsConfirm) {
      final choice = await showDialog<_Choice>(
        context: context,
        builder: (_) => _ConfirmDialog(
          count: m.newCount,
          unit: plan.unitWord,
          planName: plan.name,
        ),
      );
      if (choice == null || choice == _Choice.cancel || !context.mounted) return;
      if (choice == _Choice.positionOnly) {
        m = WirdMarkPreview(items: const [], newCount: 0, cursor: m.cursor, moveCursor: true, needsConfirm: false);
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
  });
  final int count;
  final String unit;
  final String planName;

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

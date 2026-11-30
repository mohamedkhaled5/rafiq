// لوحة الورد: كل أورادك في مكان واحد. من هنا تفتح ورد جديد أو تتابع ورد.
// لو اخترت "ابدأ من آخر موضع" الشاشة بترجّع رقم الصفحة للمصحف.

import 'package:rafiq/core/help/help_button.dart';
import 'package:flutter/material.dart';
import 'package:rafiq/features/wird/data/wird_store.dart';
import 'package:rafiq/features/wird/presentation/wird_plan_editor.dart';
import 'package:rafiq/features/wird/presentation/wird_plan_screen.dart';
import 'package:rafiq/features/wird/presentation/wird_reminders_screen.dart';

class WirdScreen extends StatefulWidget {
  const WirdScreen({super.key});

  @override
  State<WirdScreen> createState() => _WirdScreenState();
}

class _WirdScreenState extends State<WirdScreen> {
  WirdData? _data;

  @override
  void initState() {
    super.initState();
    WirdStore.changes.addListener(_reload);
    _reload();
  }

  @override
  void dispose() {
    WirdStore.changes.removeListener(_reload);
    super.dispose();
  }

  Future<void> _reload() async {
    final d = await WirdStore.load();
    if (mounted) setState(() => _data = d);
  }

  Future<void> _newPlan() async {
    await Navigator.of(context).push<bool>(MaterialPageRoute(builder: (_) => const WirdPlanEditor()));
    await _reload();
  }

  Future<void> _open(WirdPlan p) async {
    final page = await Navigator.of(context).push<int>(
      MaterialPageRoute(builder: (_) => WirdPlanScreen(planId: p.id)),
    );
    if (page != null && mounted) {
      Navigator.pop(context, page);
      return;
    }
    await _reload();
  }

  @override
  Widget build(BuildContext context) {
    final d = _data;
    final theme = Theme.of(context);
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('ورد القراءة والختمة'),
          centerTitle: true,
          actions: [
            const HelpButton(helpKey: 'wird'),
            IconButton(
              tooltip: 'التذكيرات',
              icon: const Icon(Icons.notifications_outlined),
              onPressed: () => Navigator.of(context).push<void>(
                MaterialPageRoute(builder: (_) => const WirdRemindersScreen()),
              ),
            ),
          ],
        ),
        floatingActionButton: (d == null || d.plans.isEmpty)
            ? null
            : FloatingActionButton.extended(
                onPressed: _newPlan,
                icon: const Icon(Icons.add),
                label: const Text('ورد جديد'),
              ),
        body: d == null
            ? const Center(child: CircularProgressIndicator())
            : d.plans.isEmpty
                ? _empty(theme)
                : ListView(
                    padding: const EdgeInsets.only(bottom: 90),
                    children: [
                      for (final p in d.plans) _planCard(p, theme),
                      Padding(
                        padding: const EdgeInsets.all(16),
                        child: Text(
                          'كل ورد ليه هدف وسجل مستقل. التسجيل من المصحف بزرار "تمت القراءة حتى هنا" أو "خلصت الصفحة".',
                          style: theme.textTheme.bodySmall,
                        ),
                      ),
                    ],
                  ),
      ),
    );
  }

  Widget _empty(ThemeData theme) => Center(
    child: Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.event_available_outlined, size: 56),
          const SizedBox(height: 12),
          Text('لسه معندكش ورد', style: theme.textTheme.titleLarge),
          const SizedBox(height: 8),
          const Text(
            'حدّد وردك اليومي بالصفحات أو الأجزاء أو سور وآيات، أو ابدأ ختمة في مدة، وتابع التزامك يوم بيوم.',
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 16),
          FilledButton.icon(
            onPressed: _newPlan,
            icon: const Icon(Icons.add),
            label: const Text('أنشئ وردك الأول'),
          ),
        ],
      ),
    ),
  );

  Widget _planCard(WirdPlan p, ThemeData theme) {
    final done = WirdStore.todayDone(p);
    final total = WirdStore.todayTotal(p);
    final late = WirdStore.lateLeft(p) > 0;
    return Card(
      margin: const EdgeInsets.fromLTRB(12, 8, 12, 0),
      child: InkWell(
        onTap: () => _open(p),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(p.name, style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold)),
                  ),
                  Text(p.kind.label, style: theme.textTheme.bodySmall),
                ],
              ),
              if (late)
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Text('متأخر يوم', style: TextStyle(color: theme.colorScheme.error)),
                ),
              const SizedBox(height: 10),
              LinearProgressIndicator(value: total == 0 ? 1 : (done / total).clamp(0.0, 1.0), minHeight: 8),
              const SizedBox(height: 6),
              Text(
                WirdStore.todayComplete(p)
                    ? 'وصلت لوردك النهارده ($done ${p.unitWord})'
                    : 'النهارده $done من $total ${p.unitWord}، والباقي ${WirdStore.todayLeft(p)}',
              ),
              Text('أيام متتالية: ${WirdStore.streak(p)}', style: theme.textTheme.bodySmall),
            ],
          ),
        ),
      ),
    );
  }
}

// متابعة خطة ورد واحدة: ملخص اليوم، المواعيد، إنجاز الأسبوع، وسجل آخر 7 أيام.

import 'package:rafiq/core/help/help_button.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:rafiq/features/mushaf/data/last_read_store.dart';
import 'package:rafiq/features/wird/data/wird_quran.dart';
import 'package:rafiq/features/wird/data/wird_store.dart';
import 'package:rafiq/features/wird/presentation/wird_plan_editor.dart';

const _weekLetters = ['س', 'ح', 'ن', 'ث', 'ر', 'خ', 'ج'];
const _dayNames = {
  DateTime.monday: 'الاثنين',
  DateTime.tuesday: 'الثلاثاء',
  DateTime.wednesday: 'الأربعاء',
  DateTime.thursday: 'الخميس',
  DateTime.friday: 'الجمعة',
  DateTime.saturday: 'السبت',
  DateTime.sunday: 'الأحد',
};

class WirdPlanScreen extends StatefulWidget {
  const WirdPlanScreen({super.key, required this.planId});
  final String planId;

  @override
  State<WirdPlanScreen> createState() => _WirdPlanScreenState();
}

class _WirdPlanScreenState extends State<WirdPlanScreen> {
  WirdPlan? _plan;
  WirdQuran? _quran;
  bool _gone = false;

  @override
  void initState() {
    super.initState();
    WirdQuran.load().then((q) {
      if (mounted) setState(() => _quran = q);
    }).catchError((_) {});
    WirdStore.changes.addListener(_reload);
    _reload();
  }

  @override
  void dispose() {
    WirdStore.changes.removeListener(_reload);
    super.dispose();
  }

  Future<void> _reload() async {
    final p = await WirdStore.planById(widget.planId);
    if (!mounted) return;
    setState(() {
      _plan = p;
      _gone = p == null;
    });
  }

  void _toast(String t) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(t)));
  }

  Future<void> _resume() async {
    final p = _plan!;
    final q = _quran ?? await WirdQuran.load();
    final last = await LastReadStore.load();
    if (!mounted) return;
    Navigator.pop(context, WirdStore.resumePage(p, q, last));
  }

  Future<void> _edit() async {
    await Navigator.of(context).push<bool>(
      MaterialPageRoute(builder: (_) => WirdPlanEditor(plan: _plan)),
    );
    await _reload();
  }

  Future<void> _delete() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => Directionality(
        textDirection: TextDirection.rtl,
        child: AlertDialog(
          title: const Text('مسح الورد؟'),
          content: const Text('الورد وكل سجله هيتمسحوا من الموبايل.'),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('لأ')),
            TextButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('امسح')),
          ],
        ),
      ),
    );
    if (ok != true) return;
    await WirdStore.deletePlan(widget.planId);
    if (mounted) Navigator.pop(context);
  }

  Future<void> _clearToday() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => Directionality(
        textDirection: TextDirection.rtl,
        child: AlertDialog(
          title: const Text('مسح تسجيل النهارده؟'),
          content: const Text('هيتمسح اللي اتسجل النهارده بس. أيام زمان ما بتتغيرش.'),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('لأ')),
            TextButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('امسح')),
          ],
        ),
      ),
    );
    if (ok != true) return;
    await WirdStore.clearToday(_plan!);
  }

  Future<void> _manual() async {
    final r = await showDialog<List<int>>(
      context: context,
      builder: (_) => const _PagesDialog(),
    );
    if (r == null) return;
    final added = await WirdStore.addPages(_plan!, r[0], r[1]);
    if (mounted) _toast(added == 0 ? 'الصفحات دي متسجلة قبل كده النهارده.' : 'اتسجل $added صفحة.');
  }

  Widget _card(List<Widget> children) => Card(
    margin: const EdgeInsets.fromLTRB(12, 8, 12, 4),
    child: Padding(
      padding: const EdgeInsets.all(16),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: children),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final p = _plan;
    final theme = Theme.of(context);
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        appBar: AppBar(
          title: Text(p?.name ?? 'الورد'),
          centerTitle: true,
          actions: [
            const HelpButton(helpKey: 'wird_plan'),
            if (p != null)
              PopupMenuButton<String>(
                onSelected: (v) {
                  if (v == 'edit') _edit();
                  if (v == 'clear') _clearToday();
                  if (v == 'delete') _delete();
                },
                itemBuilder: (_) => const [
                  PopupMenuItem(value: 'edit', child: Text('تعديل الورد')),
                  PopupMenuItem(value: 'clear', child: Text('مسح تسجيل النهارده')),
                  PopupMenuItem(value: 'delete', child: Text('مسح الورد')),
                ],
              ),
          ],
        ),
        body: _gone
            ? const Center(child: Text('الورد ده اتمسح.'))
            : p == null
                ? const Center(child: CircularProgressIndicator())
                : ListView(
                    padding: const EdgeInsets.only(bottom: 24),
                    children: [
                      _buildSummary(p, theme),
                      if (p.sessions.isNotEmpty) _buildSessions(p, theme),
                      if (p.isKhatma) _buildKhatma(p, theme),
                      _buildWeek(p, theme),
                      _buildLog(p, theme),
                      Padding(
                        padding: const EdgeInsets.all(16),
                        child: Text(
                          'التسجيل بيتم من المصحف: ظلّل آية واضغط "تمت القراءة حتى هنا"، أو اضغط "خلصت الصفحة". فتح الصفحة أو قلبها مش بيتحسب.',
                          style: theme.textTheme.bodySmall,
                        ),
                      ),
                    ],
                  ),
      ),
    );
  }

  Widget _buildSummary(WirdPlan p, ThemeData theme) {
    final done = WirdStore.todayDone(p);
    final total = WirdStore.todayTotal(p);
    final left = WirdStore.todayLeft(p);
    final late = WirdStore.lateOwed(p);
    final lateLeft = WirdStore.lateLeft(p);
    final pct = total == 0 ? 100 : ((done / total) * 100).floor().clamp(0, 100);
    final now = WirdStore.today();
    final head = 'وردي النهارده • ${_dayNames[now.weekday]}';
    return _card([
      Text(head, style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold)),
      Text(p.kind.label, style: theme.textTheme.bodySmall),
      if (late > 0) ...[
        const SizedBox(height: 8),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
          decoration: BoxDecoration(
            color: theme.colorScheme.errorContainer,
            borderRadius: BorderRadius.circular(12),
          ),
          child: Text(
            lateLeft > 0
                ? 'متأخر يوم: ورد امبارح فاضل منه $lateLeft ${p.unitWord}'
                : 'سدّدت ورد امبارح المتأخر',
            style: TextStyle(color: theme.colorScheme.onErrorContainer),
          ),
        ),
      ],
      if (_blockText(p) != null) ...[
        const SizedBox(height: 8),
        Text(_blockText(p)!, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600)),
      ],
      const SizedBox(height: 12),
      Text('$done / $total', style: theme.textTheme.headlineMedium),
      Text(
        late > 0
            ? '${p.unitWord} من أصل $total (ورد امبارح $late + ورد النهارده ${WirdStore.todayTarget(p)})'
            : '${p.unitWord} من أصل $total',
      ),
      const SizedBox(height: 8),
      LinearProgressIndicator(value: total == 0 ? 1 : (done / total).clamp(0.0, 1.0), minHeight: 8),
      const SizedBox(height: 6),
      Text(
        left == 0 ? '$pct% مكتمل. وصلت لوردك النهارده.' : '$pct% مكتمل • متبقي $left ${p.unitWord}',
        style: const TextStyle(fontSize: 15),
      ),
      const SizedBox(height: 4),
      Text('أيام متتالية اكتمل فيها الورد: ${WirdStore.streak(p)}'),
      const SizedBox(height: 10),
      Wrap(
        spacing: 8,
        runSpacing: 4,
        children: [
          FilledButton.icon(
            onPressed: _resume,
            icon: const Icon(Icons.menu_book_outlined),
            label: const Text('الانتقال لصفحة وردي الحالية'),
          ),
          if (!p.isRange)
            OutlinedButton.icon(
              onPressed: _manual,
              icon: const Icon(Icons.edit_note),
              label: const Text('سجّل صفحات يدويًا'),
            ),
        ],
      ),
      if (p.cursor != 0 && _quran != null) ...[
        const SizedBox(height: 8),
        Text('آخر موضع: ${_quran!.labelOf(p.cursor)}', style: theme.textTheme.bodySmall),
      ],
    ]);
  }

  /// "كتلة الورد الحالية" بالصفحات (أو النطاق).
  String? _blockText(WirdPlan p) {
    if (p.isRange) {
      final q = _quran;
      if (q == null) return null;
      return 'ورد النهارده: من ${q.labelOf(p.rangeStart)} إلى ${q.labelOf(p.rangeEnd)}';
    }
    final block = WirdStore.currentBlock(p);
    if (block.isEmpty) return 'خلصت الورد كله (604 صفحة).';
    final pending = WirdStore.pendingPages(p);
    final a = block.first;
    final b = block.last;
    final range = a == b ? 'صفحة $a' : (a < b ? 'من صفحة $a إلى صفحة $b' : 'من صفحة $a إلى $b (وبعدها من أول المصحف)');
    return 'كتلة وردك: $range • فاضل ${pending.length} صفحة';
  }

  Widget _buildSessions(WirdPlan p, ThemeData theme) {
    final rows = WirdStore.sessionProgress(p);
    return _card([
      Text('مواعيد اليوم', style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold)),
      const SizedBox(height: 6),
      for (final (s, done, got) in rows)
        ListTile(
          dense: true,
          contentPadding: EdgeInsets.zero,
          leading: Icon(done ? Icons.check_circle : Icons.radio_button_unchecked,
              color: done ? theme.colorScheme.primary : null),
          title: Text(s.label),
          trailing: Text('$got / ${s.amount} ${p.unitWord}'),
        ),
      Text(
        'التقسيم اختياري: بتقرا في أي وقت والتطبيق يوزّع اللي سجلته على المواعيد بالترتيب.',
        style: theme.textTheme.bodySmall,
      ),
    ]);
  }

  Widget _buildKhatma(WirdPlan p, ThemeData theme) {
    final read = p.khatmaRead.length;
    final remaining = wirdTotalPages - read;
    final days = p.khatmaDays ?? 30;
    final start = p.khatmaStart == null ? WirdStore.today() : WirdStore.parseDay(p.khatmaStart!);
    final passed = WirdStore.today().difference(start).inDays;
    final daysLeft = (days - passed).clamp(1, 365);
    final needed = (remaining / daysLeft).ceil();
    return _card([
      Text('الختمة', style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold)),
      const SizedBox(height: 8),
      LinearProgressIndicator(value: read / wirdTotalPages, minHeight: 8),
      const SizedBox(height: 6),
      Text(remaining == 0 ? 'خلصت الختمة: سجلت كل الـ604 صفحة.' : 'سجلت $read من 604 صفحة، والباقي $remaining.'),
      if (remaining > 0)
        Text(
          passed >= days
              ? 'المدة اللي حددتها ($days يوم) خلصت.'
              : 'اليوم ${passed + 1} من $days. عشان تخلص في الميعاد محتاج حوالي $needed صفحة يوميًا.',
          style: theme.textTheme.bodySmall,
        ),
    ]);
  }

  Color _statusColor(WirdDayStatus s, ThemeData theme) {
    switch (s) {
      case WirdDayStatus.complete:
        return theme.colorScheme.primary;
      case WirdDayStatus.partial:
        return theme.colorScheme.tertiary;
      case WirdDayStatus.none:
        return theme.colorScheme.error.withValues(alpha: 0.35);
      case WirdDayStatus.notStarted:
      case WirdDayStatus.future:
        return theme.colorScheme.outlineVariant;
    }
  }

  Widget _buildWeek(WirdPlan p, ThemeData theme) {
    final days = WirdStore.weekDays();
    var complete = 0;
    for (final d in days) {
      if (WirdStore.status(p, d) == WirdDayStatus.complete) complete++;
    }
    final todayKey = WirdStore.todayKey();
    return _card([
      Text('إنجاز الأسبوع', style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold)),
      const SizedBox(height: 4),
      Text('$complete / 7 أيام حققت فيها هدفك'),
      const SizedBox(height: 10),
      Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          for (var i = 0; i < 7; i++)
            Column(
              children: [
                CircleAvatar(
                  radius: 16,
                  backgroundColor: _statusColor(WirdStore.status(p, days[i]), theme),
                  child: WirdStore.status(p, days[i]) == WirdDayStatus.complete
                      ? Icon(Icons.check, size: 18, color: theme.colorScheme.onPrimary)
                      : null,
                ),
                const SizedBox(height: 4),
                Text(
                  _weekLetters[i],
                  style: TextStyle(
                    fontWeight: days[i] == todayKey ? FontWeight.bold : FontWeight.normal,
                  ),
                ),
              ],
            ),
        ],
      ),
    ]);
  }

  Widget _buildLog(WirdPlan p, ThemeData theme) {
    final rows = <Widget>[];
    for (var i = 0; i < 7; i++) {
      final key = WirdStore.dayOffsetKey(i);
      final st = WirdStore.status(p, key);
      if (st == WirdDayStatus.notStarted) continue;
      final date = WirdStore.parseDay(key);
      final done = WirdStore.doneOn(p, key);
      final target = i == 0 ? WirdStore.todayTotal(p) : p.targetFor(key);
      final String text;
      switch (st) {
        case WirdDayStatus.complete:
          text = 'مكتمل ($done)';
        case WirdDayStatus.partial:
          text = 'مكتمل جزئيًا ($done من $target)';
        default:
          text = 'ما اتسجلش حاجة';
      }
      rows.add(
        ListTile(
          dense: true,
          contentPadding: EdgeInsets.zero,
          leading: CircleAvatar(radius: 8, backgroundColor: _statusColor(st, theme)),
          title: Text(i == 0 ? 'النهارده' : (_dayNames[date.weekday] ?? '')),
          trailing: Text(text),
        ),
      );
    }
    return _card([
      Text('سجل الأيام (آخر 7 أيام)', style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold)),
      const SizedBox(height: 4),
      ...rows,
      Text('السجل حقيقي: اليوم اللي ما اكتملش يفضل كده في السجل حتى لو سدّدته بعدين.', style: theme.textTheme.bodySmall),
    ]);
  }
}

class _PagesDialog extends StatefulWidget {
  const _PagesDialog();

  @override
  State<_PagesDialog> createState() => _PagesDialogState();
}

class _PagesDialogState extends State<_PagesDialog> {
  final _from = TextEditingController();
  final _to = TextEditingController();

  @override
  void dispose() {
    _from.dispose();
    _to.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    InputDecoration dec(String l) => InputDecoration(labelText: l, border: const OutlineInputBorder());
    return Directionality(
      textDirection: TextDirection.rtl,
      child: AlertDialog(
        title: const Text('سجّل صفحات'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: _from,
              keyboardType: TextInputType.number,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              decoration: dec('من صفحة'),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _to,
              keyboardType: TextInputType.number,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              decoration: dec('إلى صفحة (اتركها فاضية لصفحة واحدة)'),
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('إلغاء')),
          TextButton(
            onPressed: () {
              final a = int.tryParse(_from.text.trim());
              final b = _to.text.trim().isEmpty ? a : int.tryParse(_to.text.trim());
              if (a == null || b == null) return;
              if (a < 1 || a > 604 || b < 1 || b > 604) return;
              Navigator.pop(context, [a, b]);
            },
            child: const Text('سجّل'),
          ),
        ],
      ),
    );
  }
}

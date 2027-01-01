// ورقة الختمات: بتفتح من أيقونة الورد في الشريط السفلي للمصحف.
// كل ختمة كارت لوحده، وتتنقل بينهم بالسحب يمين وشمال، وزر + بيفتح شاشة الإنشاء.

import 'package:flutter/material.dart';
import 'package:rafiq/features/downloads/presentation/download_progress.dart';
import 'package:rafiq/features/wird/data/wird_quran.dart';
import 'package:rafiq/features/wird/data/wird_store.dart';
import 'package:rafiq/features/wird/presentation/khatma_create_sheet.dart';

/// ألوان العلامات المرجعية المرتبطة بالختمة (نفس ترتيب الصورة المرجعية).
const List<Color> khatmaMarkColors = <Color>[
  Color(0xFF2E6FA7), // أزرق
  Color(0xFFC98A2B), // برتقالي
  Color(0xFF6B6B6B), // رمادي
  Color(0xFFB04A4A), // أحمر
  Color(0xFF1F6F5C), // أخضر رفيق
];

const List<String> _months = <String>[
  'يناير',
  'فبراير',
  'مارس',
  'أبريل',
  'مايو',
  'يونيو',
  'يوليو',
  'أغسطس',
  'سبتمبر',
  'أكتوبر',
  'نوفمبر',
  'ديسمبر',
];

/// «27 ديسمبر» — التاريخ الميلادي اللي بدأت فيه الختمة.
String khatmaDateLabel(String? day) {
  if (day == null || day.isEmpty) return '';
  final d = DateTime.tryParse(day);
  if (d == null) return '';
  return '${d.day} ${_months[d.month - 1]}';
}

/// «يوم» / «يومين» / «٣ أيام».
String khatmaDaysWord(int n) {
  if (n == 1) return 'يوم';
  if (n == 2) return 'يومين';
  if (n <= 10) return '$n أيام';
  return '$n يوم';
}

/// «سبق بيوم» / «سبق بيومين» / «سبق ٣ أيام».
String khatmaAheadLabel(int n) =>
    n == 1 ? 'سبق بيوم' : n == 2 ? 'سبق بيومين' : 'سبق ${khatmaDaysWord(n)}';

/// «متأخر يوم» / «متأخر يومين» / «متأخر ٣ أيام».
String khatmaLateLabel(int n) =>
    n == 1 ? 'متأخر يوم' : n == 2 ? 'متأخر يومين' : 'متأخر ${khatmaDaysWord(n)}';

/// بيفتح ورقة الختمات فوق المصحف. بترجع رقم الصفحة لو المستخدم طلب يفتح موضعه.
Future<int?> showKhatmaSheet(BuildContext context) {
  return showModalBottomSheet<int>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Colors.transparent,
    builder: (_) => const KhatmaSheet(),
  );
}

class KhatmaSheet extends StatefulWidget {
  const KhatmaSheet({super.key, this.initialPlanId, this.quran});

  /// لو جاي من مكان محدد، نفتح على الختمة دي.
  final String? initialPlanId;

  /// خريطة المصحف جاهزة (بنستخدمها في الاختبارات بدل تحميل الملفات).
  final WirdQuran? quran;

  @override
  State<KhatmaSheet> createState() => _KhatmaSheetState();
}

class _KhatmaSheetState extends State<KhatmaSheet> {
  final PageController _pages = PageController();
  WirdQuran? _quran;
  String? _error;
  List<WirdPlan> _khatmas = const <WirdPlan>[];
  int _index = 0;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    WirdStore.changes.addListener(_reload);
    _init();
  }

  @override
  void dispose() {
    WirdStore.changes.removeListener(_reload);
    _pages.dispose();
    super.dispose();
  }

  Future<void> _init() async {
    try {
      final q = widget.quran ?? await WirdQuran.load();
      if (!mounted) return;
      setState(() => _quran = q);
      await _reload();
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = 'تعذر تحميل بيانات المصحف: $e';
        _loading = false;
      });
    }
  }

  Future<void> _reload() async {
    try {
      final data = await WirdStore.load();
      if (!mounted) return;
      final list = data.plans.where((p) => p.hasScope).toList()
        ..sort((a, b) => a.createdOn.compareTo(b.createdOn));
      var index = _index;
      final wanted = widget.initialPlanId;
      if (wanted != null) {
        final i = list.indexWhere((p) => p.id == wanted);
        if (i >= 0) index = i;
      }
      setState(() {
        _khatmas = list;
        _index = list.isEmpty ? 0 : index.clamp(0, list.length - 1);
        _loading = false;
        _error = null;
      });
      if (_pages.hasClients && _pages.page?.round() != _index) {
        _pages.jumpToPage(_index);
      }
    } on WirdLoadException catch (e) {
      if (!mounted) return;
      setState(() {
        _error = '${e.message}\n\nمش هنكتب فوق الملف لحد ما المشكلة تتحل، '
            'وردك مش هيضيع. جرّب تفتح الصفحة تاني.';
        _loading = false;
      });
    }
  }

  Future<void> _create() async {
    final plan = await showKhatmaCreateSheet(context);
    if (plan == null || !mounted) return;
    await _reload();
    if (!mounted) return;
    final i = _khatmas.indexWhere((p) => p.id == plan.id);
    if (i >= 0) {
      setState(() => _index = i);
      if (_pages.hasClients) _pages.jumpToPage(i);
    }
  }

  Future<void> _finish(WirdPlan p) async {
    final added = await WirdStore.completeCurrentPortion(p);
    if (!mounted) return;
    final finished = p.isFinished;
    final ahead = WirdStore.aheadDays(p);
    final dueDone = WirdStore.duePortionDone(p);
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          duration: const Duration(seconds: 3),
          content: Text(
            finished
                ? 'تمت الختمة. تقبل الله.'
                : added == 0
                ? 'النصيب ده متسجل خلاص.'
                : ahead > 0
                ? 'خلصت ورد النهارده ✓ — ${khatmaAheadLabel(ahead)}'
                : dueDone
                ? 'خلصت ورد النهارده ✓'
                : 'خلصت نصيب من اللي فاتك.',
          ),
        ),
      );
  }

  Future<void> _undo(WirdPlan p) async {
    final removed = await WirdStore.undoLastPortion(p);
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          duration: const Duration(seconds: 3),
          content: Text(
            removed == 0
                ? 'مفيش حاجة اتسجلت النهارده تتراجع.'
                : 'اتشال آخر نصيب سجلته النهارده.',
          ),
        ),
      );
  }

  Future<void> _rename(WirdPlan p) async {
    final controller = TextEditingController(text: p.name);
    final name = await showDialog<String>(
      context: context,
      builder: (ctx) => Directionality(
        textDirection: TextDirection.rtl,
        child: AlertDialog(
          title: const Text('اسم الختمة'),
          content: TextField(
            controller: controller,
            autofocus: true,
            decoration: const InputDecoration(hintText: 'اسم الختمة أو عنوانها'),
            onSubmitted: (v) => Navigator.pop(ctx, v),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('إلغاء'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, controller.text),
              child: const Text('حفظ'),
            ),
          ],
        ),
      ),
    );
    controller.dispose();
    final clean = name?.trim();
    if (clean == null || clean.isEmpty || !mounted) return;
    p.name = clean;
    await WirdStore.savePlan(p);
  }

  Future<void> _delete(WirdPlan p) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => Directionality(
        textDirection: TextDirection.rtl,
        child: AlertDialog(
          title: const Text('حذف الختمة'),
          content: Text('هتتشال "${p.name}" وسجلها كله. مش هينفع ترجعها.'),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('إلغاء'),
            ),
            FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: Theme.of(ctx).colorScheme.error,
              ),
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('احذف'),
            ),
          ],
        ),
      ),
    );
    if (ok != true) return;
    await WirdStore.deleteKhatma(p.id);
    if (!mounted) return;
    setState(() => _index = 0);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final height = MediaQuery.of(context).size.height;
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Container(
        height: height * 0.74,
        decoration: BoxDecoration(
          color: theme.colorScheme.surface,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
        ),
        child: Column(
          children: [
            _header(theme),
            Expanded(child: _body(theme)),
            if (_khatmas.length > 1) _dots(theme),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
  }

  Widget _header(ThemeData theme) => Padding(
    padding: const EdgeInsets.fromLTRB(12, 12, 12, 6),
    child: Container(
      height: 52,
      decoration: BoxDecoration(
        color: khatmaMarkColors.last,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        children: [
          const SizedBox(width: 14),
          const Expanded(
            child: Text(
              'الختمات',
              style: TextStyle(
                color: Colors.white,
                fontSize: 18,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
          IconButton(
            tooltip: 'إنشاء ختمة',
            onPressed: _create,
            icon: const Icon(Icons.add),
            style: IconButton.styleFrom(
              backgroundColor: Colors.white.withValues(alpha: 0.18),
              foregroundColor: Colors.white,
            ),
          ),
          const SizedBox(width: 8),
        ],
      ),
    ),
  );

  Widget _body(ThemeData theme) {
    if (_loading) return const Center(child: CircularProgressIndicator());
    if (_error != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.error_outline, size: 44, color: theme.colorScheme.error),
              const SizedBox(height: 12),
              Text(_error!, textAlign: TextAlign.center),
              const SizedBox(height: 16),
              FilledButton.icon(
                onPressed: () {
                  setState(() {
                    _loading = true;
                    _error = null;
                  });
                  _init();
                },
                icon: const Icon(Icons.refresh),
                label: const Text('حاول تاني'),
              ),
            ],
          ),
        ),
      );
    }
    final q = _quran;
    if (q == null) return const Center(child: CircularProgressIndicator());
    if (_khatmas.isEmpty) return _empty(theme);
    return PageView.builder(
      controller: _pages,
      itemCount: _khatmas.length,
      onPageChanged: (i) => setState(() => _index = i),
      itemBuilder: (_, i) => Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(12, 4, 12, 12),
          child: _KhatmaCard(
          plan: _khatmas[i],
          quran: q,
          onFinish: () => _finish(_khatmas[i]),
          onUndo: () => _undo(_khatmas[i]),
          onRename: () => _rename(_khatmas[i]),
          onDelete: () => _delete(_khatmas[i]),
          onOpenPosition: (page) => Navigator.pop(context, page),
          ),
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
          const Icon(Icons.bookmark_added_outlined, size: 56),
          const SizedBox(height: 12),
          Text('لسه مفيش ختمة', style: theme.textTheme.titleLarge),
          const SizedBox(height: 8),
          const Text(
            'اختار النطاق (أجزاء أو صفحات أو سور) والمدة، ورفيق هيقسملك ورد كل يوم.',
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 16),
          FilledButton.icon(
            onPressed: _create,
            icon: const Icon(Icons.add),
            label: const Text('إنشاء ختمة'),
          ),
        ],
      ),
    ),
  );

  Widget _dots(ThemeData theme) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 6),
    child: Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        for (var i = 0; i < _khatmas.length; i++)
          Container(
            width: i == _index ? 18 : 7,
            height: 7,
            margin: const EdgeInsets.symmetric(horizontal: 3),
            decoration: BoxDecoration(
              color: i == _index
                  ? theme.colorScheme.primary
                  : theme.colorScheme.primary.withValues(alpha: 0.25),
              borderRadius: BorderRadius.circular(4),
            ),
          ),
      ],
    ),
  );
}

class _KhatmaCard extends StatelessWidget {
  const _KhatmaCard({
    required this.plan,
    required this.quran,
    required this.onFinish,
    required this.onUndo,
    required this.onRename,
    required this.onDelete,
    required this.onOpenPosition,
  });

  final WirdPlan plan;
  final WirdQuran quran;
  final VoidCallback onFinish;
  final VoidCallback onUndo;
  final VoidCallback onRename;
  final VoidCallback onDelete;
  final ValueChanged<int> onOpenPosition;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final color = khatmaMarkColors[plan.colorIndex.clamp(0, khatmaMarkColors.length - 1)];
    final portion = WirdStore.currentPortion(plan);
    final progress = WirdStore.progressOf(plan);
    // الصفحة اللي «افتح» بيوصلها: صفحة الآية اللي في «واقف عند»، مش أول
    // صفحة لسه ما اتسجلتش (لو الصفحة متسجلة والوقوف في نصها الاتنين
    // بيختلفوا، والزرار كان بيفتح الصفحة اللي بعدها).
    final positionPage = WirdStore.positionAyahPage(plan, quran);
    final doneToday = WirdStore.todayDone(plan) > 0;
    final behind = WirdStore.behindDays(plan);
    final ahead = WirdStore.aheadDays(plan);
    final dueDone = WirdStore.duePortionDone(plan);
    final dayNumber = WirdStore.currentDayNumber(plan);
    final daysTotal = WirdStore.daysTotalOf(plan);

    final scopeFrom = quran.shortLabel(quran.firstAyahOfPage(plan.scopeStartPage));
    final scopeTo = quran.shortLabel(quran.lastAyahOfPage(plan.scopeEndPage));

    // «واقف عند» بالآية مش بأول آية في الصفحة اللي بعدها: لو وقف في نص
    // صفحة، الموضع يبقى اللي بعد الآية اللي وقف عندها.
    final positionAyah = WirdStore.firstUnreadAyah(plan, quran);
    final positionLabel = positionAyah != 0
        ? quran.shortLabel(positionAyah)
        : (positionPage == 0
              ? 'خلصت النطاق كله'
              : quran.shortLabel(quran.firstAyahOfPage(positionPage)));

    // «من» هي نفس أول آية في التظليل الأخضر: أول آية لسه ما اتقريتش في النصيب.
    final portionStartAyah = positionAyah != 0
        ? positionAyah
        : quran.firstAyahOfPage(portion.startPage);

    var readInPortion = 0;
    if (!portion.isEmpty) {
      for (var pg = portion.startPage; pg <= portion.endPage; pg++) {
        if (plan.khatmaRead.contains(pg)) readInPortion++;
      }
    }
    final portionProgress = portion.isEmpty || portion.pages == 0
        ? 0.0
        : (readInPortion / portion.pages).clamp(0.0, 1.0);

    return Card(
      margin: EdgeInsets.zero,
      elevation: 0,
      color: theme.colorScheme.surfaceContainerHighest.withValues(alpha: 0.45),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 14, 14, 14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  width: 38,
                  height: 38,
                  decoration: BoxDecoration(
                    color: color.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Icon(Icons.bookmark, color: color, size: 22),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        plan.name,
                        style: const TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      if ((plan.startedOn ?? plan.createdOn).isNotEmpty)
                        Text(
                          'بدأت ${khatmaDateLabel(plan.startedOn ?? plan.createdOn)}',
                          style: theme.textTheme.bodySmall,
                        ),
                      if (plan.portionUnit != null)
                        Text(
                          '${plan.portionName} في اليوم',
                          style: theme.textTheme.bodySmall,
                        ),
                    ],
                  ),
                ),
                PopupMenuButton<String>(
                  tooltip: 'خيارات الختمة',
                  onSelected: (v) {
                    if (v == 'rename') onRename();
                    if (v == 'delete') onDelete();
                  },
                  itemBuilder: (_) => const [
                    PopupMenuItem(value: 'rename', child: Text('تعديل الاسم')),
                    PopupMenuItem(value: 'delete', child: Text('حذف الختمة')),
                  ],
                ),
              ],
            ),
            const SizedBox(height: 12),
            _row(
              theme,
              'نطاق الختمة',
              Text('($scopeFrom) إلى ($scopeTo)'),
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                ProgressRing(value: progress, size: 46, strokeWidth: 4),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '${WirdStore.readPagesOf(plan)} من ${WirdStore.totalPagesOf(plan)} صفحة',
                        style: const TextStyle(fontWeight: FontWeight.bold),
                      ),
                      Text(
                        plan.isFinished
                            ? 'الختمة كاملة'
                            : '${WirdStore.completedPortionsOf(plan)} يوم من $daysTotal',
                        style: theme.textTheme.bodySmall,
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const Divider(height: 22),
            if (plan.isFinished)
              _finishedBanner(theme)
            else ...[
              Text(
                'الورد الحالي (اليوم $dayNumber):',
                style: const TextStyle(fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Icon(Icons.bookmark, color: color, size: 20),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      'واقف عند: $positionLabel',
                      style: const TextStyle(fontSize: 15),
                    ),
                  ),
                  if (positionPage != 0)
                    TextButton.icon(
                      onPressed: () => onOpenPosition(positionPage),
                      icon: const Icon(Icons.menu_book, size: 18),
                      label: const Text('افتح'),
                    ),
                ],
              ),
              const SizedBox(height: 10),
              ClipRRect(
                borderRadius: BorderRadius.circular(6),
                child: LinearProgressIndicator(
                  value: portionProgress,
                  minHeight: 8,
                  backgroundColor: theme.colorScheme.primary.withValues(alpha: 0.15),
                ),
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  _chip(
                    theme,
                    'من: ${quran.shortLabel(portionStartAyah)}',
                    onTap: portion.isEmpty
                        ? null
                        : () => onOpenPosition(
                            quran.pageOfAyah(portionStartAyah),
                          ),
                  ),
                  const Padding(
                    padding: EdgeInsets.symmetric(horizontal: 8),
                    child: Icon(Icons.arrow_back, size: 16),
                  ),
                  _chip(
                    theme,
                    'لحد: ${quran.shortLabel(quran.lastAyahOfPage(portion.endPage))}',
                    onTap: portion.isEmpty
                        ? null
                        : () => onOpenPosition(
                            quran.pageOfAyah(
                              quran.lastAyahOfPage(portion.endPage),
                            ),
                          ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              if (doneToday || behind > 0 || ahead > 0) ...[
                _dayBanner(
                  theme,
                  doneToday: doneToday,
                  dueDone: dueDone,
                  ahead: ahead,
                  behind: behind,
                ),
                const SizedBox(height: 10),
              ],
              Row(
                children: [
                  Expanded(
                    child: FilledButton.icon(
                      onPressed: onFinish,
                      icon: const Icon(Icons.check_circle_outline),
                      label: const Text('تم الانتهاء'),
                    ),
                  ),
                  if (doneToday)
                    TextButton(
                      onPressed: onUndo,
                      child: const Text('تراجع'),
                    ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }

  /// سطر فوق زر «تم الانتهاء»: يقول له إنه خلّص ورد النهارده، وقد إيه سابق،
  /// أو لو فاته يوم يقول «متأخر يوم».
  Widget _dayBanner(
    ThemeData theme, {
    required bool doneToday,
    required bool dueDone,
    required int ahead,
    required int behind,
  }) {
    final isLate = behind > 0;
    final color = isLate ? theme.colorScheme.error : theme.colorScheme.primary;
    final lines = <String>[];
    if (isLate) {
      lines.add(khatmaLateLabel(behind));
      if (doneToday) lines.add('خلصت نصيب من اللي فاتك');
    } else if (dueDone) {
      lines.add('خلصت ورد النهارده ✓');
      if (ahead > 0) lines.add(khatmaAheadLabel(ahead));
    } else {
      lines.add('خلصت نصيب من اللي فاتك');
      lines.add('وفاضل ورد النهارده');
    }
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: color.withValues(alpha: 0.35)),
      ),
      child: Row(
        children: [
          Icon(
            isLate ? Icons.schedule : Icons.check_circle,
            color: color,
            size: 20,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (final line in lines)
                  Text(
                    line,
                    style: TextStyle(
                      color: color,
                      fontSize: lines.length > 1 && line != lines.first ? 13 : 14,
                      fontWeight:
                          line == lines.first ? FontWeight.bold : FontWeight.normal,
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _finishedBanner(ThemeData theme) => Container(
    width: double.infinity,
    padding: const EdgeInsets.all(14),
    decoration: BoxDecoration(
      color: theme.colorScheme.primary.withValues(alpha: 0.12),
      borderRadius: BorderRadius.circular(12),
    ),
    child: Column(
      children: [
        Icon(Icons.verified, color: theme.colorScheme.primary, size: 32),
        const SizedBox(height: 6),
        const Text(
          'تمت الختمة',
          style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
        ),
        if (plan.finishedOn != null)
          Text(
            'خلصتها ${khatmaDateLabel(plan.finishedOn)}',
            style: theme.textTheme.bodySmall,
          ),
      ],
    ),
  );

  Widget _row(ThemeData theme, String label, Widget value) => Row(
    children: [
      SizedBox(
        width: 96,
        child: Text(label, style: theme.textTheme.bodyMedium),
      ),
      Expanded(child: value),
    ],
  );

  /// شيب نصي. لو [onTap] موجود بيبقى زرار بيفتح صفحة الآية اللي جواه.
  Widget _chip(ThemeData theme, String text, {VoidCallback? onTap}) {
    final content = Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: theme.colorScheme.outlineVariant),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (onTap != null) ...[
            Icon(Icons.menu_book, size: 14, color: theme.colorScheme.primary),
            const SizedBox(width: 5),
          ],
          Text(text, style: const TextStyle(fontSize: 13)),
        ],
      ),
    );
    if (onTap == null) return content;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(8),
      child: content,
    );
  }
}

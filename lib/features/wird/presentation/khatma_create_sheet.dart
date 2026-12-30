// شاشة إنشاء ختمة: بتفتح من زر + في ورقة الختمات وبس.
// المستخدم يحدد النطاق (أجزاء / صفحات / سور)، وبعدين يحدد المدة بالأيام
// أو الورد اليومي بالصفحات — والاتنين مربوطين ببعض. أقل ورد يومي صفحة واحدة.

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:rafiq/features/wird/data/khatma_math.dart';
import 'package:rafiq/features/wird/data/wird_portions.dart';
import 'package:rafiq/features/wird/data/wird_quran.dart';
import 'package:rafiq/features/wird/data/wird_store.dart';
import 'package:rafiq/features/wird/presentation/khatma_sheet.dart';

Future<WirdPlan?> showKhatmaCreateSheet(BuildContext context) {
  return showModalBottomSheet<WirdPlan>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Colors.transparent,
    builder: (_) => const KhatmaCreateSheet(),
  );
}

enum _ScopeUnit { juz, pages, surah }

/// مقدار الورد اليومي: صفحات، أو ربع/حزب/جزء من حدود المصحف.
enum _DailyUnit { pages, rub, hizb, juz }

extension on _DailyUnit {
  String get label => switch (this) {
    _DailyUnit.pages => 'صفحات',
    _DailyUnit.rub => 'ربع',
    _DailyUnit.hizb => 'حزب',
    _DailyUnit.juz => 'جزء',
  };

  WirdPortionUnit? get portion => switch (this) {
    _DailyUnit.pages => null,
    _DailyUnit.rub => WirdPortionUnit.rub,
    _DailyUnit.hizb => WirdPortionUnit.hizb,
    _DailyUnit.juz => WirdPortionUnit.juz,
  };
}

extension on _ScopeUnit {
  String get key => switch (this) {
    _ScopeUnit.juz => 'juz',
    _ScopeUnit.pages => 'pages',
    _ScopeUnit.surah => 'surah',
  };

  String get label => switch (this) {
    _ScopeUnit.juz => 'بالأجزاء',
    _ScopeUnit.pages => 'بالصفحات',
    _ScopeUnit.surah => 'بالسور',
  };

  int get max => switch (this) {
    _ScopeUnit.juz => 30,
    _ScopeUnit.pages => wirdTotalPages,
    _ScopeUnit.surah => 114,
  };

  String unitWord(int n) => switch (this) {
    _ScopeUnit.juz => 'الجزء $n',
    _ScopeUnit.pages => 'صفحة $n',
    _ScopeUnit.surah => 'سورة $n',
  };
}

class KhatmaCreateSheet extends StatefulWidget {
  const KhatmaCreateSheet({super.key, this.quran});

  /// خريطة المصحف جاهزة (بنستخدمها في الاختبارات بدل تحميل الملفات).
  final WirdQuran? quran;

  @override
  State<KhatmaCreateSheet> createState() => _KhatmaCreateSheetState();
}

class _KhatmaCreateSheetState extends State<KhatmaCreateSheet> {
  final TextEditingController _name = TextEditingController(text: 'ختمتي');
  final TextEditingController _daysField = TextEditingController();
  final TextEditingController _dailyField = TextEditingController();
  final TextEditingController _countField = TextEditingController(text: '1');

  WirdQuran? _quran;
  String? _loadError;
  bool _saving = false;

  _ScopeUnit _unit = _ScopeUnit.juz;
  int _from = 1;
  int _to = 30;
  int _days = 30;
  int _daily = 1;
  _DailyUnit _dailyUnit = _DailyUnit.pages;
  int _portionCount = 1;
  int _color = khatmaMarkColors.length - 1;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _name.dispose();
    _daysField.dispose();
    _dailyField.dispose();
    _countField.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final q = widget.quran ?? await WirdQuran.load();
      if (!mounted) return;
      setState(() {
        _quran = q;
        _syncAmount();
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _loadError = 'تعذر تحميل بيانات المصحف: $e');
    }
  }

  // ---------- النطاق ----------
  (int, int) _pagesOfRange(WirdQuran q) {
    final from = _from < _to ? _from : _to;
    final to = _from < _to ? _to : _from;
    switch (_unit) {
      case _ScopeUnit.juz:
        return (q.firstPageOfJuz(from), q.lastPageOfJuz(to));
      case _ScopeUnit.surah:
        return (q.firstPageOfSurah(from), q.lastPageOfSurah(to));
      case _ScopeUnit.pages:
        return (from, to);
    }
  }

  int get _totalPages {
    final q = _quran;
    if (q == null) return 0;
    final (a, b) = _pagesOfRange(q);
    return KhatmaMath.totalPages(a, b);
  }

  /// أنصبة الورد اليومي بالربع/الحزب/الجزء جوّه النطاق الحالي (فاضية للصفحات).
  List<WirdPortion> _unitPortions() {
    final q = _quran;
    final unit = _dailyUnit.portion;
    if (q == null || unit == null) return const <WirdPortion>[];
    final (start, end) = _pagesOfRange(q);
    if (end < start) return const <WirdPortion>[];
    final out = <WirdPortion>[];
    for (final portion in WirdPortions.sequence(
      startPage: start,
      unit: unit,
      count: _portionCount,
    )) {
      if (portion.startPage > end) break;
      out.add(
        WirdPortion(
          startPage: portion.startPage,
          endPage: portion.endPage > end ? end : portion.endPage,
        ),
      );
    }
    return out;
  }

  /// الورد اليومي بالربع/الحزب/الجزء: المدة والصفحات بيتحسبوا من الأنصبة.
  void _syncFromUnit() {
    final portions = _unitPortions();
    if (portions.isEmpty) return;
    _days = portions.length;
    _daily = portions.first.pages;
    _write(_daysField, '$_days');
    _write(_dailyField, '$_daily');
  }

  void _syncAmount() {
    if (_dailyUnit == _DailyUnit.pages) {
      _syncFromDays();
    } else {
      _syncFromUnit();
    }
  }

  void _setDailyUnit(_DailyUnit unit) {
    setState(() {
      _dailyUnit = unit;
      _syncAmount();
    });
  }

  /// المدة هي الأصل: نحسب منها الورد اليومي.
  void _syncFromDays() {
    final total = _totalPages;
    if (total <= 0) return;
    _days = _days.clamp(1, khatmaMaxDays);
    _daily = KhatmaMath.dailyPagesForDays(total, _days);
    _write(_daysField, '$_days');
    _write(_dailyField, '$_daily');
  }

  /// الورد اليومي هو الأصل: نحسب منه المدة.
  void _syncFromDaily() {
    final total = _totalPages;
    if (total <= 0) return;
    _daily = _daily.clamp(khatmaMinDailyPages, total);
    _days = KhatmaMath.daysForDailyPages(total, _daily);
    _write(_dailyField, '$_daily');
    _write(_daysField, '$_days');
  }

  /// مش بنعيد كتابة الحقل لو نفس القيمة، عشان المؤشر ميطنّش وأول ما يكتب.
  void _write(TextEditingController c, String value) {
    if (c.text == value) return;
    c.value = TextEditingValue(
      text: value,
      selection: TextSelection.collapsed(offset: value.length),
    );
  }

  void _setUnit(_ScopeUnit unit) {
    setState(() {
      _unit = unit;
      _from = 1;
      _to = unit.max;
      _syncAmount();
    });
  }

  Future<void> _create() async {
    final q = _quran;
    if (q == null || _saving) return;
    final (startPage, endPage) = _pagesOfRange(q);
    if (KhatmaMath.totalPages(startPage, endPage) <= 0) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(const SnackBar(content: Text('النطاق مش صالح.')));
      return;
    }
    setState(() => _saving = true);
    final from = _from < _to ? _from : _to;
    final to = _from < _to ? _to : _from;
    final name = _name.text.trim().isEmpty ? 'ختمتي' : _name.text.trim();
    final unit = _dailyUnit.portion;
    final portions = unit == null ? const <WirdPortion>[] : _unitPortions();
    if (unit != null && portions.isEmpty) {
      setState(() => _saving = false);
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(const SnackBar(content: Text('النطاق مش صالح.')));
      return;
    }
    final plan = await WirdStore.createKhatma(
      name: name,
      colorIndex: _color,
      scopeUnit: _unit.key,
      scopeFrom: from,
      scopeTo: to,
      scopeStartPage: startPage,
      scopeEndPage: endPage,
      dailyPages: unit == null ? _daily : portions.first.pages,
      days: unit == null ? _days : portions.length,
      portionUnit: unit,
      portionCount: unit == null ? 0 : _portionCount,
    );
    if (mounted) Navigator.pop(context, plan);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final height = MediaQuery.of(context).size.height;
    final q = _quran;
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Container(
        height: height * 0.9,
        decoration: BoxDecoration(
          color: theme.colorScheme.surface,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
        ),
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 12, 12, 6),
              child: Container(
                height: 52,
                decoration: BoxDecoration(
                  color: khatmaMarkColors.last,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Row(
                  children: [
                    IconButton(
                      tooltip: 'قفل',
                      onPressed: () => Navigator.pop(context),
                      icon: const Icon(Icons.close),
                      color: Colors.white,
                    ),
                    const Expanded(
                      child: Center(
                        child: Text(
                          'إنشاء ختمة',
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 18,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 48),
                  ],
                ),
              ),
            ),
            Expanded(
              child: _loadError != null
                  ? Center(
                      child: Padding(
                        padding: const EdgeInsets.all(24),
                        child: Text(_loadError!, textAlign: TextAlign.center),
                      ),
                    )
                  : q == null
                  ? const Center(child: CircularProgressIndicator())
                  : ListView(
                      padding: const EdgeInsets.fromLTRB(14, 4, 14, 24),
                      children: [
                        _colorsBlock(theme),
                        const SizedBox(height: 14),
                        TextField(
                          controller: _name,
                          textAlign: TextAlign.right,
                          decoration: const InputDecoration(
                            hintText: 'اسم الختمة أو عنوانها',
                            border: OutlineInputBorder(),
                          ),
                        ),
                        const SizedBox(height: 18),
                        Text(
                          'نطاق الختمة',
                          style: theme.textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        const SizedBox(height: 8),
                        _segmented(theme),
                        const SizedBox(height: 12),
                        _rangeSlider(theme),
                        const SizedBox(height: 6),
                        Row(
                          children: [
                            _rangeChip(theme, 'من: ${_unit.unitWord(_from < _to ? _from : _to)}'),
                            const Spacer(),
                            _rangeChip(theme, 'إلى: ${_unit.unitWord(_from < _to ? _to : _from)}'),
                          ],
                        ),
                        const SizedBox(height: 18),
                        Text(
                          'مقدار الورد اليومي',
                          style: theme.textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        const SizedBox(height: 8),
                        _dailyUnitSegmented(theme),
                        const SizedBox(height: 12),
                        if (_dailyUnit != _DailyUnit.pages)
                          _stepperRow(
                            theme,
                            label: 'كام ${_dailyUnit.label} في اليوم',
                            controller: _countField,
                            onMinus: () {
                              if (_portionCount > 1) {
                                setState(() {
                                  _portionCount--;
                                  _write(_countField, '$_portionCount');
                                  _syncFromUnit();
                                });
                              }
                            },
                            onPlus: () {
                              if (_portionCount < 30) {
                                setState(() {
                                  _portionCount++;
                                  _write(_countField, '$_portionCount');
                                  _syncFromUnit();
                                });
                              }
                            },
                            onChanged: (v) {
                              final n = int.tryParse(v);
                              if (n == null || n < 1) return;
                              setState(() {
                                _portionCount = n.clamp(1, 30);
                                _write(_countField, '$_portionCount');
                                _syncFromUnit();
                              });
                            },
                          ),
                        if (_dailyUnit == _DailyUnit.pages) ...[
                        _stepperRow(
                          theme,
                          label: 'المدة (الأيام)',
                          controller: _daysField,
                          onMinus: () {
                            if (_days > 1) {
                              setState(() {
                                _days--;
                                _syncFromDays();
                              });
                            }
                          },
                          onPlus: () {
                            if (_days < khatmaMaxDays) {
                              setState(() {
                                _days++;
                                _syncFromDays();
                              });
                            }
                          },
                          onChanged: (v) {
                            final n = int.tryParse(v);
                            if (n == null || n < 1) return;
                            setState(() {
                              _days = n.clamp(1, khatmaMaxDays);
                              _syncFromDays();
                            });
                          },
                        ),
                        const SizedBox(height: 12),
                        _stepperRow(
                          theme,
                          label: 'الورد اليومي (صفحة)',
                          controller: _dailyField,
                          onMinus: () {
                            if (_daily > khatmaMinDailyPages) {
                              setState(() {
                                _daily--;
                                _syncFromDaily();
                              });
                            }
                          },
                          onPlus: () {
                            if (_daily < _totalPages) {
                              setState(() {
                                _daily++;
                                _syncFromDaily();
                              });
                            }
                          },
                          onChanged: (v) {
                            final n = int.tryParse(v);
                            if (n == null || n < 1) return;
                            setState(() {
                              _daily = n;
                              _syncFromDaily();
                            });
                          },
                        ),
                        ],
                        const SizedBox(height: 14),
                        Container(
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: theme.colorScheme.primary.withValues(alpha: 0.08),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Text(
                            _dailyUnit == _DailyUnit.pages
                                ? 'كل يوم، من غير أيام راحة: $_totalPages صفحة على $_days يوم، '
                                      'يعني $_daily صفحة في اليوم.'
                                : 'كل يوم، من غير أيام راحة: $_totalPages صفحة على $_days يوم، '
                                      'يعني ${WirdPortions.amountName(_dailyUnit.portion!, _portionCount)} في اليوم '
                                      '(أول نصيب $_daily صفحة).',
                            style: theme.textTheme.bodyMedium,
                          ),
                        ),
                        const SizedBox(height: 18),
                        FilledButton(
                          onPressed: _saving ? null : _create,
                          child: Padding(
                            padding: const EdgeInsets.symmetric(vertical: 12),
                            child: Text(_saving ? 'جاري الإنشاء…' : 'إنشاء'),
                          ),
                        ),
                      ],
                    ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _colorsBlock(ThemeData theme) => Container(
    padding: const EdgeInsets.all(12),
    decoration: BoxDecoration(
      color: theme.colorScheme.surfaceContainerHighest.withValues(alpha: 0.4),
      borderRadius: BorderRadius.circular(14),
    ),
    child: Column(
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceEvenly,
          children: [
            for (var i = 0; i < khatmaMarkColors.length; i++)
              InkWell(
                borderRadius: BorderRadius.circular(10),
                onTap: () => setState(() => _color = i),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(10),
                    border: Border(
                      bottom: BorderSide(
                        color: _color == i
                            ? khatmaMarkColors[i]
                            : Colors.transparent,
                        width: 3,
                      ),
                    ),
                  ),
                  child: Icon(
                    Icons.bookmark,
                    size: 30,
                    color: khatmaMarkColors[i],
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: 6),
        Text(
          'هيتربط بالختمة علامة مرجعية بلون من دول، تقدر توصل بيها لموضعك في المصحف.',
          textAlign: TextAlign.center,
          style: theme.textTheme.bodySmall,
        ),
      ],
    ),
  );

  Widget _segmented(ThemeData theme) => Container(
    decoration: BoxDecoration(
      color: theme.colorScheme.surfaceContainerHighest.withValues(alpha: 0.5),
      borderRadius: BorderRadius.circular(10),
    ),
    padding: const EdgeInsets.all(4),
    child: Row(
      children: [
        for (final u in _ScopeUnit.values)
          Expanded(
            child: GestureDetector(
              onTap: () => _setUnit(u),
              child: Container(
                padding: const EdgeInsets.symmetric(vertical: 10),
                decoration: BoxDecoration(
                  color: _unit == u ? theme.colorScheme.primary : Colors.transparent,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  u.label,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: _unit == u
                        ? theme.colorScheme.onPrimary
                        : theme.colorScheme.onSurface,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ),
          ),
      ],
    ),
  );

  Widget _dailyUnitSegmented(ThemeData theme) => Container(
    decoration: BoxDecoration(
      color: theme.colorScheme.surfaceContainerHighest.withValues(alpha: 0.5),
      borderRadius: BorderRadius.circular(10),
    ),
    padding: const EdgeInsets.all(4),
    child: Row(
      children: [
        for (final u in _DailyUnit.values)
          Expanded(
            child: GestureDetector(
              onTap: () => _setDailyUnit(u),
              child: Container(
                padding: const EdgeInsets.symmetric(vertical: 10),
                decoration: BoxDecoration(
                  color: _dailyUnit == u
                      ? theme.colorScheme.primary
                      : Colors.transparent,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  u.label,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: _dailyUnit == u
                        ? theme.colorScheme.onPrimary
                        : theme.colorScheme.onSurface,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ),
          ),
      ],
    ),
  );

  Widget _rangeSlider(ThemeData theme) {
    final max = _unit.max.toDouble();
    final from = (_from < _to ? _from : _to).toDouble().clamp(1.0, max).toDouble();
    final to = (_from < _to ? _to : _from).toDouble().clamp(1.0, max).toDouble();
    return Column(
      children: [
        RangeSlider(
          values: RangeValues(from, to),
          min: 1,
          max: max,
          divisions: (_unit.max - 1).clamp(1, 603),
          labels: RangeLabels('${from.round()}', '${to.round()}'),
          onChanged: (v) {
            setState(() {
              _from = v.start.round();
              _to = v.end.round();
              _syncAmount();
            });
          },
        ),
        if (_unit == _ScopeUnit.surah)
          Text(
            '${_quran?.surahByNumber(from.round()).name} ← ${_quran?.surahByNumber(to.round()).name}',
            style: theme.textTheme.bodySmall,
          ),
      ],
    );
  }

  Widget _rangeChip(ThemeData theme, String text) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
    decoration: BoxDecoration(
      color: theme.colorScheme.surfaceContainerHighest.withValues(alpha: 0.6),
      borderRadius: BorderRadius.circular(8),
    ),
    child: Text(text, style: const TextStyle(fontSize: 13)),
  );

  Widget _stepperRow(
    ThemeData theme, {
    required String label,
    required TextEditingController controller,
    required VoidCallback onMinus,
    required VoidCallback onPlus,
    required ValueChanged<String> onChanged,
  }) => Row(
    children: [
      Expanded(child: Text(label, style: theme.textTheme.bodyLarge)),
      Container(
        decoration: BoxDecoration(
          color: theme.colorScheme.surfaceContainerHighest.withValues(alpha: 0.5),
          borderRadius: BorderRadius.circular(10),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            IconButton(
              onPressed: onMinus,
              icon: const Icon(Icons.remove),
              tooltip: 'أقل',
            ),
            SizedBox(
              width: 56,
              child: TextField(
                controller: controller,
                textAlign: TextAlign.center,
                keyboardType: TextInputType.number,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                decoration: const InputDecoration(
                  border: InputBorder.none,
                  isDense: true,
                ),
                onSubmitted: onChanged,
              ),
            ),
            IconButton(
              onPressed: onPlus,
              icon: const Icon(Icons.add),
              tooltip: 'أكتر',
            ),
          ],
        ),
      ),
    ],
  );
}

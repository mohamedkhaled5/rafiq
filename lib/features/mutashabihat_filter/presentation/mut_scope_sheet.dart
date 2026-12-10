import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:rafiq/features/mutashabihat_filter/data/mut_scope.dart';

/// نتيجة اختيار النطاق: [scope] = null معناها "مسح الفلتر".
class MutScopeChoice {
  const MutScopeChoice(this.data, this.scope);
  final MutScopeData data;
  final MutScope? scope;
}

/// يفتح ورقة النطاق. بترجّع null لو اتقفلت من غير تطبيق.
Future<MutScopeChoice?> pickMutScope(
  BuildContext context,
  MutScope? current,
) async {
  final data = await MutScopeData.load();
  if (!context.mounted) return null;
  return showModalBottomSheet<MutScopeChoice>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (_) => Directionality(
      textDirection: TextDirection.rtl,
      child: _ScopeSheet(data: data, current: current),
    ),
  );
}

/// شريط فوق النتائج: النطاق الشغال وعدد النتائج.
class MutScopeBar extends StatelessWidget {
  const MutScopeBar({
    super.key,
    required this.state,
    required this.data,
    required this.shown,
    required this.total,
    required this.onEdit,
    required this.onClear,
  });

  final MutScope? state;
  final MutScopeData? data;
  final int shown, total;
  final VoidCallback onEdit, onClear;

  @override
  Widget build(BuildContext context) {
    final s = state;
    final d = data;
    if (s == null || d == null) return const SizedBox.shrink();
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
      child: Card(
        margin: EdgeInsets.zero,
        color: scheme.secondaryContainer,
        child: Padding(
          padding: const EdgeInsets.all(10),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(Icons.filter_alt, size: 20, color: scheme.primary),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      'الفلتر شغال: عرض $shown من $total',
                      style: const TextStyle(fontWeight: FontWeight.bold),
                    ),
                  ),
                  TextButton(onPressed: onEdit, child: const Text('تعديل')),
                  IconButton(
                    onPressed: onClear,
                    icon: const Icon(Icons.close),
                    tooltip: 'مسح الفلتر',
                  ),
                ],
              ),
              Text(
                d.describe(s),
                style: Theme.of(context).textTheme.bodySmall,
              ),
              if (s.includeInsideBase)
                Text(
                  'وبيعرض كمان المتشابه اللي كله جوه الأساس',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ScopeSheet extends StatefulWidget {
  const _ScopeSheet({required this.data, required this.current});

  final MutScopeData data;
  final MutScope? current;

  @override
  State<_ScopeSheet> createState() => _ScopeSheetState();
}

class _ScopeSheetState extends State<_ScopeSheet> {
  late ScopeUnit _baseUnit;
  late int _baseValue;
  late bool _all;
  late ScopeUnit _tUnit;
  late int _tFrom;
  late int _tTo;
  late bool _internal;
  String? _error;

  final _basePage = TextEditingController(text: '1');
  final _fromPage = TextEditingController(text: '1');
  final _toPage = TextEditingController(text: '604');

  @override
  void initState() {
    super.initState();
    final c = widget.current;
    _baseUnit = c?.baseUnit ?? ScopeUnit.surah;
    _baseValue = c?.baseValue ?? 1;
    _all = c?.targetAll ?? true;
    _tUnit = c?.targetUnit ?? ScopeUnit.surah;
    _tFrom = c?.targetFrom ?? 1;
    _tTo = c?.targetTo ?? 114;
    _internal = c?.includeInsideBase ?? false;
    if (_baseUnit == ScopeUnit.page) _basePage.text = '$_baseValue';
    if (_tUnit == ScopeUnit.page) {
      _fromPage.text = '$_tFrom';
      _toPage.text = '$_tTo';
    }
  }

  @override
  void dispose() {
    _basePage.dispose();
    _fromPage.dispose();
    _toPage.dispose();
    super.dispose();
  }

  void _resetBase(ScopeUnit u) {
    setState(() {
      _baseUnit = u;
      _baseValue = 1;
      _error = null;
      if (u == ScopeUnit.page) _basePage.text = '1';
    });
  }

  void _resetTargetUnit(ScopeUnit u) {
    setState(() {
      _tUnit = u;
      _tFrom = 1;
      _tTo = u == ScopeUnit.surah ? 114 : (u == ScopeUnit.juz ? 30 : 604);
      _error = null;
      if (u == ScopeUnit.page) {
        _fromPage.text = '1';
        _toPage.text = '604';
      }
    });
  }

  MutScope? _build() {
    final baseMax = scopeUnitMax(_baseUnit);
    if (_baseValue < 1 || _baseValue > baseMax) return null;
    if (!_all) {
      final max = scopeUnitMax(_tUnit);
      if (_tFrom < 1 || _tFrom > max || _tTo < 1 || _tTo > max) return null;
    }
    return MutScope(
      baseUnit: _baseUnit,
      baseValue: _baseValue,
      targetAll: _all,
      targetUnit: _tUnit,
      targetFrom: _all ? 1 : _tFrom,
      targetTo: _all ? scopeUnitMax(_tUnit) : _tTo,
      includeInsideBase: _internal,
    );
  }

  void _apply() {
    final scope = _build();
    if (scope == null) {
      setState(() => _error = 'فيه رقم مش مظبوط. راجع الأساس أو نطاق المقارنة.');
      return;
    }
    Navigator.pop(context, MutScopeChoice(widget.data, scope));
  }

  Widget _pageField(
    TextEditingController c,
    String label,
    ValueChanged<int> onChanged,
  ) {
    final n = int.tryParse(c.text.trim());
    final hint = (n != null && n >= 1 && n <= 604)
        ? widget.data.hint(ScopeUnit.page, n)
        : null;
    return TextField(
      controller: c,
      keyboardType: TextInputType.number,
      inputFormatters: [FilteringTextInputFormatter.digitsOnly],
      onChanged: (t) {
        onChanged(int.tryParse(t.trim()) ?? 0);
        setState(() => _error = null);
      },
      decoration: InputDecoration(
        labelText: label,
        helperText: hint,
        helperMaxLines: 2,
        border: const OutlineInputBorder(),
        isDense: true,
      ),
    );
  }

  Widget _picker({
    required ScopeUnit unit,
    required int value,
    required String label,
    required ValueChanged<int> onChanged,
    TextEditingController? pageCtl,
  }) {
    if (unit == ScopeUnit.page) {
      return _pageField(pageCtl ?? _basePage, label, onChanged);
    }
    return DropdownButtonFormField<int>(
      key: ValueKey('$unit-$label-$value'),
      initialValue: value,
      isExpanded: true,
      decoration: InputDecoration(
        labelText: label,
        border: const OutlineInputBorder(),
        isDense: true,
        helperText: widget.data.hint(unit, value),
        helperMaxLines: 2,
      ),
      items: [
        for (var n = 1; n <= scopeUnitMax(unit); n++)
          DropdownMenuItem(
            value: n,
            child: Text(
              widget.data.label(unit, n),
              overflow: TextOverflow.ellipsis,
            ),
          ),
      ],
      onChanged: (v) {
        if (v == null) return;
        onChanged(v);
        setState(() => _error = null);
      },
    );
  }

  Widget _unitSegments(
    ScopeUnit unit,
    ValueChanged<ScopeUnit> onChanged,
  ) => SegmentedButton<ScopeUnit>(
    showSelectedIcon: false,
    segments: const [
      ButtonSegment(value: ScopeUnit.surah, label: Text('سورة')),
      ButtonSegment(value: ScopeUnit.juz, label: Text('جزء')),
      ButtonSegment(value: ScopeUnit.page, label: Text('صفحة')),
    ],
    selected: {unit},
    onSelectionChanged: (s) => onChanged(s.first),
  );

  @override
  Widget build(BuildContext context) {
    final preview = _build();
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: EdgeInsets.only(
        bottom: MediaQuery.of(context).viewInsets.bottom,
      ),
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text('فلتر المتشابهات', style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: 4),
          Text(
            'اختار الأساس (سورة أو جزء أو صفحة)، واختار تقارنه بإيه. أي نتيجة تظهر لازم يكون فيها مكان جوه الأساس.',
            style: Theme.of(context).textTheme.bodySmall,
          ),
          const Divider(height: 24),
          const Text('الأساس', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
          const SizedBox(height: 8),
          _unitSegments(_baseUnit, _resetBase),
          const SizedBox(height: 10),
          _picker(
            unit: _baseUnit,
            value: _baseValue,
            label: 'اختار ال${widget.data.unitName(_baseUnit)}',
            pageCtl: _basePage,
            onChanged: (v) => setState(() => _baseValue = v),
          ),
          const Divider(height: 24),
          const Text('يقارن مع', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
          const SizedBox(height: 8),
          SegmentedButton<bool>(
            showSelectedIcon: false,
            segments: const [
              ButtonSegment(value: true, label: Text('باقي القرآن')),
              ButtonSegment(value: false, label: Text('نطاق محدد')),
            ],
            selected: {_all},
            onSelectionChanged: (s) => setState(() {
              _all = s.first;
              _error = null;
            }),
          ),
          if (!_all) ...[
            const SizedBox(height: 10),
            _unitSegments(_tUnit, _resetTargetUnit),
            const SizedBox(height: 10),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: _picker(
                    unit: _tUnit,
                    value: _tFrom,
                    label: 'من',
                    pageCtl: _fromPage,
                    onChanged: (v) => setState(() {
                      _tFrom = v;
                      if (_tTo < v) _tTo = v;
                    }),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: _picker(
                    unit: _tUnit,
                    value: _tTo,
                    label: 'إلى',
                    pageCtl: _toPage,
                    onChanged: (v) => setState(() => _tTo = v),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              'الترتيب مابيفرقش: «من الناس إلى الفاتحة» هو نفسه «من الفاتحة إلى الناس».',
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ],
          const SizedBox(height: 4),
          Text(
            'الأساس بيتشال من المقارنة أوتوماتيك، فمفيش آية هتتقارن بنفسها.',
            style: Theme.of(context).textTheme.bodySmall,
          ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('اعرض كمان المتشابه اللي كله جوه الأساس'),
            value: _internal,
            onChanged: (v) => setState(() => _internal = v),
          ),
          if (preview != null)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: scheme.surfaceContainerHighest,
                borderRadius: BorderRadius.circular(8),
              ),
              child: Text(
                widget.data.describe(preview),
                style: const TextStyle(fontWeight: FontWeight.w600),
              ),
            ),
          if (_error != null)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(
                _error!,
                style: TextStyle(color: scheme.error),
              ),
            ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: FilledButton.icon(
                  onPressed: _apply,
                  icon: const Icon(Icons.check),
                  label: const Text('تطبيق الفلتر'),
                ),
              ),
              const SizedBox(width: 8),
              OutlinedButton(
                onPressed: () =>
                    Navigator.pop(context, MutScopeChoice(widget.data, null)),
                child: const Text('مسح الفلتر'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

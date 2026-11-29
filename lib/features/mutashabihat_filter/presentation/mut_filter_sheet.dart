import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:rafiq/features/mutashabihat_filter/data/mut_filter.dart';

/// نتيجة اختيار الفلتر: [state] = null معناها "مسح الفلتر".
class MutFilterChoice {
  const MutFilterChoice(this.data, this.state);
  final MutFilterData data;
  final MutFilterState? state;
}

/// يفتح ورقة الفلتر. بيرجّع null لو قفلتها من غير تطبيق.
Future<MutFilterChoice?> pickMutFilter(
  BuildContext context,
  MutFilterState? current,
) async {
  final data = await MutFilterData.load();
  if (!context.mounted) return null;
  return showModalBottomSheet<MutFilterChoice>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (_) => Directionality(
      textDirection: TextDirection.rtl,
      child: _FilterSheet(data: data, current: current),
    ),
  );
}

/// شريط فوق النتائج: زرار الفلتر + ملخص الفلتر الشغال وعدد النتائج.
class MutFilterBar extends StatelessWidget {
  const MutFilterBar({
    super.key,
    required this.state,
    required this.data,
    required this.shown,
    required this.total,
    required this.onEdit,
    required this.onClear,
  });

  final MutFilterState? state;
  final MutFilterData? data;
  final int shown, total;
  final VoidCallback onEdit, onClear;

  String _describe(FRange r) {
    final d = data;
    if (d == null) return '';
    if (r.unit == FUnit.all) return 'كل القرآن';
    final parts = [
      for (final run in r.runs())
        run[0] == run[1]
            ? d.label(r.unit, run[0])
            : '${d.label(r.unit, run[0])} ← ${d.label(r.unit, run[1])}',
    ];
    return parts.join('، ');
  }

  @override
  Widget build(BuildContext context) {
    final s = state;
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
      child: Card(
        margin: EdgeInsets.zero,
        color: s == null ? null : scheme.secondaryContainer,
        child: Padding(
          padding: const EdgeInsets.all(10),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(
                    Icons.filter_alt_outlined,
                    size: 20,
                    color: scheme.primary,
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      s == null
                          ? 'فلتر متقدم (سورة / جزء / نطاق)'
                          : 'الفلتر شغال: عرض $shown من $total',
                      style: const TextStyle(fontWeight: FontWeight.bold),
                    ),
                  ),
                  TextButton(
                    onPressed: onEdit,
                    child: Text(s == null ? 'تطبيق فلتر' : 'تعديل'),
                  ),
                  if (s != null)
                    IconButton(
                      onPressed: onClear,
                      icon: const Icon(Icons.close),
                      tooltip: 'مسح الفلتر',
                    ),
                ],
              ),
              if (s != null) ...[
                Text(
                  'الطرف الأول: ${_describe(s.a)}',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
                Text(
                  'يقارن مع: ${_describe(s.b)}',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _FilterSheet extends StatefulWidget {
  const _FilterSheet({required this.data, required this.current});
  final MutFilterData data;
  final MutFilterState? current;

  @override
  State<_FilterSheet> createState() => _FilterSheetState();
}

class _FilterSheetState extends State<_FilterSheet> {
  late FUnit _aUnit;
  late Set<int> _aSel;
  late FUnit _bUnit;
  late Set<int> _bSel;
  late bool _internal;
  String? _error;

  @override
  void initState() {
    super.initState();
    final c = widget.current;
    final aUnit = c?.a.unit;
    _aUnit = (aUnit == null || aUnit == FUnit.all) ? FUnit.surah : aUnit;
    _aSel = {...?c?.a.values};
    _bUnit = c?.b.unit ?? FUnit.all;
    _bSel = {...?c?.b.values};
    _internal = c?.includeInternal ?? false;
  }

  void _apply() {
    if (_aSel.isEmpty) {
      setState(
        () =>
            _error = 'اختار الطرف الأول اضغط علي إضافة (سورة أو جزء أو صفحات).',
      );
      return;
    }
    if (_bUnit != FUnit.all && _bSel.isEmpty) {
      setState(() => _error = 'اختار الطرف التاني، أو خليه "كل القرآن".');
      return;
    }
    final state = MutFilterState(
      a: FRange(_aUnit, _aSel),
      b: _bUnit == FUnit.all ? const FRange.all() : FRange(_bUnit, _bSel),
      includeInternal: _internal,
    );
    Navigator.pop(context, MutFilterChoice(widget.data, state));
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(
        bottom: MediaQuery.of(context).viewInsets.bottom,
      ),
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text(
            'فلتر المتشابهات المتقدم',
            style: Theme.of(context).textTheme.titleLarge,
          ),
          const SizedBox(height: 4),
          Text(
            'بيظبط على النتائج اللي طلعتلك فوق: يظهر بس اللي ليه مكان في الطرف الأول ومكان تاني في الطرف الثاني.',
            style: Theme.of(context).textTheme.bodySmall,
          ),
          const Divider(height: 24),
          _SideEditor(
            title: 'الطرف الأول (اللي بتدرسه)',
            allowAll: false,
            data: widget.data,
            unit: _aUnit,
            selected: _aSel,
            onChanged: (u, s) => setState(() {
              _aUnit = u;
              _aSel = s;
              _error = null;
            }),
          ),
          const Divider(height: 24),
          _SideEditor(
            title: 'يقارن مع',
            allowAll: true,
            data: widget.data,
            unit: _bUnit,
            selected: _bSel,
            onChanged: (u, s) => setState(() {
              _bUnit = u;
              _bSel = s;
              _error = null;
            }),
          ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text(
              'اعرض كمان العبارات المكررة جوه الطرف الأول نفسه',
            ),
            value: _internal,
            onChanged: (v) => setState(() => _internal = v),
          ),
          if (_error != null)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Text(
                _error!,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            ),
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
                    Navigator.pop(context, MutFilterChoice(widget.data, null)),
                child: const Text('مسح الفلتر'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _SideEditor extends StatefulWidget {
  const _SideEditor({
    required this.title,
    required this.allowAll,
    required this.data,
    required this.unit,
    required this.selected,
    required this.onChanged,
  });

  final String title;
  final bool allowAll;
  final MutFilterData data;
  final FUnit unit;
  final Set<int> selected;
  final void Function(FUnit unit, Set<int> selected) onChanged;

  @override
  State<_SideEditor> createState() => _SideEditorState();
}

class _SideEditorState extends State<_SideEditor> {
  int _from = 1;
  int _to = 1;
  final _fromCtl = TextEditingController(text: '1');
  final _toCtl = TextEditingController(text: '1');

  @override
  void dispose() {
    _fromCtl.dispose();
    _toCtl.dispose();
    super.dispose();
  }

  static String _unitName(FUnit u) => switch (u) {
    FUnit.all => 'كل القرآن',
    FUnit.surah => 'سور',
    FUnit.juz => 'أجزاء',
    FUnit.page => 'صفحات',
  };

  void _add() {
    final unit = widget.unit;
    int a = _from, z = _to;
    if (unit == FUnit.page) {
      a = int.tryParse(_fromCtl.text.trim()) ?? 0;
      z = int.tryParse(_toCtl.text.trim()) ?? 0;
      if (a < 1 || z < 1 || a > 604 || z > 604) return;
    }
    if (a > z) {
      final t = a;
      a = z;
      z = t;
    }
    final next = {...widget.selected, for (var n = a; n <= z; n++) n};
    widget.onChanged(unit, next);
  }

  void _removeRun(List<int> run) {
    final next = {...widget.selected}
      ..removeWhere((n) => n >= run[0] && n <= run[1]);
    widget.onChanged(widget.unit, next);
  }

  Widget _drop(String label, int value, ValueChanged<int> onChanged) {
    final unit = widget.unit;
    return Expanded(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 3),
        child: DropdownButtonFormField<int>(
          initialValue: value,
          isExpanded: true,
          decoration: InputDecoration(
            labelText: label,
            border: const OutlineInputBorder(),
            isDense: true,
          ),
          items: [
            for (var n = 1; n <= fMax(unit); n++)
              DropdownMenuItem(
                value: n,
                child: Text(
                  widget.data.label(unit, n),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
          ],
          onChanged: (v) {
            if (v != null) onChanged(v);
          },
        ),
      ),
    );
  }

  Widget _pageField(TextEditingController c, String label) {
    final n = int.tryParse(c.text.trim());
    final hint = n != null && n >= 1 && n <= 604
        ? widget.data.label(FUnit.page, n)
        : null;
    return Expanded(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 3),
        child: TextField(
          controller: c,
          keyboardType: TextInputType.number,
          inputFormatters: [FilteringTextInputFormatter.digitsOnly],
          onChanged: (_) => setState(() {}),
          decoration: InputDecoration(
            labelText: label,
            helperText: hint,
            helperMaxLines: 2,
            border: const OutlineInputBorder(),
            isDense: true,
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final unit = widget.unit;
    final units = [
      if (widget.allowAll) FUnit.all,
      FUnit.surah,
      FUnit.juz,
      FUnit.page,
    ];
    final runs = FRange(unit, widget.selected).runs();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          widget.title,
          style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
        ),
        const SizedBox(height: 8),
        SegmentedButton<FUnit>(
          showSelectedIcon: false,
          segments: [
            for (final u in units)
              ButtonSegment(value: u, label: Text(_unitName(u))),
          ],
          selected: {unit},
          onSelectionChanged: (s) {
            setState(() {
              _from = 1;
              _to = 1;
              _fromCtl.text = '1';
              _toCtl.text = '1';
            });
            widget.onChanged(s.first, <int>{});
          },
        ),
        if (unit != FUnit.all) ...[
          const SizedBox(height: 10),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (unit == FUnit.page) ...[
                _pageField(_fromCtl, 'من صفحة'),
                _pageField(_toCtl, 'إلى صفحة'),
              ] else ...[
                _drop(
                  'من',
                  _from,
                  (v) => setState(() {
                    _from = v;
                    if (_to < v) _to = v;
                  }),
                ),
                _drop('إلى', _to, (v) => setState(() => _to = v)),
              ],
              Padding(
                padding: const EdgeInsets.only(right: 4),
                child: FilledButton.tonal(
                  onPressed: _add,
                  child: const Text('إضافة'),
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            'اختار واحدة (من وإلى نفس العنصر) أو نطاق، وكرّر الإضافة لو عايز أكتر من نطاق.',
            style: Theme.of(context).textTheme.bodySmall,
          ),
          const SizedBox(height: 6),
          Wrap(
            spacing: 6,
            runSpacing: 4,
            children: [
              for (final run in runs)
                InputChip(
                  label: Text(
                    run[0] == run[1]
                        ? widget.data.label(unit, run[0])
                        : 'من ${widget.data.label(unit, run[0])} إلى ${widget.data.label(unit, run[1])}',
                  ),
                  onDeleted: () => _removeRun(run),
                ),
            ],
          ),
        ],
      ],
    );
  }
}

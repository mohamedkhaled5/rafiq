// إنشاء وتعديل خطة ورد: صفحات، أجزاء، سور وآيات، أو ختمة في مدة. وتقسيم الورد
// على اليوم (اختياري).

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:rafiq/features/wird/data/wird_portions.dart';
import 'package:rafiq/features/wird/data/wird_quran.dart';
import 'package:rafiq/features/wird/data/wird_store.dart';

enum _Method { pages, juz, range, khatma }

const _sessionPresets = ['بعد الفجر', 'بعد الظهر', 'بعد العصر', 'بعد المغرب', 'بعد العشاء'];

class WirdPlanEditor extends StatefulWidget {
  const WirdPlanEditor({super.key, this.plan});

  /// null = خطة جديدة.
  final WirdPlan? plan;

  @override
  State<WirdPlanEditor> createState() => _WirdPlanEditorState();
}

class _WirdPlanEditorState extends State<WirdPlanEditor> {
  WirdQuran? _quran;
  String? _loadError;

  final _name = TextEditingController();
  final _pages = TextEditingController(text: '5');
  final _khatmaDays = TextEditingController(text: '30');
  final _startAyah = TextEditingController(text: '1');
  final _endAyah = TextEditingController(text: '1');
  final _wStartPage = TextEditingController(text: '1');
  final _wStartAyah = TextEditingController(text: '1');
  final Map<String, TextEditingController> _sessionCtl = {};

  _Method _method = _Method.pages;
  WirdKind _kind = WirdKind.read;
  WirdPortionUnit _portionUnit = WirdPortionUnit.juz;
  int _portionCount = 1;
  int _startSurah = 1;
  int _endSurah = 1;
  int _wStartSurah = 1;
  bool _startBySurah = false;
  bool _split = false;
  final Set<String> _picked = {};
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    final p = widget.plan;
    if (p != null) {
      _name.text = p.name;
      _wStartPage.text = '${p.startPage}';
      if (p.isKhatma) {
        _method = _Method.khatma;
        _khatmaDays.text = '${p.khatmaDays ?? 30}';
      } else if (p.unit == WirdUnit.range) {
        _method = _Method.range;
      } else if (p.unit == WirdUnit.juz) {
        _method = _Method.juz;
        final unit = p.portionUnit;
        if (p.isPortioned && unit != null) {
          _portionUnit = unit;
          _portionCount = p.portionCount;
        } else {
          // خطة قديمة كانت بالجزء (0.5 / 1 / 2 / 3) — بنحولها لوحدة وكام وحدة.
          final j = p.juzAmount ?? 1;
          _portionUnit = j >= 1
              ? WirdPortionUnit.juz
              : (j >= 0.5 ? WirdPortionUnit.hizb : WirdPortionUnit.rub);
          _portionCount = (j * 8 / _portionUnit.quarters).round().clamp(1, 30);
        }
      } else {
        _method = _Method.pages;
        _pages.text = '${p.amount}';
      }
      if (!p.isKhatma) _kind = p.kind;
      if (p.sessions.isNotEmpty) {
        _split = true;
        for (final s in p.sessions) {
          _picked.add(s.label);
          _ctl(s.label).text = '${s.amount}';
        }
      }
    }
    WirdQuran.load().then((q) {
      if (!mounted) return;
      setState(() {
        _quran = q;
        final p = widget.plan;
        if (p != null && p.unit == WirdUnit.range) {
          final (s1, a1) = q.surahAyahOf(p.rangeStart);
          final (s2, a2) = q.surahAyahOf(p.rangeEnd);
          _startSurah = s1;
          _endSurah = s2;
          _startAyah.text = '$a1';
          _endAyah.text = '$a2';
        }
      });
    }).catchError((Object e) {
      if (mounted) setState(() => _loadError = '$e');
    });
  }

  @override
  void dispose() {
    _name.dispose();
    _pages.dispose();
    _khatmaDays.dispose();
    _startAyah.dispose();
    _endAyah.dispose();
    _wStartPage.dispose();
    _wStartAyah.dispose();
    for (final c in _sessionCtl.values) {
      c.dispose();
    }
    super.dispose();
  }

  TextEditingController _ctl(String label) =>
      _sessionCtl.putIfAbsent(label, () => TextEditingController());

  // ---------- حسابات ----------
  int? get _amount {
    switch (_method) {
      case _Method.pages:
        final n = int.tryParse(_pages.text.trim());
        return (n != null && n >= 1 && n <= 604) ? n : null;
      case _Method.juz:
        return _firstPortion?.pages;
      case _Method.khatma:
        final d = int.tryParse(_khatmaDays.text.trim());
        return (d != null && d >= 1 && d <= 365) ? (wirdTotalPages / d).ceil() : null;
      case _Method.range:
        final q = _quran;
        final a1 = int.tryParse(_startAyah.text.trim());
        final a2 = int.tryParse(_endAyah.text.trim());
        if (q == null || a1 == null || a2 == null) return null;
        if (a1 < 1 || a1 > q.surahByNumber(_startSurah).numberOfAyahs) return null;
        if (a2 < 1 || a2 > q.surahByNumber(_endSurah).numberOfAyahs) return null;
        final g1 = q.globalOf(_startSurah, a1);
        final g2 = q.globalOf(_endSurah, a2);
        return g2 >= g1 ? g2 - g1 + 1 : null;
    }
  }

  /// أول نصيب من صفحة البداية بالربع/الحزب/الجزء اللي اتختاروا.
  WirdPortion? get _firstPortion {
    final start = _startPageValue;
    if (start == null) return null;
    return WirdPortions.first(
      startPage: start,
      unit: _portionUnit,
      count: _portionCount,
    );
  }

  /// الصفحة اللي الورد بيبدأ منها (من رقم الصفحة أو من سورة وآية).
  int? get _startPageValue {
    if (!_startBySurah) {
      final n = int.tryParse(_wStartPage.text.trim());
      return (n != null && n >= 1 && n <= 604) ? n : null;
    }
    final q = _quran;
    final a = int.tryParse(_wStartAyah.text.trim());
    if (q == null || a == null) return null;
    if (a < 1 || a > q.surahByNumber(_wStartSurah).numberOfAyahs) return null;
    return q.pageOfAyah(q.globalOf(_wStartSurah, a));
  }

  String get _unitWord => _method == _Method.range ? 'آية' : 'صفحة';

  void _splitEvenly() {
    final total = _amount;
    final labels = _sessionPresets.where(_picked.contains).toList();
    if (total == null || labels.isEmpty) return;
    final base = total ~/ labels.length;
    var extra = total % labels.length;
    for (final l in labels) {
      _ctl(l).text = '${base + (extra > 0 ? 1 : 0)}';
      if (extra > 0) extra--;
    }
  }

  void _toast(String t) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(t)));
  }

  Future<void> _save() async {
    final startPage = _method == _Method.range ? 1 : _startPageValue;
    if (startPage == null) {
      _toast('راجع مكان بداية الورد (الصفحة أو الآية).');
      return;
    }
    final total = _amount;
    if (total == null) {
      _toast(_method == _Method.range
          ? 'راجع النطاق: الآيات لازم تكون موجودة في السورة، والنهاية بعد البداية.'
          : 'راجع الرقم اللي كتبته.');
      return;
    }
    final sessions = <WirdSession>[];
    if (_split) {
      var sum = 0;
      for (final l in _sessionPresets.where(_picked.contains)) {
        final n = int.tryParse(_ctl(l).text.trim()) ?? 0;
        if (n < 1) {
          _toast('اكتب مقدار لكل ميعاد "$l".');
          return;
        }
        sum += n;
        sessions.add(WirdSession(label: l, amount: n));
      }
      if (sessions.isNotEmpty && sum != total) {
        _toast('مجموع المواعيد ($sum) لازم يساوي الورد اليومي ($total $_unitWord).');
        return;
      }
    }
    setState(() => _saving = true);
    final existing = widget.plan;
    final kind = _method == _Method.khatma ? WirdKind.khatma : _kind;
    final name = _name.text.trim().isEmpty ? kind.label : _name.text.trim();
    final plan = existing ??
        WirdPlan(
          id: WirdStore.newId(),
          name: name,
          kind: kind,
          unit: WirdUnit.pages,
          amount: total,
          createdOn: WirdStore.todayKey(),
        );
    plan
      ..name = name
      ..kind = kind
      ..amount = total
      ..sessions = sessions;
    if (_method != _Method.range) plan.startPage = startPage;
    switch (_method) {
      case _Method.pages:
        plan
          ..unit = WirdUnit.pages
          ..juzAmount = null
          ..portionUnit = null
          ..portionCount = 0;
      case _Method.juz:
        plan
          ..unit = WirdUnit.juz
          ..juzAmount = _portionCount * _portionUnit.quarters / 8
          ..portionUnit = _portionUnit
          ..portionCount = _portionCount;
      case _Method.khatma:
        final days = int.parse(_khatmaDays.text.trim());
        plan
          ..unit = WirdUnit.pages
          ..juzAmount = null
          ..portionUnit = null
          ..portionCount = 0
          ..khatmaDays = days;
        plan.khatmaStart ??= WirdStore.todayKey();
      case _Method.range:
        final q = _quran!;
        plan
          ..unit = WirdUnit.range
          ..juzAmount = null
          ..portionUnit = null
          ..portionCount = 0
          ..rangeStart = q.globalOf(_startSurah, int.parse(_startAyah.text.trim()))
          ..rangeEnd = q.globalOf(_endSurah, int.parse(_endAyah.text.trim()));
    }
    await WirdStore.savePlan(plan);
    if (mounted) Navigator.pop(context, true);
  }

  // ---------- واجهة ----------
  Widget _section(String title, List<Widget> children) => Padding(
    padding: const EdgeInsets.fromLTRB(16, 14, 16, 0),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(title, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
        const SizedBox(height: 8),
        ...children,
      ],
    ),
  );

  Widget _numberField(TextEditingController c, String label) => TextField(
    controller: c,
    keyboardType: TextInputType.number,
    inputFormatters: [FilteringTextInputFormatter.digitsOnly],
    decoration: InputDecoration(labelText: label, border: const OutlineInputBorder()),
    onChanged: (_) => setState(() {}),
  );

  Widget _surahDropdown(int value, ValueChanged<int> onChanged) {
    final q = _quran!;
    return DropdownButton<int>(
      isExpanded: true,
      value: value,
      items: [
        for (final s in q.surahs)
          DropdownMenuItem(value: s.number, child: Text('${s.number}. ${s.name}')),
      ],
      onChanged: (v) {
        if (v != null) setState(() => onChanged(v));
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final editing = widget.plan != null;
    final total = _amount;
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        appBar: AppBar(title: Text(editing ? 'تعديل الورد' : 'ورد جديد'), centerTitle: true),
        body: _loadError != null
            ? Center(child: Padding(padding: const EdgeInsets.all(24), child: Text('تعذر تحميل بيانات المصحف:\n$_loadError')))
            : _quran == null
                ? const Center(child: CircularProgressIndicator())
                : ListView(
                    padding: const EdgeInsets.only(bottom: 32),
                    children: [
                      _section('اسم الورد', [
                        TextField(
                          controller: _name,
                          decoration: const InputDecoration(
                            hintText: 'مثال: وردي بعد الفجر',
                            border: OutlineInputBorder(),
                          ),
                        ),
                      ]),
                      _section('طريقة تحديد الورد', [
                        Wrap(
                          spacing: 8,
                          children: [
                            for (final e in const {
                              _Method.pages: 'بالصفحات',
                              _Method.juz: 'بالأجزاء والأرباع',
                              _Method.range: 'بالسور والآيات',
                              _Method.khatma: 'ختمة في مدة',
                            }.entries)
                              ChoiceChip(
                                label: Text(e.value),
                                selected: _method == e.key,
                                onSelected: (_) => setState(() => _method = e.key),
                              ),
                          ],
                        ),
                      ]),
                      if (_method != _Method.khatma)
                        _section('نوع الورد (كل نوع ليه سجل مستقل)', [
                          Wrap(
                            spacing: 8,
                            children: [
                              for (final k in const [
                                WirdKind.read,
                                WirdKind.memorize,
                                WirdKind.review,
                                WirdKind.listen,
                              ])
                                ChoiceChip(
                                  label: Text(k.label),
                                  selected: _kind == k,
                                  onSelected: (_) => setState(() => _kind = k),
                                ),
                            ],
                          ),
                        ]),
                      if (_method == _Method.pages)
                        _section('عدد الصفحات يوميًا', [
                          Wrap(
                            spacing: 8,
                            children: [
                              for (final n in const [5, 10, 20])
                                ActionChip(
                                  label: Text('$n صفحة'),
                                  onPressed: () => setState(() => _pages.text = '$n'),
                                ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          _numberField(_pages, 'أو اكتب رقم (من 1 إلى 604)'),
                        ]),
                      if (_method == _Method.juz) _buildPortionPicker(),
                      if (_method == _Method.range)
                        _section('نطاق الآيات (بيتكرر كل يوم)', [
                          const Text('من'),
                          _surahDropdown(_startSurah, (v) => _startSurah = v),
                          _numberField(_startAyah, 'رقم الآية'),
                          const SizedBox(height: 10),
                          const Text('إلى'),
                          _surahDropdown(_endSurah, (v) => _endSurah = v),
                          _numberField(_endAyah, 'رقم الآية'),
                        ]),
                      if (_method == _Method.khatma)
                        _section('ختمة في كام يوم؟', [
                          Wrap(
                            spacing: 8,
                            children: [
                              for (final d in const [7, 15, 30, 60, 90])
                                ActionChip(
                                  label: Text('$d يوم'),
                                  onPressed: () => setState(() => _khatmaDays.text = '$d'),
                                ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          _numberField(_khatmaDays, 'أو اكتب عدد الأيام (من 1 إلى 365)'),
                        ]),
                      if (_method != _Method.range)
                        _section('الورد يبدأ منين؟', [
                          Wrap(
                            spacing: 8,
                            children: [
                              ChoiceChip(
                                label: const Text('من صفحة'),
                                selected: !_startBySurah,
                                onSelected: (_) => setState(() => _startBySurah = false),
                              ),
                              ChoiceChip(
                                label: const Text('من سورة وآية'),
                                selected: _startBySurah,
                                onSelected: (_) => setState(() => _startBySurah = true),
                              ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          if (!_startBySurah)
                            _numberField(_wStartPage, 'رقم الصفحة (من 1 إلى 604)')
                          else ...[
                            _surahDropdown(_wStartSurah, (v) => _wStartSurah = v),
                            _numberField(_wStartAyah, 'رقم الآية'),
                          ],
                          const SizedBox(height: 6),
                          Text(
                            _startPageValue == null
                                ? 'راجع الرقم.'
                                : 'الورد هيبدأ من صفحة ${_startPageValue!}، ويمشي بالترتيب كتلة كتلة (كل كتلة = ورد يوم).',
                            style: const TextStyle(fontSize: 12),
                          ),
                        ]),
                      Padding(
                        padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                        child: Text(
                          total == null
                              ? 'الورد اليومي: راجع المدخلات.'
                              : 'الورد اليومي: $total $_unitWord.',
                          style: Theme.of(context).textTheme.titleSmall,
                        ),
                      ),
                      SwitchListTile(
                        contentPadding: const EdgeInsets.symmetric(horizontal: 16),
                        title: const Text('قسّم الورد على اليوم'),
                        subtitle: const Text('اختياري. تقدر تقرا في أي وقت من غير ما تتقيد بالمواعيد.'),
                        value: _split,
                        onChanged: (v) => setState(() => _split = v),
                      ),
                      if (_split) ..._buildSessions(total),
                      Padding(
                        padding: const EdgeInsets.all(16),
                        child: FilledButton.icon(
                          onPressed: _saving ? null : _save,
                          icon: const Icon(Icons.check),
                          label: Text(editing ? 'حفظ التعديل' : 'احفظ الورد'),
                        ),
                      ),
                    ],
                  ),
      ),
    );
  }

  /// مقدار الورد يوميًا: ربع، ربعين، ثلاثة أرباع، حزب، جزء، وأي عدد تاني.
  Widget _buildPortionPicker() {
    final first = _firstPortion;
    final name = WirdPortions.amountName(_portionUnit, _portionCount);
    return _section('مقدار الورد يوميًا', [
      Wrap(
        spacing: 8,
        runSpacing: 4,
        children: [
          for (final (unit, n) in const <(WirdPortionUnit, int)>[
            (WirdPortionUnit.rub, 1),
            (WirdPortionUnit.rub, 2),
            (WirdPortionUnit.rub, 3),
            (WirdPortionUnit.hizb, 1),
            (WirdPortionUnit.juz, 1),
            (WirdPortionUnit.juz, 2),
            (WirdPortionUnit.juz, 3),
          ])
            ChoiceChip(
              label: Text(WirdPortions.amountName(unit, n)),
              selected: _portionUnit == unit && _portionCount == n,
              onSelected: (_) => setState(() {
                _portionUnit = unit;
                _portionCount = n;
              }),
            ),
        ],
      ),
      const SizedBox(height: 10),
      Row(
        children: [
          for (final u in WirdPortionUnit.values)
            Padding(
              padding: const EdgeInsetsDirectional.only(end: 6),
              child: ChoiceChip(
                label: Text(u.label),
                selected: _portionUnit == u,
                onSelected: (_) => setState(() => _portionUnit = u),
              ),
            ),
          const Spacer(),
          IconButton(
            tooltip: 'أقل',
            onPressed: _portionCount > 1
                ? () => setState(() => _portionCount--)
                : null,
            icon: const Icon(Icons.remove_circle_outline),
          ),
          Text('$_portionCount', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
          IconButton(
            tooltip: 'أكتر',
            onPressed: _portionCount < 30
                ? () => setState(() => _portionCount++)
                : null,
            icon: const Icon(Icons.add_circle_outline),
          ),
        ],
      ),
      const SizedBox(height: 6),
      Text(
        first == null
            ? 'حدد مكان بداية الورد الأول، وبعدها بيظهر لك مقدار الورد بالصفحات.'
            : 'الورد اليومي: $name — ${first.pages} صفحة (من صفحة ${first.startPage} إلى صفحة ${first.endPage}). '
                'الأرباع والأحزاب والأجزاء على حدود المصحف نفسها، فطول اليوم بيتغيّر شوية من نصيب لنصيب.',
        style: const TextStyle(fontSize: 12),
      ),
    ]);
  }

  List<Widget> _buildSessions(int? total) {
    final labels = _sessionPresets.where(_picked.contains).toList();
    var sum = 0;
    for (final l in labels) {
      sum += int.tryParse(_ctl(l).text.trim()) ?? 0;
    }
    return [
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16),
        child: Wrap(
          spacing: 8,
          children: [
            for (final l in _sessionPresets)
              FilterChip(
                label: Text(l),
                selected: _picked.contains(l),
                onSelected: (v) => setState(() {
                  if (v) {
                    _picked.add(l);
                  } else {
                    _picked.remove(l);
                  }
                  _splitEvenly();
                }),
              ),
          ],
        ),
      ),
      for (final l in labels)
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
          child: _numberField(_ctl(l), '$l ($_unitWord)'),
        ),
      if (labels.isNotEmpty)
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  'المجموع $sum من ${total ?? '-'}',
                  style: TextStyle(
                    color: (total != null && sum == total) ? null : Theme.of(context).colorScheme.error,
                  ),
                ),
              ),
              TextButton(
                onPressed: () => setState(_splitEvenly),
                child: const Text('وزّع بالتساوي'),
              ),
            ],
          ),
        ),
    ];
  }
}

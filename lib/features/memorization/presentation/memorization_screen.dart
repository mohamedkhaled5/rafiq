// وضع الحفظ: بتختار مقطع (سورة من آية إلى آية)، والتطبيق يخفي الآيات أو
// كلمات منها وانت تسمّع من حفظك وتضغط تظهر الكلمة وتتأكد. وفيه تشغيل الصوت
// مع تكرار كل آية. النص بيتخفي على الشاشة بس ومابيتغيرش، وبيتعرض من
// الآيات المحفوظة في التطبيق زي ما هي.

import 'package:rafiq/core/help/help_button.dart';
import 'package:flutter/material.dart';
import 'package:rafiq/features/memorization/presentation/memorization_practice_screen.dart';
import 'package:rafiq/features/quran/data/offline_quran_data.dart';
import 'package:rafiq/features/quran/domain/entities/quran_entities.dart';
import 'package:rafiq/features/audio/domain/quran_reciters.dart';

class MemorizationScreen extends StatefulWidget {
  const MemorizationScreen({super.key});

  @override
  State<MemorizationScreen> createState() => _MemorizationScreenState();
}

class _MemorizationScreenState extends State<MemorizationScreen> {
  OfflineQuranData? _quran;
  int _surah = 1;
  int _from = 1;
  int _to = 7;
  HideMode _mode = HideMode.percent;
  int _percent = 50;
  String _reciter = 'ar.alafasy';
  int _perAyah = 3;
  int _rounds = 1;

  @override
  void initState() {
    super.initState();
    OfflineQuranData.load().then((q) {
      if (!mounted) return;
      setState(() {
        _quran = q;
        _to = _count(1, q);
      });
    });
  }

  int _count(int surah, OfflineQuranData q) {
    for (final s in q.surahs) {
      if (s.number == surah) return s.numberOfAyahs;
    }
    return 1;
  }

  static const _modeNames = {
    HideMode.wholeAyah: 'إخفاء الآية كلها',
    HideMode.percent: 'إخفاء نسبة من الكلمات',
    HideMode.lastHalf: 'إخفاء النصف الأخير من كل آية',
    HideMode.firstHalf: 'إخفاء النصف الأول من كل آية',
    HideMode.keepFirstWord: 'إظهار أول كلمة بس',
  };

  static const _modeHelp = {
    HideMode.wholeAyah: 'كل الآية مخفية، وتضغط على الكلمة أو على زرار "اظهر" لما تحب.',
    HideMode.percent: 'كلمات عشوائية مخفية بالنسبة اللي تختارها. وتقدر تخلّطها من جديد.',
    HideMode.lastHalf: 'بتشوف أول الآية وتكمّل الباقي من حفظك.',
    HideMode.firstHalf: 'بتشوف آخر الآية وتفتكر بدايتها.',
    HideMode.keepFirstWord: 'أول كلمة بس ظاهرة كتلميح، والباقي مخفي.',
  };

  void _start() {
    final q = _quran;
    if (q == null) return;
    if (_from > _to) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('الآية الأولى لازم تكون قبل الآية الأخيرة.')),
      );
      return;
    }
    final ayahs = [
      for (final a in q.ayahs)
        if (a.surahNumber == _surah && a.numberInSurah >= _from && a.numberInSurah <= _to) a,
    ];
    if (ayahs.isEmpty) return;
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => MemorizationPracticeScreen(
          ayahs: ayahs,
          config: MemorizationConfig(
            mode: _mode,
            percent: _percent,
            reciter: _reciter,
            perAyah: _perAyah,
            rounds: _rounds,
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final q = _quran;
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        appBar: AppBar(
 actions: [ const HelpButton(helpKey: 'memorization') ],
title: const Text('وضع الحفظ'), centerTitle: true),
        body: q == null
            ? const Center(child: CircularProgressIndicator())
            : ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  Text('1) اختار المقطع', style: Theme.of(context).textTheme.titleMedium),
                  const SizedBox(height: 8),
                  DropdownButtonFormField<int>(
                    initialValue: _surah,
                    isExpanded: true,
                    decoration: const InputDecoration(labelText: 'السورة', border: OutlineInputBorder(), isDense: true),
                    items: [
                      for (final Surah s in q.surahs)
                        DropdownMenuItem(value: s.number, child: Text('${s.number} • ${s.name}')),
                    ],
                    onChanged: (v) {
                      if (v == null) return;
                      setState(() {
                        _surah = v;
                        _from = 1;
                        _to = _count(v, q);
                      });
                    },
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(
                        child: DropdownButtonFormField<int>(
                          key: ValueKey('from$_surah'),
                          initialValue: _from,
                          isExpanded: true,
                          decoration: const InputDecoration(labelText: 'من آية', border: OutlineInputBorder(), isDense: true),
                          items: [for (var i = 1; i <= _count(_surah, q); i++) DropdownMenuItem(value: i, child: Text('$i'))],
                          onChanged: (v) => setState(() {
                            _from = v ?? 1;
                            if (_to < _from) _to = _from;
                          }),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: DropdownButtonFormField<int>(
                          key: ValueKey('to$_surah$_to'),
                          initialValue: _to,
                          isExpanded: true,
                          decoration: const InputDecoration(labelText: 'إلى آية', border: OutlineInputBorder(), isDense: true),
                          items: [for (var i = 1; i <= _count(_surah, q); i++) DropdownMenuItem(value: i, child: Text('$i'))],
                          onChanged: (v) => setState(() {
                            _to = v ?? _to;
                            if (_from > _to) _from = _to;
                          }),
                        ),
                      ),
                    ],
                  ),
                  const Divider(height: 28),
                  Text('2) طريقة الإخفاء', style: Theme.of(context).textTheme.titleMedium),
                  const SizedBox(height: 8),
                  DropdownButtonFormField<HideMode>(
                    initialValue: _mode,
                    isExpanded: true,
                    decoration: const InputDecoration(border: OutlineInputBorder(), isDense: true),
                    items: [for (final m in HideMode.values) DropdownMenuItem(value: m, child: Text(_modeNames[m]!))],
                    onChanged: (v) => setState(() => _mode = v ?? _mode),
                  ),
                  Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Text(_modeHelp[_mode]!, style: Theme.of(context).textTheme.bodySmall),
                  ),
                  if (_mode == HideMode.percent) ...[
                    const SizedBox(height: 8),
                    SegmentedButton<int>(
                      showSelectedIcon: false,
                      segments: const [
                        ButtonSegment(value: 25, label: Text('25%')),
                        ButtonSegment(value: 50, label: Text('50%')),
                        ButtonSegment(value: 75, label: Text('75%')),
                      ],
                      selected: {_percent},
                      onSelectionChanged: (s) => setState(() => _percent = s.first),
                    ),
                  ],
                  const Divider(height: 28),
                  Text('3) الصوت', style: Theme.of(context).textTheme.titleMedium),
                  const SizedBox(height: 8),
                  DropdownButtonFormField<String>(
                    initialValue: _reciter,
                    isExpanded: true,
                    decoration: const InputDecoration(labelText: 'القارئ', border: OutlineInputBorder(), isDense: true),
                    items: [
                      for (final e in quranReciters.entries) DropdownMenuItem(value: e.value, child: Text(e.key)),
                    ],
                    onChanged: (v) => setState(() => _reciter = v ?? _reciter),
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(
                        child: DropdownButtonFormField<int>(
                          initialValue: _perAyah,
                          isExpanded: true,
                          decoration: const InputDecoration(labelText: 'تكرار كل آية', border: OutlineInputBorder(), isDense: true),
                          items: [for (final n in const [1, 2, 3, 5, 7, 10]) DropdownMenuItem(value: n, child: Text('$n مرات'))],
                          onChanged: (v) => setState(() => _perAyah = v ?? _perAyah),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: DropdownButtonFormField<int>(
                          initialValue: _rounds,
                          isExpanded: true,
                          decoration: const InputDecoration(labelText: 'تكرار المقطع كله', border: OutlineInputBorder(), isDense: true),
                          items: [for (final n in const [1, 2, 3, 5]) DropdownMenuItem(value: n, child: Text('$n مرات'))],
                          onChanged: (v) => setState(() => _rounds = v ?? _rounds),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'الصوت بيشتغل من التلاوات المحمّلة لو موجودة، وإلا من النت. كل آية بتتكرر العدد اللي اخترته ثم اللي بعدها.',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                  const SizedBox(height: 20),
                  FilledButton.icon(
                    onPressed: _start,
                    icon: const Icon(Icons.play_arrow),
                    label: const Text('ابدأ الحفظ'),
                  ),
                ],
              ),
      ),
    );
  }
}

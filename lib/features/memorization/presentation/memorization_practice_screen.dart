import 'package:rafiq/core/help/help_button.dart';
import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:just_audio/just_audio.dart';
import 'package:rafiq/features/audio/domain/quran_audio_url_builder.dart';
import 'package:rafiq/features/audio/domain/quran_reciters.dart';
import 'package:rafiq/features/downloads/data/download_manager.dart';
import 'package:rafiq/features/quran/domain/entities/quran_entities.dart';
import 'package:rafiq/features/surah_audio/domain/surah_audio_service.dart';

enum HideMode { wholeAyah, percent, lastHalf, firstHalf, keepFirstWord }

class MemorizationConfig {
  const MemorizationConfig({
    required this.mode,
    required this.percent,
    required this.reciter,
    required this.perAyah,
    required this.rounds,
  });
  final HideMode mode;
  final int percent;
  final String reciter;
  final int perAyah;
  final int rounds;
}

class MemorizationPracticeScreen extends StatefulWidget {
  const MemorizationPracticeScreen({super.key, required this.ayahs, required this.config});
  final List<QuranAyah> ayahs;
  final MemorizationConfig config;

  @override
  State<MemorizationPracticeScreen> createState() => _MemorizationPracticeScreenState();
}

class _MemorizationPracticeScreenState extends State<MemorizationPracticeScreen> {
  static final _letter = RegExp('[\u0621-\u064A]');
  static const _bitrateOrder = [128, 64, 48, 40, 32, 192];

  final _player = AudioPlayer();
  final Map<String, int> _bitrate = Map<String, int>.of(reciterBitrates);

  /// الكلمات اللي المفروض تتخبّى حسب الطريقة (لكل آية: أرقام الكلمات).
  final Map<int, Set<int>> _planned = {};

  /// الكلمات المخفية دلوقتي.
  final Map<int, Set<int>> _hidden = {};

  int _seed = 1;
  int _gen = 0; // بيتغير كل ما التشغيل يتوقف أو يبدأ من جديد
  int? _playing; // رقم الآية اللي بتشتغل (عالمي)
  int _rep = 0;
  int _round = 0;
  bool _busy = false;
  String? _error;

  List<String> _words(QuranAyah a) => a.text.split(' ');

  @override
  void initState() {
    super.initState();
    _plan();
  }

  @override
  void dispose() {
    _gen++;
    _player.dispose();
    super.dispose();
  }

  void _plan() {
    _planned.clear();
    _hidden.clear();
    for (final a in widget.ayahs) {
      final words = _words(a);
      final idx = [for (var i = 0; i < words.length; i++) if (_letter.hasMatch(words[i])) i];
      final hide = <int>{};
      switch (widget.config.mode) {
        case HideMode.wholeAyah:
          hide.addAll(idx);
        case HideMode.percent:
          final k = (idx.length * widget.config.percent / 100).ceil();
          final shuffled = [...idx]..shuffle(Random(a.number * 31 + _seed));
          hide.addAll(shuffled.take(k));
        case HideMode.lastHalf:
          hide.addAll(idx.skip((idx.length / 2).ceil()));
        case HideMode.firstHalf:
          hide.addAll(idx.take((idx.length / 2).floor()));
        case HideMode.keepFirstWord:
          hide.addAll(idx.skip(1));
      }
      _planned[a.number] = hide;
      _hidden[a.number] = {...hide};
    }
  }

  void _toggleWord(int g, int i) {
    final planned = _planned[g] ?? const <int>{};
    if (!planned.contains(i)) return;
    setState(() {
      final h = _hidden[g]!;
      if (!h.remove(i)) h.add(i);
    });
  }

  void _toggleAyah(int g) {
    setState(() {
      final h = _hidden[g]!;
      if (h.isEmpty) {
        h.addAll(_planned[g]!);
      } else {
        h.clear();
      }
    });
  }

  void _revealAll() => setState(() {
        for (final h in _hidden.values) {
          h.clear();
        }
      });

  void _hideAll() => setState(() {
        for (final e in _planned.entries) {
          _hidden[e.key] = {...e.value};
        }
      });

  void _reshuffle() => setState(() {
        _seed++;
        _plan();
      });

  // ------------------------------------------------------------------ audio

  Completer<void>? _wait;

  Future<void> _stop() async {
    _gen++;
    final w = _wait;
    if (w != null && !w.isCompleted) w.complete();
    await _player.pause();
    if (mounted) {
      setState(() {
        _playing = null;
        _busy = false;
      });
    }
  }

  Future<void> _setSource(int global) async {
    final reciter = widget.config.reciter;
    final local = await DownloadManager.instance.localAyahPath(reciter, global);
    if (local != null) {
      try {
        await _player.setFilePath(local);
        return;
      } catch (_) {}
    }
    final first = _bitrate[reciter] ?? 128;
    Object? last;
    for (final b in [first, ..._bitrateOrder.where((x) => x != first)]) {
      try {
        await _player.setUrl(QuranAudioUrlBuilder.ayah(globalAyahNumber: global, edition: reciter, bitrate: b));
        _bitrate[reciter] = b;
        return;
      } catch (e) {
        last = e;
      }
    }
    throw last ?? StateError('audio');
  }

  /// يشغّل الآية المحمّلة ويستنى لحد ما تخلص (أو لحد ما حد يوقفها).
  /// ما بنعتمدش على إن play() ترجع وقت النهاية، بنستنى حالة "completed".
  Future<void> _playToEnd(int my) async {
    final done = Completer<void>();
    _wait = done;
    final sub = _player.processingStateStream.listen((state) {
      if (state == ProcessingState.completed && _player.playing && !done.isCompleted) {
        done.complete();
      }
    });
    try {
      unawaited(_player.play());
      await done.future;
    } finally {
      await sub.cancel();
      if (identical(_wait, done)) _wait = null;
    }
    // نرجّع playing=false عشان الآية اللي بعدها تبدأ نضيفة.
    if (my == _gen) await _player.pause();
  }

  /// يشغّل [list] بالترتيب، كل آية [perAyah] مرات، والمقطع [rounds] مرات.
  Future<void> _playSequence(List<QuranAyah> list, int rounds) async {
    final my = ++_gen;
    final old = _wait;
    if (old != null && !old.isCompleted) old.complete();
    SurahAudioService.handler?.pause();
    stopMiniPlayerSignal.value++;
    await _player.pause();
    if (!mounted) return;
    setState(() {
      _error = null;
      _busy = true;
    });
    try {
      for (var r = 0; r < rounds; r++) {
        for (final a in list) {
          for (var k = 0; k < widget.config.perAyah; k++) {
            if (my != _gen || !mounted) return;
            setState(() {
              _playing = a.number;
              _rep = k + 1;
              _round = r + 1;
            });
            await _setSource(a.number);
            if (my != _gen) return;
            await _playToEnd(my); // بتستنى الآية تخلص فعلًا
            if (my != _gen) return;
          }
        }
      }
    } catch (_) {
      if (mounted && my == _gen) {
        setState(() => _error = 'تعذر تشغيل التلاوة. تحقق من الاتصال أو نزّل التلاوة من التحميلات.');
      }
    } finally {
      if (mounted && my == _gen) {
        setState(() {
          _playing = null;
          _busy = false;
        });
      }
    }
  }

  // --------------------------------------------------------------------- UI

  Widget _ayahCard(QuranAyah a) {
    final words = _words(a);
    final hidden = _hidden[a.number] ?? const <int>{};
    final planned = _planned[a.number] ?? const <int>{};
    final scheme = Theme.of(context).colorScheme;
    final isPlaying = _playing == a.number;
    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: isPlaying ? scheme.primary : Colors.transparent, width: 2),
      ),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Text('${a.surahName} • الآية ${a.numberInSurah}', style: Theme.of(context).textTheme.bodySmall),
                const Spacer(),
                IconButton(
                  tooltip: isPlaying ? 'إيقاف' : 'شغّل الآية',
                  icon: Icon(isPlaying ? Icons.stop_circle_outlined : Icons.play_circle_outline),
                  onPressed: isPlaying ? _stop : () => _playSequence([a], 1),
                ),
                TextButton(
                  onPressed: planned.isEmpty ? null : () => _toggleAyah(a.number),
                  child: Text(hidden.isEmpty ? 'اخفي' : 'اظهر'),
                ),
              ],
            ),
            Wrap(
              textDirection: TextDirection.rtl,
              spacing: 6,
              runSpacing: 6,
              children: [
                for (var i = 0; i < words.length; i++)
                  GestureDetector(
                    onTap: () => _toggleWord(a.number, i),
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 2),
                      decoration: hidden.contains(i)
                          ? BoxDecoration(
                              color: scheme.surfaceContainerHighest,
                              borderRadius: BorderRadius.circular(6),
                            )
                          : null,
                      child: Text(
                        words[i],
                        textDirection: TextDirection.rtl,
                        style: TextStyle(
                          fontSize: 24,
                          height: 1.9,
                          color: hidden.contains(i) ? Colors.transparent : scheme.onSurface,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final cfg = widget.config;
    final reciterName = quranReciters.entries.firstWhere((e) => e.value == cfg.reciter, orElse: () => const MapEntry('', '')).key;
    final first = widget.ayahs.first;
    final last = widget.ayahs.last;
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        appBar: AppBar(
 actions: [ const HelpButton(helpKey: 'memorization_practice') ],

          title: Text('${first.surahName} ${first.numberInSurah} - ${last.numberInSurah}'),
          centerTitle: true,
        ),
        body: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
              child: Wrap(
                spacing: 8,
                runSpacing: 4,
                alignment: WrapAlignment.center,
                children: [
                  OutlinedButton.icon(onPressed: _revealAll, icon: const Icon(Icons.visibility_outlined), label: const Text('اظهر الكل')),
                  OutlinedButton.icon(onPressed: _hideAll, icon: const Icon(Icons.visibility_off_outlined), label: const Text('اخفي الكل')),
                  if (cfg.mode == HideMode.percent)
                    OutlinedButton.icon(onPressed: _reshuffle, icon: const Icon(Icons.shuffle), label: const Text('خلّط تاني')),
                ],
              ),
            ),
            if (_error != null)
              Padding(padding: const EdgeInsets.all(8), child: Text(_error!, textAlign: TextAlign.center)),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.all(12),
                children: [for (final a in widget.ayahs) _ayahCard(a)],
              ),
            ),
            Material(
              elevation: 8,
              child: SafeArea(
                top: false,
                child: Padding(
                  padding: const EdgeInsets.all(10),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          _playing == null
                              ? 'القارئ: $reciterName • كل آية ${cfg.perAyah} مرات${cfg.rounds > 1 ? ' • المقطع ${cfg.rounds} مرات' : ''}'
                              : 'بيشتغل: الآية ${widget.ayahs.firstWhere((x) => x.number == _playing).numberInSurah} • التكرار $_rep من ${cfg.perAyah}${cfg.rounds > 1 ? ' • الدورة $_round من ${cfg.rounds}' : ''}',
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      ),
                      FilledButton.icon(
                        onPressed: _busy ? _stop : () => _playSequence(widget.ayahs, cfg.rounds),
                        icon: Icon(_busy ? Icons.stop : Icons.play_arrow),
                        label: Text(_busy ? 'إيقاف' : 'شغّل المقطع'),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

import 'dart:async';
import 'package:flutter/material.dart';
import 'package:just_audio/just_audio.dart';
import 'package:rafiq/features/audio/domain/quran_audio_url_builder.dart';
import 'package:rafiq/features/audio/domain/quran_reciters.dart';
import 'package:rafiq/features/downloads/data/download_manager.dart';
import 'package:rafiq/features/surah_audio/domain/surah_audio_service.dart';

class QuranMiniPlayer extends StatefulWidget {
  const QuranMiniPlayer({super.key, required this.startGlobalAyah, required this.onAyahChanged});
  final int startGlobalAyah;
  final ValueChanged<int> onAyahChanged;
  @override
  State<QuranMiniPlayer> createState() => QuranMiniPlayerState();
}

class QuranMiniPlayerState extends State<QuranMiniPlayer> {
  static const _surahCounts = [7,286,200,176,120,165,206,75,129,109,123,111,43,52,99,128,111,110,98,135,112,78,118,64,77,227,93,88,69,60,34,30,73,54,45,83,182,88,75,85,54,53,89,59,37,35,38,29,18,45,60,49,62,55,78,96,29,22,24,13,14,11,11,18,12,12,30,52,52,44,28,28,20,56,40,31,50,40,46,42,29,19,36,25,22,17,19,26,30,20,15,21,11,8,8,19,5,8,8,11,11,8,3,9,5,4,7,3,6,3,5,4,5,6];
  static const _reciters = quranReciters;
  final _player = AudioPlayer();
  StreamSubscription<PlayerState>? _stateSub;
  ProcessingState? _lastProcessing;
  int _current = 1;
  int _rangeStart = 1, _rangeEnd = 1, _repeatTotal = 1, _repeatDone = 0;
  String _reciter = 'ar.alafasy';
  double _speed = 1;
  bool _rangeEnabled = false, _loading = false, _hasStarted = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _current = widget.startGlobalAyah.clamp(1, 6236).toInt();
    stopMiniPlayerSignal.addListener(_onSurahPlayerStarted);
    _rangeStart = _rangeEnd = _current;
    _stateSub = _player.playerStateStream.listen((state) {
      // React only to the moment playback completes, not to every later event
      // (pause() after completion emits "completed" again).
      if (state.processingState == ProcessingState.completed &&
          _lastProcessing != ProcessingState.completed) {
        _advance();
      }
      _lastProcessing = state.processingState;
      if (mounted) setState(() {});
    });
  }
  @override
  void didUpdateWidget(covariant QuranMiniPlayer oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!_hasStarted && oldWidget.startGlobalAyah != widget.startGlobalAyah) {
      _current = widget.startGlobalAyah.clamp(1, 6236).toInt();
      _rangeStart = _rangeEnd = _current;
    }
  }
  /// Selects an ayah from the Mushaf or the jump dialog without starting playback.
  void selectAyah(int global) {
    if (global < 1 || global > 6236 || !mounted) return;
    _player.pause();
    setState(() {
      _current = global;
      _rangeStart = _rangeEnd = global;
      _rangeEnabled = false;
      _repeatDone = 0;
      _hasStarted = false;
    });
    widget.onAyahChanged(global);
  }

  /// Used for taps in the Mushaf: never interrupts audio that is playing.
  void selectAyahIfIdle(int global) {
    if (_player.playing || _loading) return;
    selectAyah(global);
  }

  Future<void> _chooseAyah() async {
    final result = await showDialog<int>(
      context: context,
      builder: (_) => _AyahJumpDialog(initialGlobal: _current),
    );
    if (!mounted || result == null) return;
    selectAyah(result);
    await _playAyah(result);
  }

  void _onSurahPlayerStarted() { _player.pause(); }

  @override
  void dispose() { stopMiniPlayerSignal.removeListener(_onSurahPlayerStarted); _stateSub?.cancel(); _player.dispose(); super.dispose(); }

  Future<void> _playAyah(int global) async {
    if (global < 1 || global > 6236) return;
    SurahAudioService.handler?.pause();
    setState(() { _loading = true; _error = null; _current = global; _hasStarted = true; });
    try {
      await _setAyahUrl(global);
      await _player.setSpeed(_speed);
      unawaited(_player.play());
      widget.onAyahChanged(global);
    } catch (e) { if (mounted) setState(() => _error = 'تعذر تشغيل التلاوة. تحقق من الاتصال أو اختر قارئًا آخر.'); }
    finally { if (mounted) setState(() => _loading = false); }
  }
  // Not every reciter has every bitrate on the server (checked: Abdul Basit
  // only has 64 and lower, Minshawi and Ayyoub only 128). Try the best known
  // first, then the others, and remember the one that worked.
  static const _bitrateOrder = [128, 64, 48, 40, 32, 192];
  final Map<String, int> _workingBitrate = Map<String, int>.of(reciterBitrates);

  Future<void> _setAyahUrl(int global) async {
    // Downloaded ayah: play the local file (works without internet).
    final local = await DownloadManager.instance.localAyahPath(_reciter, global);
    if (local != null) {
      try {
        await _player.setFilePath(local);
        return;
      } catch (_) {}
    }
    final first = _workingBitrate[_reciter] ?? 128;
    final order = [first, ..._bitrateOrder.where((b) => b != first)];
    Object? lastError;
    for (final bitrate in order) {
      try {
        await _player.setUrl(QuranAudioUrlBuilder.ayah(globalAyahNumber: global, edition: _reciter, bitrate: bitrate));
        _workingBitrate[_reciter] = bitrate;
        return;
      } catch (e) {
        lastError = e;
      }
    }
    throw lastError ?? StateError('audio');
  }

  void _advance() {
    if (_rangeEnabled && _current >= _rangeEnd) {
      if (_repeatDone + 1 < _repeatTotal) { _repeatDone++; _playAyah(_rangeStart); }
      else {
        _repeatDone = 0;
        _player.pause();
        if (mounted) setState(() => _rangeEnabled = false);
      }
      return;
    }
    if (_current < 6236) _playAyah(_current + 1);
  }
  Future<void> _repeatCurrentAyah() async {
    final total = await showDialog<int>(
      context: context,
      barrierDismissible: true,
      builder: (_) => const _RepeatAyahDialog(),
    );
    if (!mounted || total == null) return;
    setState(() {
      _rangeStart = _current;
      _rangeEnd = _current;
      _repeatTotal = total;
      _repeatDone = 0;
      _rangeEnabled = true;
    });
    await _playAyah(_current);
  }

  Future<void> _configureRepeat() async {
    final result = await showDialog<List<int>>(
      context: context,
      barrierDismissible: true,
      builder: (_) => _RepeatRangeDialog(
        initialStart: _rangeStart,
        initialEnd: _rangeEnd,
        initialCount: _repeatTotal,
      ),
    );
    if (!mounted || result == null) return;
    setState(() {
      _rangeStart = result[0];
      _rangeEnd = result[1];
      _repeatTotal = result[2];
      _repeatDone = 0;
      _rangeEnabled = true;
    });
    await _playAyah(result[0]);
  }

  @override
  Widget build(BuildContext context) => Material(
    color: Theme.of(context).colorScheme.surfaceContainer,
    child: Padding(padding: const EdgeInsets.fromLTRB(10, 6, 10, 4), child: Column(mainAxisSize: MainAxisSize.min, children: [
      Row(children: [
        const Icon(Icons.headphones), const SizedBox(width: 8),
        Expanded(child: DropdownButtonHideUnderline(child: DropdownButton<String>(isExpanded: true, value: _reciters.containsValue(_reciter) ? _reciter : 'ar.alafasy', items: _reciters.entries.map((e) => DropdownMenuItem(value: e.value, child: Text(e.key))).toList(), onChanged: (v) { if (v != null) { setState(() => _reciter=v); if (_player.playing) _playAyah(_current); } }))),
        IconButton(tooltip: 'اختيار السورة والآية', onPressed: _chooseAyah, icon: const Icon(Icons.menu_book)),
        Text('$_current / 6236', style: const TextStyle(fontSize: 12)),
      ]),
      Row(children: [
        IconButton(tooltip: 'الآية السابقة', onPressed: _current>1 ? () => _playAyah(_current-1) : null, icon: const Icon(Icons.skip_previous)),
        IconButton.filled(tooltip: _player.playing ? 'إيقاف مؤقت' : 'تشغيل', onPressed: _loading ? null : () => _player.playing ? _player.pause() : _playAyah(_current), icon: Icon(_loading ? Icons.hourglass_top : (_player.playing ? Icons.pause : Icons.play_arrow))),
        IconButton(tooltip: 'الآية التالية', onPressed: _current<6236 ? () => _playAyah(_current+1) : null, icon: const Icon(Icons.skip_next)),
        IconButton(tooltip: 'تكرار الآية الحالية', onPressed: _repeatCurrentAyah, icon: const Icon(Icons.repeat_one)),
        IconButton(tooltip: 'تكرار نطاق', onPressed: _configureRepeat, icon: Icon(Icons.repeat, color: _rangeEnabled ? Theme.of(context).colorScheme.primary : null)),
        const Spacer(),
        DropdownButton<double>(value: _speed, underline: const SizedBox.shrink(), items: [0.75,1.0,1.25,1.5,2.0].map((v)=>DropdownMenuItem(value:v,child:Text('${v}x'))).toList(), onChanged: (v) { if (v != null) { setState(()=>_speed=v); _player.setSpeed(v); } }),
      ]),
      if (_rangeEnabled) Align(alignment: Alignment.centerRight, child: Text('التكرار: $_rangeStart – $_rangeEnd • $_repeatDone/$_repeatTotal', style: Theme.of(context).textTheme.labelSmall)),
      if (_error != null) Align(alignment: Alignment.centerRight, child: Text(_error!, style: TextStyle(color: Theme.of(context).colorScheme.error, fontSize: 11))),
    ])),
  );
}



class _AyahJumpDialog extends StatefulWidget {
  const _AyahJumpDialog({required this.initialGlobal});
  final int initialGlobal;
  @override
  State<_AyahJumpDialog> createState() => _AyahJumpDialogState();
}

class _AyahJumpDialogState extends State<_AyahJumpDialog> {
  static const counts = [7,286,200,176,120,165,206,75,129,109,123,111,43,52,99,128,111,110,98,135,112,78,118,64,77,227,93,88,69,60,34,30,73,54,45,83,182,88,75,85,54,53,89,59,37,35,38,29,18,45,60,49,62,55,78,96,29,22,24,13,14,11,11,18,12,12,30,52,52,44,28,28,20,56,40,31,50,40,46,42,29,19,36,25,22,17,19,26,30,20,15,21,11,8,8,19,5,8,8,11,11,8,3,9,5,4,7,3,6,3,5,4,5,6];
  static const names = ['الفاتحة','البقرة','آل عمران','النساء','المائدة','الأنعام','الأعراف','الأنفال','التوبة','يونس','هود','يوسف','الرعد','إبراهيم','الحجر','النحل','الإسراء','الكهف','مريم','طه','الأنبياء','الحج','المؤمنون','النور','الفرقان','الشعراء','النمل','القصص','العنكبوت','الروم','لقمان','السجدة','الأحزاب','سبأ','فاطر','يس','الصافات','ص','الزمر','غافر','فصلت','الشورى','الزخرف','الدخان','الجاثية','الأحقاف','محمد','الفتح','الحجرات','ق','الذاريات','الطور','النجم','القمر','الرحمن','الواقعة','الحديد','المجادلة','الحشر','الممتحنة','الصف','الجمعة','المنافقون','التغابن','الطلاق','التحريم','الملك','القلم','الحاقة','المعارج','نوح','الجن','المزمل','المدثر','القيامة','الإنسان','المرسلات','النبأ','النازعات','عبس','التكوير','الانفطار','المطففين','الانشقاق','البروج','الطارق','الأعلى','الغاشية','الفجر','البلد','الشمس','الليل','الضحى','الشرح','التين','العلق','القدر','البينة','الزلزلة','العاديات','القارعة','التكاثر','العصر','الهمزة','الفيل','قريش','الماعون','الكوثر','الكافرون','النصر','المسد','الإخلاص','الفلق','الناس'];
  late int surah, ayah;
  @override
  void initState() {
    super.initState();
    var n = widget.initialGlobal;
    surah = 1;
    while (surah < 114 && n > counts[surah-1]) { n -= counts[surah-1]; surah++; }
    ayah = n.clamp(1, counts[surah-1]).toInt();
  }
  int get global { var n=ayah; for(var i=0;i<surah-1;i++) { n += counts[i]; } return n; }
  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('الانتقال إلى سورة وآية'),
    content: Column(mainAxisSize: MainAxisSize.min, children: [
      DropdownButtonFormField<int>(
        initialValue: surah, isExpanded: true, decoration: const InputDecoration(labelText: 'السورة'),
        items: List.generate(114,(i)=>DropdownMenuItem(value:i+1,child:Text('${i+1}. ${names[i]}'))),
        onChanged: (v) { if(v!=null) setState(() { surah=v; ayah=1; }); },
      ),
      const SizedBox(height: 12),
      DropdownButtonFormField<int>(
        initialValue: ayah, isExpanded: true, decoration: const InputDecoration(labelText: 'الآية'),
        items: List.generate(counts[surah-1],(i)=>DropdownMenuItem(value:i+1,child:Text('الآية ${i+1}'))),
        onChanged: (v) { if(v!=null) setState(()=>ayah=v); },
      ),
    ]),
    actions: [
      TextButton(onPressed: ()=>Navigator.pop(context),child: const Text('إلغاء')),
      FilledButton(onPressed: ()=>Navigator.pop(context,global),child: const Text('انتقال وتشغيل')),
    ],
  );
}

class _RepeatAyahDialog extends StatefulWidget {
  const _RepeatAyahDialog();

  @override
  State<_RepeatAyahDialog> createState() => _RepeatAyahDialogState();
}

class _RepeatAyahDialogState extends State<_RepeatAyahDialog> {
  late final TextEditingController _countController;

  @override
  void initState() {
    super.initState();
    _countController = TextEditingController(text: '5');
  }

  @override
  void dispose() {
    _countController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: const Text('تكرار الآية الحالية'),
        content: TextField(
          controller: _countController,
          autofocus: true,
          keyboardType: TextInputType.number,
          decoration: const InputDecoration(labelText: 'عدد مرات التكرار'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('إلغاء'),
          ),
          FilledButton(
            onPressed: () {
              final value = int.tryParse(_countController.text);
              if (value != null && value >= 1 && value <= 100) {
                Navigator.pop(context, value);
              }
            },
            child: const Text('بدء التكرار'),
          ),
        ],
      );
}

class _RepeatRangeDialog extends StatefulWidget {
  const _RepeatRangeDialog({
    required this.initialStart,
    required this.initialEnd,
    required this.initialCount,
  });

  final int initialStart;
  final int initialEnd;
  final int initialCount;

  @override
  State<_RepeatRangeDialog> createState() => _RepeatRangeDialogState();
}

class _RepeatRangeDialogState extends State<_RepeatRangeDialog> {
  static const _surahCounts = [
    7, 286, 200, 176, 120, 165, 206, 75, 129, 109, 123, 111, 43, 52, 99,
    128, 111, 110, 98, 135, 112, 78, 118, 64, 77, 227, 93, 88, 69, 60,
    34, 30, 73, 54, 45, 83, 182, 88, 75, 85, 54, 53, 89, 59, 37, 35,
    38, 29, 18, 45, 60, 49, 62, 55, 78, 96, 29, 22, 24, 13, 14, 11,
    11, 18, 12, 12, 30, 52, 52, 44, 28, 28, 20, 56, 40, 31, 50, 40,
    46, 42, 29, 19, 36, 25, 22, 17, 19, 26, 30, 20, 15, 21, 11, 8,
    8, 19, 5, 8, 8, 11, 11, 8, 3, 9, 5, 4, 7, 3, 6, 3, 5, 4, 5, 6,
  ];

  late final TextEditingController _fromController;
  late final TextEditingController _toController;
  late final TextEditingController _countController;

  @override
  void initState() {
    super.initState();
    final from = _surahAyah(widget.initialStart);
    final to = _surahAyah(widget.initialEnd);
    _fromController = TextEditingController(text: '${from.$1}:${from.$2}');
    _toController = TextEditingController(text: '${to.$1}:${to.$2}');
    _countController = TextEditingController(text: '${widget.initialCount}');
  }

  static (int, int) _surahAyah(int global) {
    var remaining = global;
    for (var i = 0; i < _surahCounts.length; i++) {
      if (remaining <= _surahCounts[i]) return (i + 1, remaining);
      remaining -= _surahCounts[i];
    }
    return (114, 6);
  }

  static int? _globalFromInput(String value) {
    final match = RegExp(r'^\s*(\d{1,3})\s*[:：]\s*(\d{1,3})\s*$')
        .firstMatch(value);
    if (match == null) return null;
    final surah = int.parse(match.group(1)!);
    final ayah = int.parse(match.group(2)!);
    if (surah < 1 ||
        surah > 114 ||
        ayah < 1 ||
        ayah > _surahCounts[surah - 1]) {
      return null;
    }
    var global = ayah;
    for (var i = 0; i < surah - 1; i++) {
      global += _surahCounts[i];
    }
    return global;
  }

  @override
  void dispose() {
    _fromController.dispose();
    _toController.dispose();
    _countController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: const Text('تكرار نطاق الآيات'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: _fromController,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(
                labelText: 'من (رقم السورة:رقم الآية) مثال 2:10',
              ),
            ),
            TextField(
              controller: _toController,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(
                labelText: 'إلى (رقم السورة:رقم الآية) مثال 2:20',
              ),
            ),
            TextField(
              controller: _countController,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(labelText: 'عدد مرات التكرار'),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('إلغاء'),
          ),
          FilledButton(
            onPressed: () {
              final from = _globalFromInput(_fromController.text);
              final to = _globalFromInput(_toController.text);
              final count = int.tryParse(_countController.text);
              if (from == null ||
                  to == null ||
                  count == null ||
                  to < from ||
                  count < 1 ||
                  count > 100) {
                return;
              }
              Navigator.pop(context, [from, to, count]);
            },
            child: const Text('حفظ'),
          ),
        ],
      );
}

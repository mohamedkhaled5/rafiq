import 'package:rafiq/core/help/help_button.dart';
import 'package:audio_service/audio_service.dart';
import 'package:flutter/material.dart';
import 'package:rafiq/features/downloads/data/download_manager.dart';
import 'package:rafiq/features/quran/data/offline_quran_data.dart';
import 'package:rafiq/features/surah_audio/data/surah_reciters.dart';
import 'package:rafiq/features/surah_audio/domain/surah_audio_service.dart';

/// Whole-surah player: any reciter, any surah. Keeps playing in the background
/// (notification with controls) while the user uses the rest of the app.
class SurahPlayerScreen extends StatefulWidget {
  const SurahPlayerScreen({super.key});
  @override
  State<SurahPlayerScreen> createState() => _SurahPlayerScreenState();
}

class _SurahPlayerScreenState extends State<SurahPlayerScreen> {
  final _dm = DownloadManager.instance;
  String _reciter = 'ar.alafasy';
  Map<int, String> _names = const {};
  List<String> _downloadedReciters = const [];

  SurahAudioHandler? get _h => SurahAudioService.handler;

  @override
  void initState() {
    super.initState();
    OfflineQuranData.load().then((d) {
      if (mounted) setState(() => _names = {for (final s in d.surahs) s.number: s.name});
    }).catchError((_) {});
    _loadDownloaded();
  }

  Future<void> _loadDownloaded() async {
    final list = await _dm.recitersWithSurahFiles();
    for (final r in list) {
      await _dm.refreshSurahFiles(r);
    }
    if (mounted) setState(() => _downloadedReciters = list);
  }

  String _name(int s) => _names[s] ?? 'سورة $s';

  Future<void> _pickReciter() async {
    final id = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => const _ReciterPicker(),
    );
    if (id != null && mounted) setState(() => _reciter = id);
  }

  Future<void> _playOnline(int surah) async {
    final h = _h;
    if (h == null) return;
    final tracks = [
      for (var s = surah; s <= 114; s++) SurahTrack(reciter: _reciter, surah: s, surahName: _name(s)),
    ];
    await h.playQueue(tracks, 0);
  }

  Future<void> _playDownloaded(String reciter, List<int> surahs, int index) async {
    final h = _h;
    if (h == null) return;
    await h.playQueue([for (final s in surahs) SurahTrack(reciter: reciter, surah: s, surahName: _name(s))], index);
  }

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 2,
      child: Scaffold(
        appBar: AppBar(
 actions: [ const HelpButton(helpKey: 'surah_player') ],

          title: const Text('تلاوة السور كاملة'),
          bottom: const TabBar(tabs: [Tab(text: 'استماع'), Tab(text: 'المحمّل')]),
        ),
        body: _h == null
            ? Padding(
                padding: const EdgeInsets.all(24),
                child: Text(
                  'خدمة التشغيل في الخلفية غير مفعّلة. لازم تتعدل إعدادات الأندرويد (AndroidManifest و MainActivity) زي ما اتقال، وبعدها أعد تشغيل التطبيق.\n${SurahAudioService.initError ?? ''}',
                  textDirection: TextDirection.rtl,
                ),
              )
            : Column(
                children: [
                  _nowPlaying(),
                  Expanded(child: TabBarView(children: [_onlineTab(), _downloadedTab()])),
                ],
              ),
      ),
    );
  }

  Widget _nowPlaying() {
    final h = _h!;
    return Card(
      margin: const EdgeInsets.all(8),
      child: Padding(
        padding: const EdgeInsets.all(8),
        child: Column(
          children: [
            StreamBuilder<MediaItem?>(
              stream: h.mediaItem,
              builder: (context, snap) {
                final item = snap.data;
                return Text(
                  item == null ? 'اختر قارئًا وسورة' : '${item.title} - ${item.artist ?? ''}',
                  textDirection: TextDirection.rtl,
                  style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                );
              },
            ),
            ValueListenableBuilder<String?>(
              valueListenable: h.error,
              builder: (context, e, _) => e == null ? const SizedBox.shrink() : Text(e, style: const TextStyle(color: Colors.red)),
            ),
            StreamBuilder<Duration?>(
              stream: h.player.durationStream,
              builder: (context, dsnap) {
                final dur = dsnap.data ?? Duration.zero;
                return StreamBuilder<Duration>(
                  stream: h.player.positionStream,
                  builder: (context, psnap) {
                    final pos = psnap.data ?? Duration.zero;
                    final max = dur.inMilliseconds.toDouble();
                    return Row(children: [
                      Text(_fmt(pos), style: const TextStyle(fontSize: 12)),
                      Expanded(
                        child: Slider(
                          value: max <= 0 ? 0 : pos.inMilliseconds.clamp(0, dur.inMilliseconds).toDouble(),
                          max: max <= 0 ? 1 : max,
                          onChanged: max <= 0 ? null : (v) => h.seek(Duration(milliseconds: v.round())),
                        ),
                      ),
                      Text(_fmt(dur), style: const TextStyle(fontSize: 12)),
                    ]);
                  },
                );
              },
            ),
            StreamBuilder<PlaybackState>(
              stream: h.playbackState,
              builder: (context, snap) {
                final st = snap.data;
                final playing = st?.playing ?? false;
                final loading = st?.processingState == AudioProcessingState.loading || st?.processingState == AudioProcessingState.buffering;
                return Directionality(
                  textDirection: TextDirection.ltr,
                  child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    IconButton(onPressed: h.skipToPrevious, icon: const Icon(Icons.skip_previous), tooltip: 'السابقة'),
                    loading
                        ? const Padding(padding: EdgeInsets.all(12), child: SizedBox(width: 28, height: 28, child: CircularProgressIndicator(strokeWidth: 3)))
                        : IconButton.filled(
                            iconSize: 36,
                            onPressed: playing ? h.pause : h.play,
                            icon: Icon(playing ? Icons.pause : Icons.play_arrow),
                          ),
                    IconButton(onPressed: h.skipToNext, icon: const Icon(Icons.skip_next), tooltip: 'التالية'),
                    IconButton(onPressed: h.stop, icon: const Icon(Icons.stop), tooltip: 'إيقاف'),
                  ],
                ));
              },
            ),
            ValueListenableBuilder<SurahRepeat>(
              valueListenable: h.repeatMode,
              builder: (context, mode, _) => SegmentedButton<SurahRepeat>(
                showSelectedIcon: false,
                segments: const [
                  ButtonSegment(value: SurahRepeat.stopAtEnd, label: Text('وقوف عند النهاية', style: TextStyle(fontSize: 12))),
                  ButtonSegment(value: SurahRepeat.loopAll, label: Text('تكرار الكل', style: TextStyle(fontSize: 12))),
                  ButtonSegment(value: SurahRepeat.repeatOne, label: Text('تكرار السورة', style: TextStyle(fontSize: 12))),
                ],
                selected: {mode},
                onSelectionChanged: (s) => h.repeatMode.value = s.first,
              ),
            ),
          ],
        ),
      ),
    );
  }

  String _fmt(Duration d) {
    final h = d.inHours;
    final m = d.inMinutes.remainder(60).toString().padLeft(2, '0');
    final s = d.inSeconds.remainder(60).toString().padLeft(2, '0');
    return h > 0 ? '$h:$m:$s' : '$m:$s';
  }

  Widget _onlineTab() {
    final h = _h!;
    return Column(
      children: [
        ListTile(
          title: Text(surahReciterNames[_reciter] ?? _reciter),
          subtitle: const Text('القارئ (اضغط للتغيير)'),
          trailing: const Icon(Icons.arrow_drop_down),
          onTap: _pickReciter,
        ),
        Expanded(
          child: ValueListenableBuilder<SurahTrack?>(
            valueListenable: h.currentTrack,
            builder: (context, cur, _) => ListView.builder(
              itemCount: 114,
              itemBuilder: (context, i) {
                final s = i + 1;
                final isCur = cur != null && cur.reciter == _reciter && cur.surah == s;
                return ListTile(
                  dense: true,
                  selected: isCur,
                  leading: CircleAvatar(radius: 14, child: Text('$s', style: const TextStyle(fontSize: 11))),
                  title: Text(_name(s)),
                  trailing: isCur ? const Icon(Icons.graphic_eq) : const Icon(Icons.play_arrow),
                  onTap: () => _playOnline(s),
                );
              },
            ),
          ),
        ),
      ],
    );
  }

  Widget _downloadedTab() {
    final h = _h!;
    if (_downloadedReciters.isEmpty) {
      return const Center(
        child: Padding(
          padding: EdgeInsets.all(24),
          child: Text('مفيش سور محمّلة. حمّل من شاشة التحميلات، تبويب "السور كاملة".', textDirection: TextDirection.rtl),
        ),
      );
    }
    return AnimatedBuilder(
      animation: _dm,
      builder: (context, _) => ListView(
        children: [
          for (final r in _downloadedReciters)
            Builder(builder: (context) {
              final files = (_dm.surahFileBytes[r] ?? const <int, int>{}).keys.toList()..sort();
              return ExpansionTile(
                title: Text(surahReciterNames[r] ?? r),
                subtitle: Text('${files.length} سورة'),
                children: [
                  for (var i = 0; i < files.length; i++)
                    ValueListenableBuilder<SurahTrack?>(
                      valueListenable: h.currentTrack,
                      builder: (context, cur, _) => ListTile(
                        dense: true,
                        selected: cur != null && cur.reciter == r && cur.surah == files[i],
                        title: Text(_name(files[i])),
                        subtitle: Text('${((_dm.surahFileBytes[r]?[files[i]] ?? 0) / 1000000).toStringAsFixed(1)} ميجا'),
                        trailing: const Icon(Icons.play_arrow),
                        onTap: () => _playDownloaded(r, files, i),
                      ),
                    ),
                ],
              );
            }),
        ],
      ),
    );
  }
}

class _ReciterPicker extends StatefulWidget {
  const _ReciterPicker();
  @override
  State<_ReciterPicker> createState() => _ReciterPickerState();
}

class _ReciterPickerState extends State<_ReciterPicker> {
  String _q = '';

  @override
  Widget build(BuildContext context) {
    final list = [
      for (final r in surahReciters)
        if (_q.isEmpty || (r[0] as String).contains(_q)) r,
    ];
    return SizedBox(
      height: MediaQuery.of(context).size.height * 0.8,
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(12),
            child: TextField(
              decoration: const InputDecoration(prefixIcon: Icon(Icons.search), hintText: 'ابحث عن قارئ'),
              onChanged: (v) => setState(() => _q = v.trim()),
            ),
          ),
          Expanded(
            child: ListView.builder(
              itemCount: list.length,
              itemBuilder: (context, i) => ListTile(
                title: Text(list[i][0] as String),
                onTap: () => Navigator.pop(context, list[i][1] as String),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

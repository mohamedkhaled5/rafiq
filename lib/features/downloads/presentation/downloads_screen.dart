import 'package:flutter/material.dart';
import 'package:rafiq/features/downloads/data/download_manager.dart';
import 'package:rafiq/features/quran/data/offline_quran_data.dart';

String _mb(num bytes) => '${(bytes / 1000000).toStringAsFixed(1)} ميجا';

class DownloadsScreen extends StatefulWidget {
  const DownloadsScreen({super.key});
  @override
  State<DownloadsScreen> createState() => _DownloadsScreenState();
}

class _DownloadsScreenState extends State<DownloadsScreen> {
  final _dm = DownloadManager.instance;
  String _reciter = 'ar.alafasy';
  final Set<int> _selected = {};
  Map<int, String> _names = const {};

  @override
  void initState() {
    super.initState();
    _dm.init();
    _dm.refreshTafsir();
    _openReciter(_reciter);
    OfflineQuranData.load().then((d) {
      if (mounted) setState(() => _names = {for (final s in d.surahs) s.number: s.name});
    }).catchError((_) {});
  }

  void _openReciter(String id) {
    _dm.refreshAudio(id);
    _dm.computeSizes(id);
  }

  Future<bool> _confirm(String text) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        content: Text(text),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('إلغاء')),
          TextButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('حذف')),
        ],
      ),
    );
    return ok == true;
  }

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 2,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('التحميلات'),
          bottom: const TabBar(tabs: [Tab(text: 'التفاسير'), Tab(text: 'التلاوات')]),
        ),
        body: AnimatedBuilder(
          animation: _dm,
          builder: (context, _) => Column(
            children: [
              SwitchListTile(
                dense: true,
                title: const Text('التحميل على الواي فاي فقط'),
                subtitle: _dm.waitingForWifi ? const Text('في انتظار الواي فاي...') : null,
                value: _dm.wifiOnly,
                onChanged: _dm.setWifiOnly,
              ),
              if (_dm.busy)
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: Row(children: [
                    const Expanded(child: Text('جارٍ التحميل (يستمر لو خرجت من الشاشة)')),
                    TextButton(onPressed: _dm.cancelAll, child: const Text('إيقاف الكل')),
                  ]),
                ),
              Expanded(child: TabBarView(children: [_tafsirTab(), _audioTab()])),
            ],
          ),
        ),
      ),
    );
  }

  Widget _tafsirTab() {
    return ListView(
      children: [
        for (final t in DownloadManager.tafsirs) _tafsirTile(t),
        const Padding(
          padding: EdgeInsets.all(16),
          child: Text('الحجم المكتوب قبل التحميل تقريبي (حجم التحميل). بعد التحميل يظهر الحجم الفعلي على الجهاز.', style: TextStyle(fontSize: 12)),
        ),
      ],
    );
  }

  Widget _tafsirTile(TafsirInfo t) {
    final key = 't:${t.id}';
    final bytes = _dm.tafsirBytes[t.id];
    final running = _dm.progress.containsKey(key);
    final queued = _dm.queued.contains(key);
    final err = _dm.errors[key];
    Widget trailing;
    if (running) {
      trailing = SizedBox(width: 28, height: 28, child: CircularProgressIndicator(value: _dm.progress[key], strokeWidth: 3));
    } else if (queued) {
      trailing = const Icon(Icons.schedule);
    } else if (bytes != null) {
      trailing = IconButton(
        tooltip: 'حذف',
        icon: const Icon(Icons.delete_outline),
        onPressed: () async {
          if (await _confirm('حذف ${t.name} من الجهاز؟')) await _dm.deleteTafsir(t.id);
        },
      );
    } else {
      trailing = IconButton(
        tooltip: 'تحميل',
        icon: const Icon(Icons.download),
        onPressed: () => _dm.downloadTafsir(t.id),
      );
    }
    return ListTile(
      title: Text(t.name),
      subtitle: Text(err ??
          (bytes != null
              ? 'تم التحميل - ${_mb(bytes)} على الجهاز'
              : running
                  ? (_dm.progress[key] == null ? 'جارٍ المعالجة...' : 'جارٍ التحميل...')
                  : queued
                      ? 'في الانتظار'
                      : 'حوالي ${t.approxDownloadMb.toStringAsFixed(1)} ميجا')),
      trailing: trailing,
    );
  }

  Widget _audioTab() {
    final states = _dm.audioState[_reciter] ?? const <int, SurahAudioState>{};
    final sizes = _dm.surahSizes[_reciter] ?? const <int, int>{};
    final computing = _dm.computingSizes.contains(_reciter);
    final totalKnown = sizes.length == 114 ? sizes.values.fold<int>(0, (a, b) => a + b) : null;
    var selBytes = 0;
    var selUnknown = false;
    for (final s in _selected) {
      final v = sizes[s];
      if (v == null) {
        selUnknown = true;
      } else {
        selBytes += v;
      }
    }
    final downloadedBytes = states.values.fold<int>(0, (a, b) => a + b.bytes);
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Row(children: [
            Expanded(
              child: DropdownButton<String>(
                isExpanded: true,
                value: _reciter,
                items: [for (final e in DownloadManager.reciters.entries) DropdownMenuItem(value: e.value, child: Text(e.key))],
                onChanged: (v) {
                  if (v == null) return;
                  setState(() {
                    _reciter = v;
                    _selected.clear();
                  });
                  _openReciter(v);
                },
              ),
            ),
          ]),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
          child: Row(children: [
            Expanded(
              child: Text(
                'على الجهاز: ${_mb(downloadedBytes)}'
                '${totalKnown != null ? ' • القرآن كامل: ${_mb(totalKnown)}' : computing ? ' • جارٍ حساب الأحجام (${sizes.length}/114)...' : ''}',
                style: const TextStyle(fontSize: 13),
              ),
            ),
          ]),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: Wrap(spacing: 8, children: [
            OutlinedButton(
              onPressed: () => setState(() {
                if (_selected.length == 114) {
                  _selected.clear();
                } else {
                  _selected.addAll([for (var i = 1; i <= 114; i++) i]);
                }
              }),
              child: Text(_selected.length == 114 ? 'إلغاء تحديد الكل' : 'تحديد الكل'),
            ),
            FilledButton.tonal(
              onPressed: () {
                _dm.downloadSurahs(_reciter, [for (var i = 1; i <= 114; i++) i]);
              },
              child: const Text('تحميل القرآن كامل'),
            ),
          ]),
        ),
        Expanded(
          child: ListView.builder(
            itemCount: 114,
            itemBuilder: (context, i) {
              final s = i + 1;
              final key = 'a:$_reciter:$s';
              final st = states[s];
              final running = _dm.progress.containsKey(key);
              final queued = _dm.queued.contains(key);
              final size = sizes[s];
              final status = _dm.errors[key] ??
                  (running
                      ? 'جارٍ التحميل ${(((_dm.progress[key] ?? 0) * 100)).round()}%'
                      : queued
                          ? 'في الانتظار'
                          : st != null && st.done
                              ? 'تم التحميل'
                              : st != null && st.partial
                                  ? 'غير مكتمل (${st.files}/${DownloadManager.surahCounts[i]} آية)'
                                  : '');
              Widget? trailing;
              if (running) {
                trailing = SizedBox(width: 24, height: 24, child: CircularProgressIndicator(value: _dm.progress[key], strokeWidth: 3));
              } else if (queued) {
                trailing = const Icon(Icons.schedule);
              } else if (st != null && st.done) {
                trailing = const Icon(Icons.check_circle, color: Colors.green);
              } else if (st != null && st.partial) {
                trailing = const Icon(Icons.pause_circle_outline);
              }
              return CheckboxListTile(
                dense: true,
                value: _selected.contains(s),
                onChanged: (v) => setState(() {
                  if (v == true) {
                    _selected.add(s);
                  } else {
                    _selected.remove(s);
                  }
                }),
                title: Text('$s. ${_names[s] ?? 'سورة $s'}'),
                subtitle: Text(
                  '${DownloadManager.surahCounts[i]} آية • ${size != null ? _mb(size) : 'الحجم قيد الحساب'}'
                  '${status.isEmpty ? '' : ' • $status'}',
                ),
                secondary: trailing,
              );
            },
          ),
        ),
        SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.all(8),
            child: Row(children: [
              Expanded(
                child: FilledButton.icon(
                  onPressed: _selected.isEmpty
                      ? null
                      : () {
                          _dm.downloadSurahs(_reciter, _selected.toList()..sort());
                          setState(() => _selected.clear());
                        },
                  icon: const Icon(Icons.download),
                  label: Text(_selected.isEmpty
                      ? 'تحميل المحدد'
                      : 'تحميل (${_selected.length}) ${selUnknown ? '' : '- ${_mb(selBytes)}'}'),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: _selected.isEmpty
                      ? null
                      : () async {
                          final list = _selected.where((s) => states[s] != null).toList()..sort();
                          if (list.isEmpty) return;
                          if (!await _confirm('حذف ${list.length} سورة لهذا القارئ؟ بتتحذف كاملة.')) return;
                          for (final s in list) {
                            await _dm.deleteSurah(_reciter, s);
                          }
                          if (mounted) setState(() => _selected.clear());
                        },
                  icon: const Icon(Icons.delete_outline),
                  label: const Text('حذف المحدد'),
                ),
              ),
            ]),
          ),
        ),
      ],
    );
  }
}

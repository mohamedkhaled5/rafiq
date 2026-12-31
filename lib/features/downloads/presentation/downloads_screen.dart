import 'package:rafiq/core/help/help_button.dart';
import 'package:flutter/material.dart';
import 'package:rafiq/features/downloads/data/download_manager.dart';
import 'package:rafiq/features/downloads/presentation/download_progress.dart';
import 'package:rafiq/features/downloads/presentation/current_downloads_screen.dart';
import 'package:rafiq/features/quran/data/mushaf_atlas.dart';
import 'package:rafiq/features/surah_audio/data/surah_reciters.dart';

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
  String _sReciter = 'ar.alafasy';
  final Set<int> _sSelected = {};
  Map<int, String> _names = const {};

  @override
  void initState() {
    super.initState();
    // Size checks notify listeners synchronously, so start after the first frame.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _dm.init();
      _dm.refreshTafsir();
      _openReciter(_reciter);
      _dm.refreshSurahFiles(_sReciter);
      _dm.computeSurahFileSizes(_sReciter);
    });
    // أسماء السور من فهرس المصحف (ملف صغير)، مش من كلمات المصحف كلها.
    MushafAtlas.load().then((atlas) {
      final names = {for (final s in atlas.surahs) s.number: s.name};
      // المدير بيستخدم الأسماء دي في سطور التحميلات (سورة البقرة مش سورة 2).
      DownloadManager.surahNames = names;
      if (mounted) setState(() => _names = names);
    }).catchError((_) {});
  }

  /// سطر التحميل الشغال: «جارٍ التحميل • فاضل 12.4 ميجا • حوالي دقيقتين».
  String _runningLine(DownloadTask task) {
    final converting = task.group == DownloadGroup.tafsir && task.progress == null;
    final parts = <String>[converting ? 'جارٍ التحويل' : 'جارٍ التحميل'];
    final left = task.remainingBytes;
    if (left != null) parts.add('فاضل ${formatMb(left)}');
    final remaining = task.remaining;
    if (remaining != null) parts.add('حوالي ${formatRemaining(remaining)}');
    return parts.join(' • ');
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
      length: 3,
      child: Scaffold(
        appBar: AppBar(
 actions: [ const HelpButton(helpKey: 'downloads') ],

          title: const Text('التحميلات'),
          bottom: const TabBar(tabs: [Tab(text: 'التفاسير'), Tab(text: 'التلاوات (آية آية)'), Tab(text: 'السور كاملة')]),
        ),
        body: AnimatedBuilder(
          animation: _dm,
          builder: (context, _) => Column(
            children: [
              if (_dm.activeCount > 0) ...[
                const CurrentDownloadsView(embedded: true),
                const Divider(height: 1),
              ],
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
              Expanded(child: TabBarView(children: [_tafsirTab(), _audioTab(), _surahFilesTab()])),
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
    final task = _dm.taskOf(key);
    final running = task?.isRunning ?? false;
    final queued = task != null && !task.isRunning;
    final err = _dm.errors[key];
    Widget trailing;
    if (running) {
      trailing = ProgressRing(value: task!.progress, size: 40);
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
                  ? _runningLine(task!)
                  : queued
                      ? 'في الانتظار'
                      : 'حوالي ${t.approxDownloadMb.toStringAsFixed(1)} ميجا')),
      trailing: trailing,
    );
  }

  Future<void> _pickSurahReciter() async {
    var q = '';
    final id = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheet) {
          final list = [
            for (final r in surahReciters)
              if (q.isEmpty || (r[0] as String).contains(q)) r,
          ];
          return SizedBox(
            height: MediaQuery.of(ctx).size.height * 0.8,
            child: Column(children: [
              Padding(
                padding: const EdgeInsets.all(12),
                child: TextField(
                  decoration: const InputDecoration(prefixIcon: Icon(Icons.search), hintText: 'ابحث عن قارئ'),
                  onChanged: (v) => setSheet(() => q = v.trim()),
                ),
              ),
              Expanded(
                child: ListView.builder(
                  itemCount: list.length,
                  itemBuilder: (c, i) => ListTile(title: Text(list[i][0] as String), onTap: () => Navigator.pop(c, list[i][1] as String)),
                ),
              ),
            ]),
          );
        },
      ),
    );
    if (id == null || !mounted) return;
    setState(() {
      _sReciter = id;
      _sSelected.clear();
    });
    _dm.refreshSurahFiles(id);
    _dm.computeSurahFileSizes(id);
  }

  Widget _surahFilesTab() {
    final files = _dm.surahFileBytes[_sReciter] ?? const <int, int>{};
    final sizes = _dm.surahFileSizes[_sReciter] ?? const <int, int>{};
    final computing = _dm.computingSurahFileSizes.contains(_sReciter);
    final onDevice = files.values.fold<int>(0, (a, b) => a + b);
    var selBytes = 0;
    var selUnknown = false;
    for (final s in _sSelected) {
      final v = sizes[s];
      if (v == null) {
        selUnknown = true;
      } else {
        selBytes += v;
      }
    }
    final allKnown = sizes.length == 114 ? sizes.values.fold<int>(0, (a, b) => a + b) : null;
    return Column(
      children: [
        ListTile(
          title: Text(surahReciterNames[_sReciter] ?? _sReciter),
          subtitle: Text(
            'على الجهاز: ${_mb(onDevice)}'
            '${allKnown != null ? ' • القرآن كامل: ${_mb(allKnown)}' : computing ? ' • جارٍ حساب الأحجام (${sizes.length}/114)...' : ''}',
          ),
          trailing: const Icon(Icons.arrow_drop_down),
          onTap: _pickSurahReciter,
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: Wrap(spacing: 8, children: [
            OutlinedButton(
              onPressed: () => setState(() {
                if (_sSelected.length == 114) {
                  _sSelected.clear();
                } else {
                  _sSelected.addAll([for (var i = 1; i <= 114; i++) i]);
                }
              }),
              child: Text(_sSelected.length == 114 ? 'إلغاء تحديد الكل' : 'تحديد الكل'),
            ),
            FilledButton.tonal(
              onPressed: () => _dm.downloadSurahFiles(_sReciter, [for (var i = 1; i <= 114; i++) i]),
              child: const Text('تحميل القرآن كامل'),
            ),
          ]),
        ),
        Expanded(
          child: ListView.builder(
            itemCount: 114,
            itemBuilder: (context, i) {
              final s = i + 1;
              final key = 's:$_sReciter:$s';
              final task = _dm.taskOf(key);
              final running = task?.isRunning ?? false;
              final queued = task != null && !task.isRunning;
              final have = files.containsKey(s);
              final size = sizes[s];
              final status = _dm.errors[key] ??
                  (running
                      ? _runningLine(task!)
                      : queued
                          ? 'في الانتظار'
                          : have
                              ? 'تم التحميل'
                              : '');
              return CheckboxListTile(
                dense: true,
                value: _sSelected.contains(s),
                onChanged: (v) => setState(() {
                  if (v == true) {
                    _sSelected.add(s);
                  } else {
                    _sSelected.remove(s);
                  }
                }),
                title: Text('$s. ${_names[s] ?? 'سورة $s'}'),
                subtitle: Text('${size != null ? _mb(size) : 'الحجم قيد الحساب'}${status.isEmpty ? '' : ' • $status'}'),
                secondary: running
                    ? ProgressRing(value: task!.progress, size: 36)
                    : queued
                        ? const Icon(Icons.schedule)
                        : have
                            ? Icon(
                                Icons.check_circle,
                                color: Theme.of(context).colorScheme.primary,
                              )
                            : null,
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
                  onPressed: _sSelected.isEmpty
                      ? null
                      : () {
                          _dm.downloadSurahFiles(_sReciter, _sSelected.toList()..sort());
                          setState(() => _sSelected.clear());
                        },
                  icon: const Icon(Icons.download),
                  label: Text(_sSelected.isEmpty ? 'تحميل المحدد' : 'تحميل (${_sSelected.length}) ${selUnknown ? '' : '- ${_mb(selBytes)}'}'),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: _sSelected.isEmpty
                      ? null
                      : () async {
                          final list = _sSelected.where(files.containsKey).toList()..sort();
                          if (list.isEmpty) return;
                          if (!await _confirm('حذف ${list.length} سورة لهذا القارئ؟')) return;
                          for (final s in list) {
                            await _dm.deleteSurahFile(_sReciter, s);
                          }
                          if (mounted) setState(() => _sSelected.clear());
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
              final task = _dm.taskOf(key);
              final running = task?.isRunning ?? false;
              final queued = task != null && !task.isRunning;
              final size = sizes[s];
              final status = _dm.errors[key] ??
                  (running
                      ? _runningLine(task!)
                      : queued
                          ? 'في الانتظار'
                          : st != null && st.done
                              ? 'تم التحميل'
                              : st != null && st.partial
                                  ? 'غير مكتمل (${st.files}/${DownloadManager.surahCounts[i]} آية)'
                                  : '');
              Widget? trailing;
              if (running) {
                trailing = ProgressRing(value: task!.progress, size: 36);
              } else if (queued) {
                trailing = const Icon(Icons.schedule);
              } else if (st != null && st.done) {
                trailing = Icon(
                  Icons.check_circle,
                  color: Theme.of(context).colorScheme.primary,
                );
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


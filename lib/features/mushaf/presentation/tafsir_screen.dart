// شاشة تفسير الآية. بتعرض التفاسير اللي اتحملت بس. لو مفيش تفسير محمّل
// بتقول "حمّل تفسير الأول". أيقونة التحميل بتفتح شاشة التحميلات.

import 'package:flutter/material.dart';
import 'package:rafiq/features/downloads/data/download_manager.dart';
import 'package:rafiq/features/quran/data/offline_quran_data.dart';

class TafsirScreen extends StatefulWidget {
  const TafsirScreen({super.key, required this.global});
  final int global;

  @override
  State<TafsirScreen> createState() => _TafsirScreenState();
}

class _TafsirScreenState extends State<TafsirScreen> {
  static String? _lastId;
  final _dm = DownloadManager.instance;
  OfflineQuranData? _quran;
  List<TafsirInfo> _downloaded = const [];
  String? _id;
  Future<String?>? _text;
  bool _ready = false;

  @override
  void initState() {
    super.initState();
    _init();
  }

  Future<void> _init() async {
    final q = await OfflineQuranData.load();
    await _reload();
    if (!mounted) return;
    setState(() {
      _quran = q;
      _ready = true;
    });
  }

  Future<void> _reload() async {
    await _dm.refreshTafsir();
    final list = [
      for (final t in DownloadManager.tafsirs)
        if (_dm.tafsirBytes.containsKey(t.id)) t,
    ];
    String? pick;
    if (list.isNotEmpty) {
      pick = list.any((t) => t.id == _id)
          ? _id
          : list.any((t) => t.id == _lastId)
          ? _lastId
          : list.first.id;
    }
    if (!mounted) return;
    setState(() {
      _downloaded = list;
      _id = pick;
      _text = pick == null ? null : _dm.localTafsirText(pick, widget.global);
    });
  }

  void _choose(String id) {
    _lastId = id;
    setState(() {
      _id = id;
      _text = _dm.localTafsirText(id, widget.global);
    });
  }

  Future<void> _openDownloads() async {
    await Navigator.of(context).pushNamed('/downloads');
    if (mounted) await _reload();
  }

  @override
  Widget build(BuildContext context) {
    final q = _quran;
    final a = q == null ? null : q.ayahs[widget.global - 1];
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        appBar: AppBar(
          title: Text(
            a == null
                ? 'تفسير الآية'
                : 'تفسير ${a.surahNumber} • ${a.surahName} - الآية ${a.numberInSurah}',
          ),
        ),
        body: !_ready
            ? const Center(child: CircularProgressIndicator())
            : Column(
                children: [
                  Expanded(
                    child: _downloaded.isEmpty
                        ? Center(
                            child: Padding(
                              padding: const EdgeInsets.all(24),
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  const Text(
                                    'حمّل تفسير الأول',
                                    style: TextStyle(
                                      fontSize: 20,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                  const SizedBox(height: 12),
                                  FilledButton.icon(
                                    onPressed: _openDownloads,
                                    icon: const Icon(Icons.download),
                                    label: const Text('تحميل التفاسير'),
                                  ),
                                ],
                              ),
                            ),
                          )
                        : FutureBuilder<String?>(
                            future: _text,
                            builder: (context, snap) {
                              if (snap.connectionState !=
                                  ConnectionState.done) {
                                return const Center(
                                  child: CircularProgressIndicator(),
                                );
                              }
                              final t = snap.data;
                              return SingleChildScrollView(
                                padding: const EdgeInsets.all(16),
                                child: SelectableText(
                                  (t == null || t.trim().isEmpty)
                                      ? 'مفيش نص لتفسير الآية دي في الملف المحمّل.'
                                      : t,
                                  textDirection: TextDirection.rtl,
                                  style: const TextStyle(
                                    fontSize: 20,
                                    height: 1.9,
                                  ),
                                ),
                              );
                            },
                          ),
                  ),
                  const Divider(height: 1),
                  SafeArea(
                    top: false,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 6,
                      ),
                      child: Row(
                        children: [
                          IconButton(
                            tooltip: 'تحميل تفاسير',
                            icon: const Icon(Icons.download_for_offline_outlined),
                            onPressed: _openDownloads,
                          ),
                          Expanded(
                            child: SingleChildScrollView(
                              scrollDirection: Axis.horizontal,
                              child: Row(
                                children: [
                                  for (final t in _downloaded)
                                    Padding(
                                      padding: const EdgeInsetsDirectional.only(
                                        end: 6,
                                      ),
                                      child: ChoiceChip(
                                        label: Text(t.name),
                                        selected: t.id == _id,
                                        onSelected: (_) => _choose(t.id),
                                      ),
                                    ),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
      ),
    );
  }
}

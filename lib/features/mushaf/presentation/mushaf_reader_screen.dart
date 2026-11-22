import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:qvp_flutter/qvp_flutter.dart';

import 'package:rafiq/core/providers/core_providers.dart';
import 'package:rafiq/features/mushaf/domain/page_navigation.dart';
import 'package:rafiq/features/quran/domain/entities/quran_entities.dart';

class MushafReaderScreen extends ConsumerStatefulWidget {
  const MushafReaderScreen({super.key, this.initialPage = 1});

  final int initialPage;

  @override
  ConsumerState<MushafReaderScreen> createState() =>
      _MushafReaderScreenState();
}

class _MushafReaderScreenState extends ConsumerState<MushafReaderScreen> {
  QvpEngine? _engine;
  QvpAtlas? _atlas;
  QvpPage? _page;

  final QvpViewController _viewController = QvpViewController();

  int _currentPage = 1;
  int _loadRequest = 0;

  bool _loading = true;
  bool _loadingIndex = false;
  String? _error;
  String? _selectedText;
  String? _selectedKey;

  @override
  void initState() {
    super.initState();
    _currentPage = MushafPageNavigation.validate(widget.initialPage);
    _initialize();
  }

  Future<void> _initialize() async {
    try {
      final engine = QvpEngine.open();

      if (!mounted) {
        engine.dispose();
        return;
      }

      _engine = engine;

      // The atlas maps API surah/ayah identifiers to the exact QVP page set.
      final atlasData = await rootBundle.load(
        'assets/mushaf/pages/atlas.qva',
      );
      final atlasBytes = atlasData.buffer.asUint8List(
        atlasData.offsetInBytes,
        atlasData.lengthInBytes,
      );
      _atlas = engine.loadAtlas(atlasBytes);

      await _loadPage(_currentPage);
    } catch (error, stack) {
      debugPrint('Mushaf initialization failed: $error\n$stack');
      if (mounted) {
        setState(() {
          _error = error.toString();
          _loading = false;
        });
      }
    }
  }

  String _pageFileName(int page) => page.toString().padLeft(3, '0');

  Future<void> _loadPage(int target) async {
    if (target < 1 || target > MushafPageNavigation.totalPages) return;

    final engine = _engine;
    if (engine == null) return;

    final request = ++_loadRequest;

    setState(() {
      _loading = true;
      _error = null;
      _selectedText = null;
      _selectedKey = null;
    });

    QvpPage? newPage;

    try {
      final fileName = _pageFileName(target);
      final pageData = await rootBundle.load(
        'assets/mushaf/pages/$fileName.qvp',
      );

      if (!mounted || request != _loadRequest) return;

      final bytes = pageData.buffer.asUint8List(
        pageData.offsetInBytes,
        pageData.lengthInBytes,
      );

      newPage = engine.loadPage(bytes);

      try {
        final wordsJson = await rootBundle.loadString(
          'assets/mushaf/pages/$fileName.words.json',
        );

        if (!mounted || request != _loadRequest) {
          newPage.dispose();
          return;
        }

        newPage.attachWords(wordsJson);
      } catch (error) {
        debugPrint('Words sidecar unavailable for page $target: $error');
      }

      if (!mounted || request != _loadRequest) {
        newPage.dispose();
        return;
      }

      final oldPage = _page;

      setState(() {
        _page = newPage;
        _currentPage = target;
        _loading = false;
        _error = null;
      });

      newPage = null;

      if (oldPage != null) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          oldPage.dispose();
        });
      }
    } catch (error, stack) {
      debugPrint('Failed to load mushaf page $target: $error\n$stack');
      newPage?.dispose();

      if (mounted && request == _loadRequest) {
        setState(() {
          _loading = false;
          _error = 'تعذر تحميل الصفحة $target\n$error';
        });
      }
    }
  }

  void _selectWord(QvpWordInfo word) {
    setState(() {
      _selectedText = word.text;
      _selectedKey =
          'السورة ${word.surah} • الآية ${word.ayah} • الكلمة ${word.word}';
    });
    debugPrint('Selected Quran word: ${word.wordKey} | ${word.text}');
  }

  void _selectDecoration(QvpDecorationInfo decoration) {
    if (decoration.surah <= 0 || decoration.ayah <= 0) return;

    setState(() {
      _selectedText = null;
      _selectedKey = 'السورة ${decoration.surah} • الآية ${decoration.ayah}';
    });
  }

  void _goToPage(int page) {
    if (page < 1 || page > MushafPageNavigation.totalPages) return;
    if (page == _currentPage || _loading) return;

    _viewController.reset();
    _loadPage(page);
  }

  Future<void> _openIndex() async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (sheetContext) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text(
                'فهرس المصحف',
                style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 12),
              ListTile(
                leading: const Icon(Icons.menu_book),
                title: const Text('السور'),
                subtitle: const Text('قائمة السور من AlQuran Cloud'),
                onTap: () {
                  Navigator.pop(sheetContext);
                  _openSurahPicker();
                },
              ),
              ListTile(
                leading: const Icon(Icons.looks_6_outlined),
                title: const Text('الأجزاء'),
                subtitle: const Text('بيانات الجزء من API وموقع الصفحة من QVP'),
                onTap: () {
                  Navigator.pop(sheetContext);
                  _openJuzPicker();
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _openSurahPicker() async {
    if (_loadingIndex) return;
    setState(() => _loadingIndex = true);

    try {
      // Surah metadata and names come from the existing AlQuran Cloud repository.
      final surahs = await ref.read(quranRepositoryProvider).getSurahs();
      if (!mounted) return;

      await showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        builder: (sheetContext) => SafeArea(
          child: SizedBox(
            height: MediaQuery.of(sheetContext).size.height * 0.78,
            child: Column(
              children: [
                const Padding(
                  padding: EdgeInsets.all(16),
                  child: Text(
                    'اختر السورة',
                    style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
                  ),
                ),
                Expanded(
                  child: ListView.builder(
                    itemCount: surahs.length,
                    itemBuilder: (context, index) {
                      final surah = surahs[index];
                      final page = _atlas?.pageOfSurah(surah.number);

                      return ListTile(
                        leading: CircleAvatar(child: Text('${surah.number}')),
                        title: Text(
                          surah.name,
                          textDirection: TextDirection.rtl,
                        ),
                        subtitle: Text(
                          '${surah.numberOfAyahs} آية'
                          '${page == null ? '' : ' • الصفحة $page'}',
                          textDirection: TextDirection.rtl,
                        ),
                        trailing: Text(surah.revelationType),
                        onTap: page == null
                            ? null
                            : () {
                                Navigator.pop(sheetContext);
                                _goToPage(page);
                              },
                      );
                    },
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    } catch (error, stack) {
      debugPrint('Failed to load API surah index: $error\n$stack');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('تعذر تحميل فهرس السور من الخدمة: $error')),
        );
      }
    } finally {
      if (mounted) setState(() => _loadingIndex = false);
    }
  }

  Future<void> _openJuzPicker() async {
    if (_loadingIndex) return;
    setState(() => _loadingIndex = true);

    try {
      final repository = ref.read(quranRepositoryProvider);
      final entries = <({int juz, QuranAyah? firstAyah, int? page})>[];

      // Request only the selected juz data as the user opens the juz index.
      for (var number = 1; number <= 30; number++) {
        final ayahs = await repository.getJuz(number);
        if (ayahs.isEmpty) continue;

        final first = ayahs.first;
        // QVP atlas determines the page in the bundled Mushaf edition.
        final page = _atlas?.pageOf(first.surahNumber, first.numberInSurah);
        entries.add((juz: number, firstAyah: first, page: page));
      }

      if (!mounted) return;

      await showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        builder: (sheetContext) => SafeArea(
          child: ListView(
            shrinkWrap: true,
            children: [
              const Padding(
                padding: EdgeInsets.all(16),
                child: Text(
                  'اختر الجزء',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
                ),
              ),
              for (final entry in entries)
                ListTile(
                  leading: CircleAvatar(child: Text('${entry.juz}')),
                  title: Text('الجزء ${entry.juz}'),
                  subtitle: Text(
                    entry.firstAyah == null
                        ? 'بيانات البداية غير متاحة'
                        : 'السورة ${entry.firstAyah!.surahNumber}'
                            ' • الآية ${entry.firstAyah!.numberInSurah}'
                            '${entry.page == null ? '' : ' • الصفحة ${entry.page}'}',
                  ),
                  enabled: entry.page != null,
                  onTap: entry.page == null
                      ? null
                      : () {
                          Navigator.pop(sheetContext);
                          _goToPage(entry.page!);
                        },
                ),
            ],
          ),
        ),
      );
    } catch (error, stack) {
      debugPrint('Failed to load API juz index: $error\n$stack');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('تعذر تحميل فهرس الأجزاء من الخدمة: $error')),
        );
      }
    } finally {
      if (mounted) setState(() => _loadingIndex = false);
    }
  }

  @override
  void dispose() {
    _loadRequest++;
    _page?.dispose();
    _atlas?.dispose();
    _engine?.dispose();
    _viewController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('المصحف الشريف'),
        centerTitle: true,
        actions: [
          IconButton(
            tooltip: 'فهرس المصحف',
            onPressed: _atlas == null || _loadingIndex ? null : _openIndex,
            icon: _loadingIndex
                ? const SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.list_alt),
          ),
          IconButton(
            tooltip: 'ملاءمة الصفحة',
            onPressed: _page == null ? null : () => _viewController.fit(),
            icon: const Icon(Icons.fit_screen),
          ),
        ],
      ),
      body: Column(
        children: [
          Expanded(child: _buildReader()),
          _buildSelectionInfo(),
          _buildPageControls(),
        ],
      ),
    );
  }

  Widget _buildReader() {
    if (_error != null && _page == null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.error_outline, size: 44),
              const SizedBox(height: 12),
              const Text(
                'تعذر فتح المصحف',
                style: TextStyle(fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 8),
              Text(_error!, textAlign: TextAlign.center),
              const SizedBox(height: 16),
              FilledButton.icon(
                onPressed: _initialize,
                icon: const Icon(Icons.refresh),
                label: const Text('إعادة المحاولة'),
              ),
            ],
          ),
        ),
      );
    }

    if (_page == null) {
      return const Center(child: CircularProgressIndicator());
    }

    return Stack(
      children: [
        Positioned.fill(
          child: ColoredBox(
            color: const Color(0xFFECE8DD),
            child: QvpPageView(
              key: ValueKey(_currentPage),
              page: _page!,
              controller: _viewController,
              layout: const QvpViewLayout(
                padTop: 12,
                padBottom: 12,
                padSide: 10,
                lineSpacing: 1,
                fillHeight: false,
              ),
              paper: const Color(0xFFFFFDF7),
              defaultInk: '#231F20',
              onWordTap: (word, hit) => _selectWord(word),
              onDecorationTap: (decoration, hit) =>
                  _selectDecoration(decoration),
              onEmptyTap: () {
                setState(() {
                  _selectedText = null;
                  _selectedKey = null;
                });
              },
            ),
          ),
        ),
        if (_loading)
          const Positioned(
            top: 12,
            left: 12,
            child: CircularProgressIndicator(),
          ),
      ],
    );
  }

  Widget _buildSelectionInfo() {
    if (_selectedText == null && _selectedKey == null) {
      return const SizedBox.shrink();
    }

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      color: Theme.of(context).colorScheme.surfaceContainerLow,
      child: Column(
        children: [
          if (_selectedText != null)
            Text(
              _selectedText!,
              textDirection: TextDirection.rtl,
              style: const TextStyle(fontSize: 25, fontWeight: FontWeight.bold),
            ),
          if (_selectedKey != null)
            Text(_selectedKey!, textDirection: TextDirection.rtl),
        ],
      ),
    );
  }

  Widget _buildPageControls() {
    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            IconButton.filledTonal(
              tooltip: 'الصفحة السابقة',
              onPressed: _loading
                  ? null
                  : () {
                      final previous =
                          MushafPageNavigation.previous(_currentPage);
                      if (previous != null) _goToPage(previous);
                    },
              icon: const Icon(Icons.chevron_right),
            ),
            Text(
              '$_currentPage / ${MushafPageNavigation.totalPages}',
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
            ),
            IconButton.filledTonal(
              tooltip: 'الصفحة التالية',
              onPressed: _loading
                  ? null
                  : () {
                      final next = MushafPageNavigation.next(_currentPage);
                      if (next != null) _goToPage(next);
                    },
              icon: const Icon(Icons.chevron_left),
            ),
          ],
        ),
      ),
    );
  }
}
